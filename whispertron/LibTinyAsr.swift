import Foundation
import os
import tinyasr

private let logger = Logger(subsystem: "com.glyphack.whispertron", category: "TinyAsrContext")

struct TinyAsrError: LocalizedError {
  let errorDescription: String?
}

actor TinyAsrContext: SpeechModel {
  private struct Word: Decodable {
    let text: String
  }

  private struct Event: Decodable {
    let type: String
    let words: [Word]?
    let open: [Word]?
    let tail: [Word]?
  }

  // The first word can be lost when speech starts without any silence before it.
  private static let leadingSilence = [Float](repeating: 0, count: 8000)

  private let models: OpaquePointer
  private let language: String

  init(path: String, language: String) throws {
    let vad = Bundle.main.url(forResource: "silero_vad", withExtension: "onnx", subdirectory: "models")!.path
    var error = [CChar](repeating: 0, count: 512)
    guard let models = tinyasr_load_file(path, vad, &error, error.count) else {
      logger.error("Couldn't load model at \(path)")
      throw TinyAsrError(errorDescription: String(cString: error))
    }
    tinyasr_set_threads(models, 4)
    self.models = models
    self.language = language
  }

  deinit {
    tinyasr_free(models)
  }

  func transcribe(samples: [Float], config: AppConfiguration) -> String {
    let started = Date()
    let padded = Self.leadingSilence + samples
    var error = [CChar](repeating: 0, count: 512)
    guard let file = tinyasr_file_new(models, language, 0, &error, error.count) else {
      logger.error("Failed to run the model: \(String(cString: error))")
      DiagnosticLog.shared.write("tinyasr failed: \(String(cString: error))")
      return ""
    }
    defer { tinyasr_file_free(file) }
    tinyasr_file_set_context(file, config.vocabulary, nil, nil, 0)
    tinyasr_file_push(file, padded, padded.count)
    tinyasr_file_finish(file)

    var words: [Word] = []
    while let json = tinyasr_file_next(file) {
      do {
        words += try JSONDecoder().decode([Word].self, from: Data(String(cString: json).utf8))
      } catch {
        logger.error("Failed to read the result: \(error.localizedDescription)")
      }
    }
    let text = words.map(\.text).joined(separator: " ")
    let audioSeconds = String(format: "%.2f", Double(samples.count) / 16000)
    let took = String(format: "%.2f", Date().timeIntervalSince(started))
    DiagnosticLog.shared.write(
      "transcribe model=\(config.currentModel.rawValue) language=\(language) audio=\(audioSeconds)s took=\(took)s text=\"\(text)\"")
    return text
  }

  func preview(_ recorder: Recorder, config: AppConfiguration, show: @MainActor (String) -> Void) async {
    var error = [CChar](repeating: 0, count: 512)
    let clock: @convention(c) () -> Double = { ProcessInfo.processInfo.systemUptime }
    guard let session = tinyasr_session_new(models, language, clock, 0, 0, &error, error.count) else {
      logger.error("Failed to start the preview: \(String(cString: error))")
      DiagnosticLog.shared.write("tinyasr preview failed: \(String(cString: error))")
      return
    }
    defer { tinyasr_session_free(session) }
    tinyasr_session_set_context(session, config.vocabulary, nil, nil, 0)
    _ = tinyasr_session_push(session, Self.leadingSilence, Self.leadingSilence.count)

    var resampler: Resampler?
    var consumed = 0
    var final: [Word] = []
    var changing: [Word] = []
    while (try? await Task.sleep(nanoseconds: 100_000_000)) != nil {
      let audio = recorder.recorded(from: consumed)
      guard !audio.samples.isEmpty else { continue }
      consumed += audio.samples.count
      if resampler == nil { resampler = Resampler(from: audio.sampleRate) }
      guard let samples = resampler?.resample(audio.samples, isLast: false),
        let json = tinyasr_session_push(session, samples, samples.count),
        let events = try? JSONDecoder().decode([Event].self, from: Data(String(cString: json).utf8)),
        !events.isEmpty
      else { continue }
      for event in events {
        switch event.type {
        case "commit":
          final += event.words ?? []
          changing = []
        case "partial":
          changing = (event.open ?? []) + (event.tail ?? [])
        default:
          break
        }
      }
      await show((final + changing).map(\.text).joined(separator: " "))
    }
  }
}

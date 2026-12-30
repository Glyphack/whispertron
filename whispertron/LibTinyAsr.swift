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

  func transcribe(samples: [Float], config: AppConfiguration, preview: Bool) -> String {
    let started = Date()
    // The first word can be lost when speech starts without any silence before it.
    let padded = [Float](repeating: 0, count: 8000) + samples
    var error = [CChar](repeating: 0, count: 512)
    guard let file = tinyasr_file_new(models, language, preview ? 1 : 0, &error, error.count) else {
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
      "\(preview ? "preview" : "transcribe") model=\(config.currentModel.rawValue) language=\(language) audio=\(audioSeconds)s took=\(took)s text=\"\(text)\"")
    return text
  }
}

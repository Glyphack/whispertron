import Foundation
import os
import tinyasr

private let logger = Logger(subsystem: "com.glyphack.whispertron", category: "TinyAsrContext")

struct TinyAsrError: LocalizedError {
  let errorDescription: String?
}

/// A language TinyASR can transcribe. Languages with the same file come in one download.
struct TinyAsrLanguage: Hashable {
  let language: Language
  let name: String
  let file: String

  private static let files: KeyValuePairs<String, KeyValuePairs<String, String>> = [
    "am": ["am": "Amharic"],
    "ar": [
      "ar": "Arabic", "ar-DZ": "Arabic, Algeria", "ar-EG": "Arabic, Egypt", "ar-Gulf": "Arabic, Gulf",
      "ar-IQ": "Arabic, Iraq", "ar-Levantine": "Arabic, Levant", "ar-LY": "Arabic, Libya",
      "ar-MR": "Arabic, Mauritania", "ar-MA": "Arabic, Morocco", "ar-SD": "Arabic, Sudan",
      "ar-TN": "Arabic, Tunisia", "ar-YE": "Arabic, Yemen",
    ],
    "be": ["be": "Belarusian"],
    "bg-sr-hr-bs-sl-mk": [
      "bg": "Bulgarian", "sr": "Serbian", "sr_latn": "Serbian, Latin script", "hr": "Croatian", "bs": "Bosnian",
      "sl": "Slovenian", "mk": "Macedonian",
    ],
    "bn": ["bn": "Bengali"],
    "el": ["el": "Greek"],
    "en-es-it-pt": ["es": "Spanish", "it": "Italian", "pt": "Portuguese"],
    "en-km": ["km": "Khmer"],
    "en-ru-uk": ["en": "English", "ru": "Russian", "uk": "Ukrainian"],
    "fa": ["fa": "Farsi (Persian)"],
    "fr-de": ["fr": "French", "de": "German"],
    "gu-bn-pa-si-or-as": [
      "gu": "Gujarati", "pa": "Punjabi", "si": "Sinhala", "or": "Odia", "as": "Assamese",
    ],
    "he": ["he": "Hebrew"],
    "hi-mr-ur": [
      "hi": "Hindi", "hi-Deva": "Hindi, Devanagari only", "mr": "Marathi", "mr-Deva": "Marathi, Devanagari only",
      "ur": "Urdu",
    ],
    "hu-fi-et": ["hu": "Hungarian", "fi": "Finnish", "et": "Estonian"],
    "id-ms": ["id": "Indonesian", "ms": "Malay"],
    "ja": ["ja": "Japanese", "ja-Hira": "Japanese, Hiragana", "ja-Kana": "Japanese, Katakana"],
    "ka-hy": ["ka": "Georgian", "hy": "Armenian"],
    "kk-ky": ["kk": "Kazakh", "ky": "Kyrgyz"],
    "ko": ["ko": "Korean"],
    "ku": ["ku-Kurmanji": "Kurdish, Kurmanji", "ku-Sorani": "Kurdish, Sorani"],
    "lt-lv": ["lt": "Lithuanian", "lv": "Latvian"],
    "mn": ["mn": "Mongolian"],
    "my": ["my": "Burmese"],
    "nl-sv-no-da-is-af": [
      "nl": "Dutch", "sv": "Swedish", "no-Bokmål": "Norwegian, Bokmål", "no-Nynorsk": "Norwegian, Nynorsk",
      "da": "Danish", "is": "Icelandic", "af": "Afrikaans",
    ],
    "pl-cs-sk": ["pl": "Polish", "cs": "Czech", "sk": "Slovak"],
    "ro-sq": ["ro": "Romanian", "sq": "Albanian"],
    "ta-te-kn-ml": ["ta": "Tamil", "te": "Telugu", "kn": "Kannada", "ml": "Malayalam"],
    "tg": ["tg": "Tajik"],
    "th-lo": ["th": "Thai", "lo": "Lao"],
    "tk": ["tk": "Turkmen"],
    "tr-az": ["tr": "Turkish", "az": "Azerbaijani"],
    "tt-ba": ["tt": "Tatar", "ba": "Bashkir"],
    "uz": ["uz-Latn": "Uzbek", "uz-Latin-Russian": "Uzbek, mixed with Russian", "uz-Cyrl": "Uzbek, Cyrillic"],
    "vi": ["vi": "Vietnamese"],
    "yue": ["yue": "Cantonese"],
    "zh": ["zh-Hans": "Chinese, Simplified", "zh-Hant": "Chinese, Traditional"],
  ]

  static let all = files
    .flatMap { file, languages in languages.map { TinyAsrLanguage(language: Language(rawValue: $0.key), name: $0.value, file: file) } }
    .sorted { $0.name < $1.name }

  var fileURL: URL {
    AppSettings.modelsDir.appendingPathComponent("\(file).tzf")
  }

  var isOnDisk: Bool {
    FileManager.default.fileExists(atPath: fileURL.path)
  }

  var downloadURL: URL {
    let revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"
    return URL(string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/\(revision)/models/\(file).tzf.gz")!
  }
}

/// Transcribes one language.
actor TinyAsrContext {
  private struct Word: Decodable {
    let text: String
    /// True when the word follows the previous one without a space.
    let join: Bool?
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
  let language: String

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
    let text = Self.text(of: words)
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
      await show(Self.text(of: final + changing))
    }
  }

  private static func text(of words: [Word]) -> String {
    words.reduce(into: "") { text, word in
      if !text.isEmpty, word.join != true { text += " " }
      text += word.text
    }
  }
}

/// Speech in a language whose TinyASR model is not downloaded.
struct MissingLanguage: Error {
  let name: String
  /// Nil when TinyASR has no model for the language.
  let language: TinyAsrLanguage?
  /// The downloaded language that fits the speech best.
  let closest: TinyAsrLanguage
}

/// Transcribes the chosen language, or detects which of the downloaded languages is spoken.
actor TinyAsrModel: SpeechModel {
  private struct Detection {
    let seconds: Double
    /// The most likely language and how sure the detector is.
    let heard: Language
    let heardProbability: Float
    /// The most likely downloaded language and how sure the detector is.
    let closest: TinyAsrLanguage
    let closestProbability: Float
    /// How much of the downloaded languages' probability the closest one has.
    let closestShare: Float

    var isMissing: Bool { heardProbability >= 0.7 && closestProbability < 0.5 }
  }

  private let detector: OpaquePointer
  /// Only the model of the last language stays in memory.
  private var context: TinyAsrContext?

  init(detectorPath: String) throws {
    let data = try Data(contentsOf: URL(fileURLWithPath: detectorPath))
    let vad = try Data(contentsOf: Bundle.main.url(forResource: "silero_vad", withExtension: "onnx", subdirectory: "models")!)
    guard let detector = tinylid_load([UInt8](data), data.count) else {
      throw TinyAsrError(errorDescription: "The language detector could not be loaded.")
    }
    tinylid_set_vad(detector, [UInt8](vad), vad.count)
    tinylid_set_threads(detector, 4)
    self.detector = detector
  }

  deinit {
    tinylid_free(detector)
  }

  func transcribe(samples: [Float], config: AppConfiguration) async throws -> String {
    if let language = chosenLanguage(config) {
      return try await model(for: language).transcribe(samples: samples, config: config)
    }
    guard let detection = detect(samples, among: config.downloadedLanguages) else { return "" }
    DiagnosticLog.shared.write(
      "detected heard=\(detection.heard.rawValue) p=\(detection.heardProbability) closest=\(detection.closest.language.rawValue) p=\(detection.closestProbability) speech=\(detection.seconds)s")
    guard !detection.isMissing else {
      let heard = TinyAsrLanguage.all.first { $0.language == detection.heard }
        ?? TinyAsrLanguage.all.first { $0.language.base == detection.heard.base }
      throw MissingLanguage(name: heard?.name ?? detection.heard.name, language: heard, closest: detection.closest)
    }
    return try await model(for: detection.closest).transcribe(samples: samples, config: config)
  }

  func preview(_ recorder: Recorder, config: AppConfiguration, show: @MainActor (String) -> Void) async {
    while !Task.isCancelled {
      if let language = chosenLanguage(config) ?? spokenLanguage(in: recorder, config: config) {
        guard let model = try? model(for: language) else { return }
        return await model.preview(recorder, config: config, show: show)
      }
      try? await Task.sleep(nanoseconds: 300_000_000)
    }
  }

  /// Returns nil when the language has to be detected.
  private func chosenLanguage(_ config: AppConfiguration) -> TinyAsrLanguage? {
    config.downloadedLanguages.first { $0.language == config.usedLanguage }
  }

  /// Returns nil until enough of the running recording was heard.
  private func spokenLanguage(in recorder: Recorder, config: AppConfiguration) -> TinyAsrLanguage? {
    guard let detection = detect(recorder.snapshot(seconds: 30), among: config.downloadedLanguages),
      detection.seconds >= 1, !detection.isMissing, detection.closestShare >= 0.8 || detection.seconds >= 4
    else { return nil }
    return detection.closest
  }

  private func model(for language: TinyAsrLanguage) throws -> TinyAsrContext {
    if let context, context.language == language.language.rawValue { return context }
    context = nil
    let loaded = try TinyAsrContext(path: language.fileURL.path, language: language.language.rawValue)
    context = loaded
    return loaded
  }

  /// Returns nil when there is no speech.
  private func detect(_ samples: [Float], among languages: [TinyAsrLanguage]) -> Detection? {
    let samples = Array(samples.prefix(60 * 16000))
    var speech = [Float](repeating: 0, count: samples.count)
    let speechCount = Int(tinylid_speech(detector, samples, samples.count, &speech))
    guard speechCount > 0 else { return nil }

    var all = [Float](repeating: 0, count: Int(tinylid_num_languages(detector)))
    guard tinylid_predict_parallel(detector, speech, speechCount, 16000, 0, &all) == 0 else { return nil }
    let codes = all.indices.map { String(cString: tinylid_language(detector, UInt32($0))) }
    let heard = all.indices.filter { codes[$0] != "other" }.max { all[$0] < all[$1] }!

    var limited = all
    tinylid_restrict(detector, all, languages.map(\.language.base).joined(separator: ","), &limited)
    let probabilities = Dictionary(uniqueKeysWithValues: zip(codes, limited))
    func probability(_ language: TinyAsrLanguage) -> Float { probabilities[language.language.base, default: 0] }
    guard let closest = languages.max(by: { probability($0) < probability($1) }) else { return nil }
    let total = Set(languages.map(\.language.base)).reduce(0) { $0 + probabilities[$1, default: 0] }
    return Detection(
      seconds: Double(speechCount) / 16000, heard: Language(rawValue: codes[heard]), heardProbability: all[heard],
      closest: closest, closestProbability: probability(closest),
      closestShare: total > 0 ? probability(closest) / total : 0)
  }
}

import Foundation
import os
import Combine

// MARK: - 1. Definitions (Enums & Structs)

enum WhisperModel: String, CaseIterable {
    // Tiny
    case tiny = "ggml-tiny"
    case tinyEn = "ggml-tiny.en"
    case tinyQ5 = "ggml-tiny-q5_1"
    case tinyEnQ5 = "ggml-tiny.en-q5_1"
    case tinyQ8 = "ggml-tiny-q8_0"
    case tinyEnQ8 = "ggml-tiny.en-q8_0"
    // Base
    case base = "ggml-base"
    case baseEn = "ggml-base.en"
    case baseQ5 = "ggml-base-q5_1"
    case baseEnQ5 = "ggml-base.en-q5_1"
    case baseQ8 = "ggml-base-q8_0"
    case baseEnQ8 = "ggml-base.en-q8_0"
    // Small
    case small = "ggml-small"
    case smallEnglish = "ggml-small.en"
    case smallQ5 = "ggml-small-q5_1"
    case smallEnQ5 = "ggml-small.en-q5_1"
    case smallQ8 = "ggml-small-q8_0"
    case smallEnglishQ8 = "ggml-small.en-q8_0"
    // Medium
    case medium = "ggml-medium"
    case mediumEnglish = "ggml-medium.en"
    case mediumQ5 = "ggml-medium-q5_0"
    case mediumEnQ5 = "ggml-medium.en-q5_0"
    case mediumQ8 = "ggml-medium-q8_0"
    case mediumEnglishQ8 = "ggml-medium.en-q8_0"
    // Large
    case largeV1 = "ggml-large-v1"
    case largeV2 = "ggml-large-v2"
    case largeV2Q5 = "ggml-large-v2-q5_0"
    case largeV2Q8 = "ggml-large-v2-q8_0"
    case largeV3 = "ggml-large-v3"
    case largeV3Q5 = "ggml-large-v3-q5_0"
    case largeV3Turbo = "ggml-large-v3-turbo"
    case largeV3TurboQ5 = "ggml-large-v3-turbo-q5_0"
    case largeV3TurboQ8 = "ggml-large-v3-turbo-q8_0"

    var displayName: String {
        switch self {
        case .tiny: return "Tiny"
        case .tinyEn: return "Tiny (English)"
        case .tinyQ5: return "Tiny (Q5)"
        case .tinyEnQ5: return "Tiny (English, Q5)"
        case .tinyQ8: return "Tiny (Q8)"
        case .tinyEnQ8: return "Tiny (English, Q8)"
        case .base: return "Base"
        case .baseEn: return "Base (English)"
        case .baseQ5: return "Base (Q5)"
        case .baseEnQ5: return "Base (English, Q5)"
        case .baseQ8: return "Base (Q8)"
        case .baseEnQ8: return "Base (English, Q8)"
        case .small: return "Small"
        case .smallEnglish: return "Small (English)"
        case .smallQ5: return "Small (Q5)"
        case .smallEnQ5: return "Small (English, Q5)"
        case .smallQ8: return "Small (Q8)"
        case .smallEnglishQ8: return "Small (English, Q8)"
        case .medium: return "Medium"
        case .mediumEnglish: return "Medium (English)"
        case .mediumQ5: return "Medium (Q5)"
        case .mediumEnQ5: return "Medium (English, Q5)"
        case .mediumQ8: return "Medium (Q8)"
        case .mediumEnglishQ8: return "Medium (English, Q8)"
        case .largeV1: return "Large V1"
        case .largeV2: return "Large V2"
        case .largeV2Q5: return "Large V2 (Q5)"
        case .largeV2Q8: return "Large V2 (Q8)"
        case .largeV3: return "Large V3"
        case .largeV3Q5: return "Large V3 (Q5)"
        case .largeV3Turbo: return "Large V3 Turbo"
        case .largeV3TurboQ5: return "Large V3 Turbo (Q5)"
        case .largeV3TurboQ8: return "Large V3 Turbo (Q8)"
        }
    }

    var isEnglishOnly: Bool {
        return rawValue.contains(".en")
    }

    var fileURL: URL {
        if self == .smallEnglish {
            return Bundle.main.url(forResource: "model", withExtension: "bin", subdirectory: "models")!
        }
        return AppSettings.modelsDir.appendingPathComponent("\(rawValue).bin")
    }

    var downloadURL: URL {
        return URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(rawValue).bin?download=true")!
    }

    var megabytes: Int {
        switch self {
        case .tinyQ5, .tinyEnQ5: return 32
        case .tinyQ8, .tinyEnQ8: return 44
        case .tiny, .tinyEn: return 78
        case .baseQ5, .baseEnQ5: return 60
        case .baseQ8, .baseEnQ8: return 82
        case .base, .baseEn: return 148
        case .smallQ5, .smallEnQ5: return 190
        case .smallQ8, .smallEnglishQ8: return 264
        case .small, .smallEnglish: return 488
        case .mediumQ5, .mediumEnQ5: return 539
        case .mediumQ8, .mediumEnglishQ8: return 823
        case .medium, .mediumEnglish: return 1534
        case .largeV3TurboQ5: return 574
        case .largeV3TurboQ8: return 874
        case .largeV3Turbo: return 1625
        case .largeV2Q5, .largeV3Q5: return 1081
        case .largeV2Q8: return 1656
        case .largeV1, .largeV2, .largeV3: return 3095
        }
    }
}

enum ModelInfo: Hashable, RawRepresentable, Codable, CaseIterable {
    case tinyasr
    case whisper(WhisperModel)

    static let bundled = ModelInfo.whisper(.smallEnglish)
    static let allCases = [.tinyasr] + WhisperModel.allCases.map(ModelInfo.whisper)

    init?(rawValue: String) {
        guard let model = ModelInfo.allCases.first(where: { $0.rawValue == rawValue }) else { return nil }
        self = model
    }

    var rawValue: String {
        switch self {
        case .tinyasr: return "tinyasr"
        case .whisper(let model): return model.rawValue
        }
    }

    var displayName: String {
        switch self {
        case .tinyasr: return "TinyASR"
        case .whisper(let model): return "Whisper \(model.displayName)"
        }
    }

    var canTranslate: Bool {
        guard case .whisper(let model) = self else { return false }
        return !model.isEnglishOnly
    }

    func load(from path: String) throws -> any SpeechModel {
        switch self {
        case .tinyasr: return try TinyAsrModel(detectorPath: path)
        case .whisper: return try WhisperContext.createContext(path: path)
        }
    }
}

/// A spoken language, or `auto` to let the model detect it.
struct Language: RawRepresentable, Hashable, Codable {
    let rawValue: String

    static let auto = Language(rawValue: "auto")
    static let english = Language(rawValue: "en")

    var name: String {
        if self == .auto { return "Auto detect" }
        return TinyAsrLanguage.all.first { $0.language == self }?.name ?? whisperName ?? rawValue
    }

    /// The language without its script or dialect.
    var base: String {
        return rawValue.hasPrefix("ku-") ? rawValue : String(rawValue.prefix { $0 != "-" && $0 != "_" })
    }
}

enum IconVisibilityMode: String, Codable, CaseIterable {
  case menubar
  case dock

  var displayName: String {
    switch self {
    case .menubar: return "Menubar"
    case .dock: return "Dock"
    }
  }
}

// MARK: - 2. Configuration Object (The JSON Structure)

struct ModelAutoUnloadSettings: Codable {
  var enabled: Bool = false
  var timeoutMinutes: Int = 1
}

struct AppConfiguration: Codable {
    /// The TinyASR languages that are added and downloaded.
    var downloadedLanguages: [TinyAsrLanguage] {
        return TinyAsrLanguage.all.filter { tinyasrLanguages.contains($0.language) && $0.isOnDisk }
    }

    /// The languages the selected model can transcribe.
    var modelLanguages: [Language] {
        switch currentModel {
        case .tinyasr: return downloadedLanguages.map(\.language)
        case .whisper(let model): return model.isEnglishOnly ? [.english] : Language.whisper
        }
    }

    /// The language the selected model works with: the chosen one when the model knows it.
    var usedLanguage: Language {
        let languages = modelLanguages
        if languages.count == 1 { return languages[0] }
        return languages.first { $0 == language } ?? languages.first { $0.base == language.base } ?? .auto
    }

    /// Says which language is used when the selected model does not know the chosen one.
    var languageNote: String? {
        let used = usedLanguage
        guard language != .auto, used.base != language.base else { return nil }
        let canDownload = currentModel == .tinyasr && TinyAsrLanguage.all.contains { $0.language.base == language.base }
        let reason = canDownload ? "is not downloaded for this model" : "is not available in this model"
        return "\(language.name) \(reason), so \(used == .auto ? "auto detect" : used.name) is used."
    }

    var currentModel: ModelInfo = .bundled
    /// The TinyASR languages the user has added.
    var tinyasrLanguages: [Language] = []
    var language: Language = .auto
    var translateToEnglish: Bool = false
    var autoUnload: ModelAutoUnloadSettings = ModelAutoUnloadSettings()
    var maxHistoryEntries: Int = 500
    var iconVisibility: IconVisibilityMode = .menubar
    var vocabulary: String = ""
    static let defaults = AppConfiguration()

    enum CodingKeys: String, CodingKey {
        case currentModel, tinyasrLanguages, language, translateToEnglish, autoUnload, maxHistoryEntries, iconVisibility, vocabulary
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.currentModel = (try? c.decodeIfPresent(ModelInfo.self, forKey: .currentModel)) ?? .bundled
        self.tinyasrLanguages = try c.decodeIfPresent([Language].self, forKey: .tinyasrLanguages) ?? []
        self.language = try c.decodeIfPresent(Language.self, forKey: .language) ?? .auto
        self.translateToEnglish = try c.decodeIfPresent(Bool.self, forKey: .translateToEnglish) ?? false
        self.autoUnload = try c.decodeIfPresent(ModelAutoUnloadSettings.self, forKey: .autoUnload) ?? ModelAutoUnloadSettings()
        self.maxHistoryEntries = try c.decodeIfPresent(Int.self, forKey: .maxHistoryEntries) ?? 500
        self.iconVisibility = try c.decodeIfPresent(IconVisibilityMode.self, forKey: .iconVisibility) ?? .menubar
        self.vocabulary = try c.decodeIfPresent(String.self, forKey: .vocabulary) ?? ""
    }
}

// MARK: - 3. The Manager Class

class AppSettings: ObservableObject {

    @Published var config: AppConfiguration
    @Published var availableModels: [ModelInfo] = []
    /// Progress of the running downloads by file, since several TinyASR languages can share one file.
    @Published var downloads: [URL: Double] = [:]
    private let logger = Logger(subsystem: "com.glyphack.whispertron", category: "AppSettings")

    init() {
        self.config = AppSettings.loadFromDisk()
        self.updateAvailableModels()
    }

    func updateAvailableModels() {
        availableModels = ModelInfo.allCases.filter(isModelAvailable)
    }
    
    // MARK: - Persistence
    
    private static var appDataDir: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("whispertron")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    
    static var modelsDir: URL {
        let dir = appDataDir.appendingPathComponent("models")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    
    private static var settingsURL: URL {
        return appDataDir.appendingPathComponent("settings.json")
    }
    
    func save() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(config)
            try data.write(to: AppSettings.settingsURL)
            logger.info("Settings saved to disk.")
        } catch {
            logger.error("Failed to save settings: \(error.localizedDescription)")
        }
    }
    
    static func loadFromDisk() -> AppConfiguration {
        do {
            let data = try Data(contentsOf: settingsURL)
            return try JSONDecoder().decode(AppConfiguration.self, from: data)
        } catch {
            print("Settings file not found or invalid. Using defaults.")
            return AppConfiguration.defaults
        }
    }
    
    // MARK: - Model Management Logic
    
    /// Returns the absolute filesystem path for a specific model, if it can be used.
    /// For TinyASR that is the language detector, and at least one language has to be downloaded.
    func getModelPath(for model: ModelInfo) -> String? {
        switch model {
        case .tinyasr:
            return config.downloadedLanguages.isEmpty
                ? nil : Bundle.main.path(forResource: "tinylid", ofType: "bin", inDirectory: "models")
        case .whisper(let model):
            let path = model.fileURL.path
            return FileManager.default.fileExists(atPath: path) ? path : nil
        }
    }
    
    /// Returns the absolute filesystem path for the current model.
    /// Falls back to bundled model if current model is not found.
    func getCurrentModelPath() -> String {
        if let path = getModelPath(for: config.currentModel) {
            return path
        }

        // Fallback to bundled model
        logger.warning("Model \(self.config.currentModel.displayName) not found, falling back to bundled model")
        let bundledModel = ModelInfo.bundled
        config.currentModel = bundledModel
        updateAvailableModels()
        save()

        guard let bundledPath = getModelPath(for: bundledModel) else {
            Swift.fatalError("Bundled model not found in app bundle")
        }

        return bundledPath
    }
    
    @MainActor
    func download(_ model: WhisperModel) async throws {
        try await download(model.downloadURL, to: model.fileURL)
        updateAvailableModels()
    }

    /// Adds a TinyASR language, after downloading its file when that is not on disk yet.
    @MainActor
    func download(_ language: TinyAsrLanguage, progressHandler: @escaping @MainActor (Double) -> Void = { _ in }) async throws {
        if !language.isOnDisk {
            try await download(language.downloadURL, to: language.fileURL, progressHandler: progressHandler)
        }
        if !config.tinyasrLanguages.contains(language.language) {
            config.tinyasrLanguages.append(language.language)
            save()
        }
        updateAvailableModels()
    }

    @MainActor
    private func download(_ url: URL, to file: URL, progressHandler: @escaping @MainActor (Double) -> Void = { _ in }) async throws {
        logger.info("Starting download: \(file.lastPathComponent)")
        downloads[file] = 0
        defer { downloads[file] = nil }
        try await downloadWithProgress(url: url, destination: file) { progress in
            guard self.downloads[file] != nil else { return }
            self.downloads[file] = progress
            progressHandler(progress)
        }
        logger.info("Finished download: \(file.lastPathComponent)")
    }

    /// Internal helper to handle download with progress
    private func downloadWithProgress(url: URL, destination: URL, progressHandler: @escaping @MainActor (Double) -> Void) async throws {
        return try await withCheckedThrowingContinuation { continuation in
            var observation: NSKeyValueObservation?

            let task = URLSession.shared.downloadTask(with: url) { localURL, _, error in
                observation?.invalidate()

                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let localURL = localURL else {
                    continuation.resume(throwing: NSError(domain: "DownloadError", code: -1))
                    return
                }

                do {
                    // Remove existing if needed
                    if FileManager.default.fileExists(atPath: destination.path) {
                        try FileManager.default.removeItem(at: destination)
                    }
                    if url.pathExtension == "gz" {
                        let gzip = try Data(contentsOf: localURL)
                        // A gzip header is 10 bytes, then a zero-terminated file name when bit 3 of the flags is set.
                        let hasName = gzip.count > 10 && gzip[3] & 8 != 0
                        let body = hasName ? gzip.dropFirst(10).drop { $0 != 0 }.dropFirst() : gzip.dropFirst(10)
                        try (Data(body) as NSData).decompressed(using: .zlib).write(to: destination, options: .atomic)
                    } else {
                        try FileManager.default.moveItem(at: localURL, to: destination)
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }

            // Observe progress - keep observation alive
            observation = task.progress.observe(\.fractionCompleted) { progress, _ in
                Task { @MainActor in
                    progressHandler(progress.fractionCompleted)
                }
            }

            task.resume()
        }
    }

    // MARK: - Model Management Methods

    /// Sets the current model and saves configuration
    @MainActor
    func setCurrentModel(_ model: ModelInfo) async {
        config.currentModel = model
        save()
        logger.info("Current model set to: \(model.displayName)")
    }

    /// Checks if a model file exists and is available
    func isModelAvailable(_ model: ModelInfo) -> Bool {
        return getModelPath(for: model) != nil
    }

    // MARK: - Model Switching

    /// Switches to a new model by loading its context
    /// - Parameter model: The model to switch to
    /// - Parameter createContext: Callback to load the model from its path
    /// - Returns: The loaded model
    func switchToModel(
        _ model: ModelInfo,
        createContext: (String) throws -> any SpeechModel
    ) async throws -> any SpeechModel {
        logger.info("Switching to model: \(model.displayName)")

        guard let modelPath = getModelPath(for: model) else {
            logger.error("Model path not found for \(model.displayName)")
            throw NSError(
                domain: "AppSettings",
                code: 5,
                userInfo: [NSLocalizedDescriptionKey: "Could not find model file for \(model.displayName)"]
            )
        }

        let newContext = try createContext(modelPath)
        await setCurrentModel(model)

        logger.info("Successfully switched to model: \(model.displayName)")
        return newContext
    }

    // MARK: - Settings Management Methods

    @MainActor
    func setLanguage(_ language: Language) {
        config.language = language
        save()
        logger.info("language set to: \(language.name)")
    }

    @MainActor
    func setTranslateToEnglish(_ translate: Bool) {
        config.translateToEnglish = translate
        save()
        logger.info("Translate to English: \(translate)")
    }

    // MARK: - Reset Settings

    /// Resets all settings to their default values and saves to disk
    @MainActor
    func resetToDefaults() async {
        let languages = config.tinyasrLanguages
        config = AppConfiguration.defaults
        config.tinyasrLanguages = languages
        save()
        logger.info("Settings reset to defaults")
    }
}

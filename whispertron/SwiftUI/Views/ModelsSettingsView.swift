import SwiftUI

struct ModelsSettingsView: View {
  @ObservedObject var settings: AppSettings
  @State private var search = ""
  @State private var openGroups: Set<String> = []

  var body: some View {
    Form {
      Section {
        ForEach(settings.availableModels, id: \.self) { model in
          yourModelRow(model)
        }
      } header: {
        Text("Your models")
      }

      Section {
        languageRow

        LabeledContent {
          Toggle("", isOn: $settings.config.translateToEnglish)
            .labelsHidden()
            .toggleStyle(.switch)
        } label: {
          Label("Translate to English", systemImage: "globe")
            .symbolRenderingMode(.hierarchical)
        }
        .faded(!settings.config.currentModel.canTranslate)

        LabeledContent {
          TextField("Vocabulary", text: $settings.config.vocabulary, prompt: Text("Pyright, Ruff, mypy"))
            .labelsHidden()
            .frame(maxWidth: 280)
        } label: {
          Label("Vocabulary", systemImage: "text.book.closed")
            .symbolRenderingMode(.hierarchical)
        }
      } header: {
        Text("Transcription")
      }

      Section {
        LabeledContent {
          Toggle("", isOn: $settings.config.autoUnload.enabled)
            .labelsHidden()
            .toggleStyle(.switch)
        } label: {
          Label("Auto-unload model", systemImage: "memorychip")
            .symbolRenderingMode(.hierarchical)
        }

        if settings.config.autoUnload.enabled {
          LabeledContent {
            HStack(spacing: 8) {
              Text("\(settings.config.autoUnload.timeoutMinutes)")
                .monospacedDigit()
                .frame(minWidth: 28, alignment: .trailing)
              Text("min")
                .foregroundColor(.secondary)
              Stepper("", value: $settings.config.autoUnload.timeoutMinutes, in: 1...10)
                .labelsHidden()
            }
          } label: {
            Label("Idle timeout", systemImage: "timer")
              .symbolRenderingMode(.hierarchical)
          }
        }
      } header: {
        Text("Memory")
      } footer: {
        Text("Unload the model from memory after an idle period to reduce RAM usage. The model reloads on the next recording. TinyASR models are small (about 120 MB), so it is fine to keep them in memory for speed.")
          .font(.caption)
          .foregroundColor(.secondary)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }

      Section {
        TextField("Search", text: $search, prompt: Text("Search languages and models"))
          .labelsHidden()
        group("TinyASR", note: "Small and fast, about 35 MB. Languages that share a file only need one download.", items: newLanguages) { language in
          downloadRow(language.name, file: language.fileURL, isOnDisk: language.isOnDisk) {
            try await settings.download(language)
          }
        }
        group("Whisper", note: "Larger models are more accurate but slower. Q5 and Q8 use less memory.", items: newWhisperModels) { model in
          downloadRow(model.displayName, size: model.megabytes, file: model.fileURL) {
            try await settings.download(model)
          }
        }
        if newLanguages.isEmpty && newWhisperModels.isEmpty {
          Text("No other models found")
            .foregroundColor(.secondary)
        }
      } header: {
        Text("Get more models")
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .onChange(of: settings.config.language) { _ in
      settings.save()
      refreshMenuBar()
    }
    .onChange(of: settings.config.translateToEnglish) { _ in settings.save() }
    .onChange(of: settings.config.vocabulary) { _ in settings.save() }
    .onChange(of: settings.config.autoUnload.enabled) { _ in settings.save() }
    .onChange(of: settings.config.autoUnload.timeoutMinutes) { _ in settings.save() }
  }

  private var languageRow: some View {
    let config = settings.config
    let languages = config.modelLanguages
    return VStack(alignment: .leading, spacing: 4) {
      LabeledContent {
        if languages.count > 1 {
          Picker("", selection: Binding(get: { config.usedLanguage }, set: { settings.config.language = $0 })) {
            ForEach([.auto] + languages, id: \.self) { language in
              Text(language.name).tag(language)
            }
          }
          .labelsHidden()
          .fixedSize()
        } else {
          Text(config.usedLanguage.name)
        }
      } label: {
        Label("Language", systemImage: "character.bubble")
          .symbolRenderingMode(.hierarchical)
      }
      if let note = config.languageNote {
        Text(note)
          .font(.caption)
          .foregroundColor(.red)
      }
      Text(languageHelp)
        .font(.caption)
        .foregroundColor(.secondary)
    }
  }

  private var languageHelp: String {
    let help = "Languages that the current selected model supports. To get other languages choose another model"
    return settings.config.currentModel == .tinyasr ? "\(help) or download them below." : "\(help)."
  }

  private func yourModelRow(_ model: ModelInfo) -> some View {
    let isSelected = model == settings.config.currentModel
    return Button {
      settings.config.currentModel = model
      settings.save()
      refreshMenuBar()
    } label: {
      HStack {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .foregroundColor(isSelected ? .accentColor : .secondary)
        Text(model.displayName)
        Spacer()
        if model == .tinyasr {
          Text(settings.config.downloadedLanguages.map(\.name).joined(separator: ", "))
            .lineLimit(1)
            .font(.caption)
            .foregroundColor(.secondary)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var newLanguages: [TinyAsrLanguage] {
    let downloaded = settings.config.downloadedLanguages
    return TinyAsrLanguage.all.filter { !downloaded.contains($0) && matchesSearch("TinyASR \($0.name)") }
  }

  private var newWhisperModels: [WhisperModel] {
    WhisperModel.allCases.filter {
      !settings.availableModels.contains(.whisper($0)) && matchesSearch("Whisper \($0.displayName)")
    }
  }

  private func matchesSearch(_ name: String) -> Bool {
    search.isEmpty || name.localizedCaseInsensitiveContains(search)
  }

  @ViewBuilder
  private func group<Item: Hashable, Row: View>(
    _ title: String, note: String, items: [Item], @ViewBuilder row: @escaping (Item) -> Row
  ) -> some View {
    if !items.isEmpty {
      DisclosureGroup(
        isExpanded: Binding(
          get: { !search.isEmpty || openGroups.contains(title) },
          set: { isOpen in
            if isOpen { openGroups.insert(title) } else { openGroups.remove(title) }
          })
      ) {
        ForEach(items, id: \.self) { row($0) }
      } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text("\(title) (\(items.count))")
          Text(note)
            .font(.caption)
            .foregroundColor(.secondary)
        }
      }
    }
  }

  private func downloadRow(
    _ name: String, size: Int? = nil, file: URL, isOnDisk: Bool = false, download: @escaping () async throws -> Void
  ) -> some View {
    HStack {
      Text(name)
      if let size {
        Text(ByteCountFormatter.string(fromByteCount: Int64(size) * 1_000_000, countStyle: .file))
          .foregroundColor(.secondary)
      }
      Spacer()
      if let progress = settings.downloads[file] {
        ProgressView(value: progress)
          .frame(width: 100)
        Text("\(Int(progress * 100))%")
          .font(.caption)
          .foregroundColor(.secondary)
          .monospacedDigit()
          .frame(width: 40, alignment: .trailing)
      } else {
        Button(isOnDisk ? "Add" : "Download") {
          Task { @MainActor in
            do {
              try await download()
              refreshMenuBar()
            } catch {
              let alert = NSAlert()
              alert.messageText = "Download Failed"
              alert.informativeText = error.localizedDescription
              alert.alertStyle = .warning
              alert.addButton(withTitle: "OK")
              alert.runModal()
            }
          }
        }
        .help(isOnDisk ? "Already on this Mac, it came with another language." : "")
      }
    }
    .padding(.leading, 23)
    .padding(.vertical, 2)
  }

  private func refreshMenuBar() {
    NotificationCenter.default.post(name: NSNotification.Name("RefreshMenuBar"), object: nil)
  }
}

private extension View {
  /// Turns off a setting that the selected model does not use and says so on hover.
  func faded(_ isFaded: Bool) -> some View {
    disabled(isFaded)
      .opacity(isFaded ? 0.4 : 1)
      .contentShape(Rectangle())
      .help(isFaded ? "The selected model does not use this setting." : "")
  }
}

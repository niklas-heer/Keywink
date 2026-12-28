import Defaults
import KeyboardShortcuts
import LaunchAtLogin
import Settings
import SwiftUI
import UniformTypeIdentifiers

struct GeneralPane: View {
  private let contentWidth = 720.0
  @EnvironmentObject private var config: UserConfig
  @Default(.configDir) var configDir

  var body: some View {
    Settings.Container(contentWidth: contentWidth) {
      Settings.Section(
        title: "Config", bottomDivider: true, verticalAlignment: .top
      ) {
        VStack(alignment: .leading, spacing: 8) {
          // AppKit-backed editor for maximum smoothness
          ConfigOutlineEditorView(root: $config.root)
            .frame(height: 400)
            .overlay(
              RoundedRectangle(cornerRadius: 12)
                .inset(by: 1)
                .stroke(Color.primary, lineWidth: 1)
                .opacity(0.1)
            )

          if let fileError = config.fileError {
            WarningBox {
              Text(
                "Keywink cannot read \(config.url.lastPathComponent), so it keeps the last version."
              )
              .font(.callout)
              .fontWeight(.semibold)
              Text("\(fileError) Fix the file in your editor and Keywink loads it by itself.")
                .font(.caption)
            }
          }

          if !config.validationErrors.isEmpty {
            ValidationWarningView(errors: config.validationErrors)
              .transition(.opacity)
          }

          HStack {
            // Left-aligned buttons
            HStack(spacing: 8) {
              Button(action: {
                config.root.actions.append(.action(Action(key: "", type: .application, value: "")))
              }) {
                Image(systemName: "rays")
                Text("Add Action")
              }

              Button(action: {
                config.root.actions.append(.group(Group(key: "", actions: [])))
              }) {
                Image(systemName: "folder")
                Text("Add Group")
              }

              Divider()
                .frame(height: 20)

              Button("Read from file") {
                config.reloadFromFile()
              }
            }

            Spacer()

            // Right-aligned buttons
            HStack(spacing: 8) {
              Button(action: {
                NotificationCenter.default.post(name: .lkExpandAll, object: nil)
              }) {
                Image(systemName: "chevron.down")
                Text("All")
              }

              Button(action: {
                NotificationCenter.default.post(name: .lkCollapseAll, object: nil)
              }) {
                Image(systemName: "chevron.right")
                Text("All")
              }

              Button(action: {
                NotificationCenter.default.post(name: .lkSortAZ, object: nil)
              }) {
                Image(systemName: "arrow.up.arrow.down")
                Text("Sort")
              }
            }
          }
        }
      }

      Settings.Section(title: "Shortcuts", verticalAlignment: .top) {
        Grid(alignment: .leading, verticalSpacing: 8) {
          GridRow {
            Text("Activate")
            KeyboardShortcuts.Recorder(
              shortcut: Binding(
                get: { GlobalShortcuts.shortcut(for: .activate) },
                set: { GlobalShortcuts.set($0, for: .activate) }))
          }
          GridRow {
            Text("Repeat last action")
            KeyboardShortcuts.Recorder(
              shortcut: Binding(
                get: { GlobalShortcuts.shortcut(for: .repeatLastAction) },
                set: { GlobalShortcuts.set($0, for: .repeatLastAction) }))
          }
          GridRow {
            Text("Open the current app's group")
            KeyboardShortcuts.Recorder(
              shortcut: Binding(
                get: { GlobalShortcuts.shortcut(for: .openCurrentAppGroup) },
                set: { GlobalShortcuts.set($0, for: .openCurrentAppGroup) }))
          }
        }
      }

      Settings.Section(title: "Theme", verticalAlignment: .top) {
        ThemePicker()
      }

      Settings.Section(title: "App", bottomDivider: true) {
        LaunchAtLogin.Toggle()
      }

      Settings.Section(title: "Import", verticalAlignment: .top) {
        VStack(alignment: .leading, spacing: 4) {
          Button("Import configuration…", action: importConfiguration)
          Text(
            "Reads a Keywink or Leader Key configuration in JSON, TOML, or KDL, validates it, and converts it to the current format. Your current configuration is backed up first."
          )
          .font(.caption)
          .foregroundColor(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private func importConfiguration() {
    let panel = NSOpenPanel()
    panel.title = "Import configuration"
    panel.allowedContentTypes =
      [.json]
      + ["toml", "kdl"].compactMap {
        UTType(filenameExtension: $0, conformingTo: .text)
      }
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    let leaderKeyDirectory = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask
    ).first?.appendingPathComponent("Leader Key", isDirectory: true)
    if let leaderKeyDirectory, FileManager.default.fileExists(atPath: leaderKeyDirectory.path) {
      panel.directoryURL = leaderKeyDirectory
    }
    guard panel.runModal() == .OK, let source = panel.url else { return }

    let confirmation = NSAlert()
    confirmation.messageText = "Replace your shortcuts or add to them?"
    confirmation.informativeText =
      "Replace writes the selected configuration in the current format (\(config.format.displayName)) and keeps a backup of yours beside it. Merge adds its shortcuts to yours; where a key is taken, yours stays. The selected file does not change. Global shortcuts recorded in Settings and app preferences are not imported."
    confirmation.addButton(withTitle: "Replace")
    confirmation.addButton(withTitle: "Merge")
    confirmation.addButton(withTitle: "Cancel")
    let choice = confirmation.runModal()
    if choice == .alertSecondButtonReturn { return merge(from: source) }
    guard choice == .alertFirstButtonReturn else { return }

    do {
      let backupURL = try config.importConfig(from: source)
      let result = NSAlert()
      result.messageText = "Configuration imported"
      result.informativeText =
        backupURL.map { "Previous configuration saved at \($0.path)." }
        ?? "Keywink is ready to use the imported configuration."
      result.runModal()
    } catch {
      NSAlert(error: error).runModal()
    }
  }
}

extension GeneralPane {
  private func merge(from source: URL) {
    do {
      let skipped = try config.mergeConfig(from: source)
      let result = NSAlert()
      result.messageText = "Shortcuts merged"
      result.informativeText =
        skipped == 0
        ? "Every shortcut was added."
        : "\(skipped) \(skipped == 1 ? "shortcut was" : "shortcuts were") left out because the key is already in use."
      result.runModal()
    } catch {
      NSAlert(error: error).runModal()
    }
  }
}

struct GeneralPane_Previews: PreviewProvider {
  static var previews: some View {
    return GeneralPane()
      .environmentObject(UserConfig())
  }
}

/// Compact banner that surfaces validation issues directly in the settings UI.
private struct ValidationWarningView: View {
  private let errors: [ValidationError]
  private let maxVisibleErrors = 3

  init(errors: [ValidationError]) {
    self.errors = errors
  }

  var body: some View {
    WarningBox {
      Text(warningTitle)
        .font(.callout)
        .fontWeight(.semibold)

      VStack(alignment: .leading, spacing: 2) {
        ForEach(Array(errors.prefix(maxVisibleErrors))) { error in
          Text("• \(error.message)")
            .font(.caption)
        }

        if errors.count > maxVisibleErrors {
          Text("• …and \(errors.count - maxVisibleErrors) more issues")
            .font(.caption)
        }

        Text(
          "Configuration saves continue, but shortcuts tied to these keys may misbehave until fixed."
        )
        .font(.caption)
        .padding(.top, 4)
      }
    }
  }

  private var warningTitle: String {
    let count = errors.count
    let issueText = count == 1 ? "1 issue" : "\(count) issues"
    let pronoun = count == 1 ? "it" : "they"
    return "Configuration has \(issueText). Some shortcuts may not work until \(pronoun) are fixed."
  }
}

private struct WarningBox<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: 6) { content }
      .padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color(nsColor: .textBackgroundColor))
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(Color.red.opacity(0.6), lineWidth: 1)
      )
      .cornerRadius(8)
      .foregroundColor(.red)
  }
}

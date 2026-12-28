import Defaults
import SwiftUI
import UniformTypeIdentifiers

/// Chooses between Key Guide, Leader Key's original themes, and skins.
struct ThemePicker: View {
  @Default(.theme) private var theme
  @Default(.skin) private var skinID
  @ObservedObject private var library = SkinLibrary.shared

  /// One entry in the menu.
  enum Look: Hashable {
    case theme(Theme)
    case skin(String)
  }

  private var selection: Binding<Look> {
    Binding(
      get: { theme == .skin ? .skin(skinID) : .theme(theme) },
      set: { look in
        switch look {
        case .theme(let value): theme = value
        case .skin(let id): select(id)
        }
      })
  }

  private var current: Skin? { theme == .skin ? library.skin(id: skinID) : nil }

  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      controls
      Spacer(minLength: 0)
      if let preview = current?.preview {
        Image(nsImage: preview)
          .resizable()
          .scaledToFit()
          .frame(maxWidth: 220, maxHeight: 120, alignment: .topTrailing)
          .accessibilityHidden(true)
      }
    }
    .onAppear { library.refresh() }
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 8) {
        Picker("Theme", selection: selection) {
          Text(Theme.name(.topEdge)).tag(Look.theme(.topEdge))
          Section("Leader Key originals") {
            ForEach(Theme.originals, id: \.self) { value in
              Text(Theme.name(value)).tag(Look.theme(value))
            }
          }
          Section("Skins") {
            ForEach(library.skins) { skin in
              Text(skin.manifest.name).tag(Look.skin(skin.id))
            }
            if theme == .skin, current == nil {
              Text("\(skinID) (missing)").tag(Look.skin(skinID))
            }
          }
        }
        .frame(width: 220)
        .labelsHidden()

        Button("Try it") { (NSApp.delegate as? AppDelegate)?.show() }
          .fixedSize()

        Menu("Skins") {
          Button("Create a Skin…", action: create)
          Button("Install a Skin…", action: install)
          Divider()
          if let current, !current.isBuiltIn {
            Button("Show “\(current.manifest.name)” in Finder") {
              NSWorkspace.shared.activateFileViewerSelecting([current.folder])
            }
          }
          Button("Open Skins Folder", action: openFolder)
          Link(
            "How to Make a Skin",
            destination: URL(
              string: "https://github.com/niklas-heer/Keywink/blob/main/docs/skins.md")!)
        }
        .fixedSize()
      }

      if let caption {
        Text(caption)
          .font(.caption)
          .foregroundColor(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      ForEach(library.broken) { problem in
        Text("“\(problem.id)” cannot be used. \(problem.reason)")
          .font(.caption)
          .foregroundColor(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private var caption: String? {
    guard theme == .skin else { return nil }
    guard let current else {
      return "This skin is not in the skins folder, so Keywink shows Key Guide instead."
    }
    let author = current.manifest.author.map { "By \($0)." }
    let text = [current.manifest.description, author].compactMap { $0 }.joined(separator: " ")
    return text.isEmpty ? nil : text
  }

  private func select(_ id: String) {
    skinID = id
    theme = .skin
  }

  private func create() {
    let alert = NSAlert()
    alert.messageText = "Name your skin"
    alert.informativeText =
      "Keywink copies a small starter skin and opens its folder. Edit skin.css, and the guide changes each time you save."
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    field.stringValue = "My Skin"
    alert.accessoryView = field
    alert.window.initialFirstResponder = field
    alert.addButton(withTitle: "Create")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    attempt {
      let skin = try library.create(named: field.stringValue)
      select(skin.id)
      NSWorkspace.shared.activateFileViewerSelecting([
        skin.folder.appendingPathComponent("skin.css")
      ])
    }
  }

  private func install() {
    let panel = NSOpenPanel()
    panel.title = "Install a skin"
    panel.message = "Choose a skin folder or a ZIP file."
    panel.allowedContentTypes = [.zip, .folder]
    panel.canChooseDirectories = true
    guard panel.runModal() == .OK, let source = panel.url else { return }
    attempt { select(try library.install(from: source).id) }
  }

  private func openFolder() {
    attempt {
      try FileManager.default.createDirectory(
        at: library.userDirectory, withIntermediateDirectories: true)
      NSWorkspace.shared.open(library.userDirectory)
    }
  }

  private func attempt(_ work: () throws -> Void) {
    do { try work() } catch { NSAlert(error: error).runModal() }
  }
}

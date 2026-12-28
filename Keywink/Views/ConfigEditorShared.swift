import AppKit
import ObjectiveC

enum ConfigEditorUI {
  static func setButtonTitle(_ button: NSButton, text: String, placeholder: Bool) {
    let attr = NSMutableAttributedString(string: text)
    let color: NSColor = placeholder ? .secondaryLabelColor : .labelColor
    attr.addAttribute(
      .foregroundColor, value: color, range: NSRange(location: 0, length: attr.length))
    button.title = text
    button.attributedTitle = attr
  }

  /// A line in the More menu. `isOn` shows a check mark.
  struct MenuEntry {
    let title: String
    var isOn = false
    let run: () -> Void
  }

  static func presentMoreMenu(
    anchor: NSView?,
    entries: [MenuEntry] = [],
    onDuplicate: @escaping () -> Void,
    onDelete: @escaping () -> Void
  ) {
    guard let anchor else { return }
    let menu = NSMenu()
    let groups = [
      entries,
      [MenuEntry(title: "Duplicate", run: onDuplicate), MenuEntry(title: "Delete", run: onDelete)],
    ].filter { !$0.isEmpty }
    for (index, group) in groups.enumerated() {
      if index > 0 { menu.addItem(.separator()) }
      for entry in group {
        let item = ClosureMenuItem(title: entry.title, run: entry.run)
        item.state = entry.isOn ? .on : .off
        menu.addItem(item)
      }
    }
    let point = NSPoint(x: 0, y: anchor.bounds.height)
    menu.popUp(positioning: nil, at: point, in: anchor)
  }

  private final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void

    init(title: String, run: @escaping () -> Void) {
      self.run = run
      super.init(title: title, action: #selector(perform as () -> Void), keyEquivalent: "")
      target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func perform() { run() }
  }

  /// Asks for a text. `multiline` gives room for long commands and snippets.
  static func promptText(
    title: String, info: String? = nil, initial: String, multiline: Bool = false,
    onOK: (String) -> Void
  ) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = info ?? (multiline ? "Press ⌥↩ for a new line." : "")
    alert.addButton(withTitle: "OK")
    alert.addButton(withTitle: "Cancel")
    let field = multiline ? NSTextField(wrappingLabelWithString: initial) : NSTextField()
    field.stringValue = initial
    field.isEditable = true
    field.isSelectable = true
    field.isBezeled = true
    field.drawsBackground = true
    field.backgroundColor = .textBackgroundColor
    if multiline {
      field.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    }
    field.frame =
      multiline
      ? NSRect(x: 0, y: 0, width: 420, height: 130) : NSRect(x: 0, y: 0, width: 300, height: 22)
    alert.accessoryView = field
    // Focus and select all when the dialog opens
    alert.window.initialFirstResponder = field
    field.selectText(nil)
    if alert.runModal() == .alertFirstButtonReturn { onOK(field.stringValue) }
  }

  /// Asks for a global shortcut until it is valid or cancelled. Empty removes it.
  static func promptGlobalShortcut(initial: String?, onOK: (String?) -> Void) {
    var text = initial ?? ""
    var problem: String?
    while true {
      var entered: String?
      let example = "Works in every app without opening the guide. Example: hyper+t or cmd+alt+t."
      promptText(
        title: "Global Shortcut",
        info: [problem, example].compactMap { $0 }.joined(separator: "\n"),
        initial: text
      ) { entered = $0.trimmingCharacters(in: .whitespaces) }
      guard let entered else { return }
      if entered.isEmpty { return onOK(nil) }
      do {
        _ = try GlobalShortcuts.parse(entered)
        return onOK(entered)
      } catch {
        text = entered
        problem = "\((error as? KeySimulator.ParseError)?.message ?? "Invalid shortcut")."
      }
    }
  }

  static func globalShortcutTitle(_ shortcut: String?) -> String {
    shortcut.map { "Global Shortcut: \($0)…" } ?? "Global Shortcut…"
  }

  static func presentIconMenu(
    anchor: NSView?,
    onPickAppIcon: @escaping () -> Void,
    onPickSymbol: @escaping () -> Void,
    onPickImage: @escaping () -> Void,
    onClear: @escaping () -> Void
  ) {
    guard let anchor else { return }
    let menu = NSMenu()
    menu.addItem(
      withTitle: "App Icon…",
      action: #selector(MenuHandler.pickAppIcon),
      keyEquivalent: ""
    )
    menu.addItem(
      withTitle: "Symbol…",
      action: #selector(MenuHandler.pickSymbol),
      keyEquivalent: ""
    )
    menu.addItem(
      withTitle: "Image File…",
      action: #selector(MenuHandler.pickImage),
      keyEquivalent: ""
    )
    menu.addItem(NSMenuItem.separator())
    menu.addItem(withTitle: "Clear", action: #selector(MenuHandler.clearIcon), keyEquivalent: "")
    let handler = MenuHandler(
      onPickAppIcon: onPickAppIcon,
      onPickSymbol: onPickSymbol,
      onPickImage: onPickImage,
      onClearIcon: onClear
    )
    for item in menu.items { item.target = handler }
    objc_setAssociatedObject(
      menu,
      &handlerAssociationKey,
      handler,
      .OBJC_ASSOCIATION_RETAIN_NONATOMIC
    )
    let point = NSPoint(x: 0, y: anchor.bounds.height)
    menu.popUp(positioning: nil, at: point, in: anchor)
  }

  private static var handlerAssociationKey: UInt8 = 0

  private final class MenuHandler: NSObject {
    let onPickAppIcon: (() -> Void)?
    let onPickSymbol: (() -> Void)?
    let onPickImage: (() -> Void)?
    let onClearIcon: (() -> Void)?

    init(
      onPickAppIcon: (() -> Void)? = nil,
      onPickSymbol: (() -> Void)? = nil,
      onPickImage: (() -> Void)? = nil,
      onClearIcon: (() -> Void)? = nil
    ) {
      self.onPickAppIcon = onPickAppIcon
      self.onPickSymbol = onPickSymbol
      self.onPickImage = onPickImage
      self.onClearIcon = onClearIcon
    }

    @objc func pickAppIcon() { onPickAppIcon?() }
    @objc func pickSymbol() { onPickSymbol?() }
    @objc func pickImage() { onPickImage?() }
    @objc func clearIcon() { onClearIcon?() }
  }
}

/// Icon for an explicit `iconPath`: an app bundle, an image file, or an SF Symbol name.
func resolvedCustomIcon(_ iconPath: String?) -> NSImage? {
  guard let iconPath, !iconPath.isEmpty else { return nil }
  if iconPath.hasSuffix(".app") { return NSWorkspace.shared.icon(forFile: iconPath) }
  if CustomIcon.isImagePath(iconPath) {
    return CustomIcon.image(atPath: iconPath, size: NSSize(width: 28, height: 28))
  }
  return NSImage(systemSymbolName: iconPath, accessibilityDescription: nil)
}

extension Action {
  func resolvedIcon() -> NSImage? {
    if let icon = resolvedCustomIcon(iconPath) { return icon }
    switch type {
    case .application:
      return NSWorkspace.shared.icon(forFile: value)
    case .url:
      return NSImage(systemSymbolName: "link", accessibilityDescription: nil)
    case .command:
      return NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
    case .folder:
      return NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
    case .text:
      return NSImage(systemSymbolName: "text.cursor", accessibilityDescription: nil)
    case .shortcut:
      return NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
    default:
      return NSImage(systemSymbolName: "questionmark", accessibilityDescription: nil)
    }
  }
}

extension Group {
  func resolvedIcon() -> NSImage? {
    if let icon = resolvedCustomIcon(iconPath) { return icon }
    return NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
  }
}

import AppKit
import KeyboardShortcuts

/// Keywink's single entry point for persisted global shortcuts.
///
/// KeyboardShortcuts can only store shortcuts in `UserDefaults.standard`, which the hosted
/// test bundle shares with the real app. Routing every read and write through this type lets
/// the test host keep shortcuts in memory, so tests never display, overwrite, or delete the
/// user's shortcuts. Outside tests every call goes straight to KeyboardShortcuts, which also
/// registers and unregisters the matching hotkey.
@MainActor
enum GlobalShortcuts {
  /// Name under which the global shortcut of a first-level group is stored.
  nonisolated static func groupName(for key: String) -> KeyboardShortcuts.Name {
    KeyboardShortcuts.Name("group-\(key)")
  }

  static func shortcut(for name: KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
    if RuntimeEnvironment.isRunningTests {
      return memory[name.rawValue]
    }
    return KeyboardShortcuts.getShortcut(for: name)
  }

  /// Stores `shortcut`, or removes the stored shortcut when `nil`.
  static func set(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name) {
    if RuntimeEnvironment.isRunningTests {
      memory[name.rawValue] = shortcut
      return
    }
    KeyboardShortcuts.setShortcut(shortcut, for: name)
  }

  static func remove(_ name: KeyboardShortcuts.Name) {
    set(nil, for: name)
  }

  /// Keys of first-level groups in `root` that have a stored global shortcut. Keys that no
  /// longer name a group are ignored so a deleted or renamed group never keeps its hotkey.
  nonisolated static func activeGroupKeys(in root: Group, stored: Set<String>) -> Set<String> {
    let groupKeys = root.actions.compactMap { item -> String? in
      guard case .group(let group) = item, let key = group.key, !key.isEmpty else { return nil }
      return key
    }
    return stored.intersection(groupKeys)
  }

  /// A global shortcut written in the configuration, for an item at any depth.
  struct Configured: Equatable {
    /// Position of the item: indices into the nested `actions` arrays.
    let path: [Int]
    let shortcut: KeyboardShortcuts.Shortcut
  }

  /// Every `globalShortcut` in the configuration with the position of its item.
  nonisolated static func configuredTexts(in root: Group) -> [(path: [Int], text: String)] {
    var result: [(path: [Int], text: String)] = []
    func walk(_ group: Group, _ path: [Int]) {
      for (index, entry) in group.actions.enumerated() {
        let itemPath = path + [index]
        if let text = entry.item.globalShortcut, !text.isEmpty { result.append((itemPath, text)) }
        if case .group(let nested) = entry { walk(nested, itemPath) }
      }
    }
    walk(root, [])
    return result
  }

  /// Usable shortcuts from the configuration. Invalid ones are skipped here and reported by
  /// `ConfigValidator`; of two identical ones the first wins.
  nonisolated static func configured(in root: Group) -> [Configured] {
    var seen: Set<KeySimulator.Shortcut> = []
    return configuredTexts(in: root).compactMap { path, text in
      guard let parsed = try? parse(text), seen.insert(parsed).inserted else { return nil }
      return Configured(path: path, shortcut: keyboardShortcut(parsed))
    }
  }

  /// Parses a global shortcut. A plain letter would stop working in every app, so only
  /// function keys may go without a modifier.
  nonisolated static func parse(_ text: String) throws -> KeySimulator.Shortcut {
    let shortcut = try KeySimulator.parse(text)
    let modifiers: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate]
    guard !shortcut.flags.isDisjoint(with: modifiers) || shortcut.isFunctionKey else {
      throw KeySimulator.ParseError.missingModifier
    }
    return shortcut
  }

  nonisolated static func keyboardShortcut(
    _ shortcut: KeySimulator.Shortcut
  ) -> KeyboardShortcuts.Shortcut {
    var modifiers: NSEvent.ModifierFlags = []
    if shortcut.flags.contains(.maskCommand) { modifiers.insert(.command) }
    if shortcut.flags.contains(.maskShift) { modifiers.insert(.shift) }
    if shortcut.flags.contains(.maskAlternate) { modifiers.insert(.option) }
    if shortcut.flags.contains(.maskControl) { modifiers.insert(.control) }
    return KeyboardShortcuts.Shortcut(
      KeyboardShortcuts.Key(rawValue: Int(shortcut.keyCode)), modifiers: modifiers)
  }

  /// Backing store for the test host. Never used outside tests.
  private static var memory: [String: KeyboardShortcuts.Shortcut] = [:]
}

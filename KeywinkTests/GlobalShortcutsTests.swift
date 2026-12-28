import KeyboardShortcuts
import XCTest

@testable import Keywink

final class GlobalShortcutsTests: XCTestCase {
  private let shortcut = KeyboardShortcuts.Shortcut(.k, modifiers: [.command, .option])

  @MainActor
  func testStoresShortcutsWithoutTouchingTheRealPreferences() {
    let key = "test-\(UUID().uuidString)"
    let name = GlobalShortcuts.groupName(for: key)
    let defaultsKey = "KeyboardShortcuts_\(name.rawValue)"
    defer { GlobalShortcuts.remove(name) }

    XCTAssertNil(GlobalShortcuts.shortcut(for: name))

    GlobalShortcuts.set(shortcut, for: name)
    XCTAssertEqual(GlobalShortcuts.shortcut(for: name), shortcut)
    XCTAssertNil(
      UserDefaults.standard.object(forKey: defaultsKey),
      "the test host must keep shortcuts in memory, not in the app's preferences")
    XCTAssertNil(KeyboardShortcuts.getShortcut(for: name))

    GlobalShortcuts.remove(name)
    XCTAssertNil(GlobalShortcuts.shortcut(for: name))
  }

  func testActiveGroupKeysDropShortcutsOfMissingGroups() {
    let root = Group(
      key: nil,
      actions: [
        .group(Group(key: "o", actions: [])),
        .group(Group(key: "m", actions: [])),
        .group(Group(key: "", actions: [])),
        .action(Action(key: "w", type: .url, value: "https://example.com")),
      ])

    let active = GlobalShortcuts.activeGroupKeys(in: root, stored: ["o", "w", "x", ""])

    XCTAssertEqual(active, ["o"])
  }

  func testActiveGroupKeysIgnoreNestedGroups() {
    let nested = Group(key: "n", actions: [])
    let root = Group(
      key: nil,
      actions: [.group(Group(key: "o", actions: [.group(nested)]))])

    XCTAssertEqual(GlobalShortcuts.activeGroupKeys(in: root, stored: ["o", "n"]), ["o"])
  }

  func testReadsConfiguredShortcutsAtAnyDepth() {
    let root = Group(
      key: nil,
      actions: [
        .group(
          Group(
            key: "o", globalShortcut: "hyper+o",
            actions: [
              .action(Action(key: "t", type: .command, value: ":", globalShortcut: "cmd+f5")),
              .action(Action(key: "u", type: .command, value: ":", globalShortcut: "x")),
              .action(Action(key: "v", type: .command, value: ":", globalShortcut: "hyper+o")),
            ]))
      ])

    XCTAssertEqual(
      GlobalShortcuts.configured(in: root),
      [
        .init(
          path: [0], shortcut: .init(.o, modifiers: [.command, .option, .control, .shift])),
        .init(path: [0, 0], shortcut: .init(.f5, modifiers: [.command])),
      ], "plain letters and repeated shortcuts are left out")
    XCTAssertEqual(
      ConfigValidator.validate(group: root).map(\.path).sorted { $0.count < $1.count },
      [[0], [0, 1], [0, 2]].sorted { $0.count < $1.count })
  }

  func testFunctionKeysNeedNoModifier() throws {
    XCTAssertNoThrow(try GlobalShortcuts.parse("f6"))
    XCTAssertThrowsError(try GlobalShortcuts.parse("shift+a"))
  }
}

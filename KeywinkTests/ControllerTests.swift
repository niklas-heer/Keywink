import Cocoa
import Defaults
import XCTest

@testable import Keywink

final class ControllerTests: XCTestCase {
  private var directory: URL!
  private var config: UserConfig!
  private var controller: Controller!
  private var ranActions: [String] = []
  private var modifiers: NSEvent.ModifierFlags = []
  private var sourceApp = "test.editor"

  @MainActor
  override func setUpWithError() throws {
    try super.setUpWithError()
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let directoryPath = directory.path
    config = UserConfig(
      defaultDirectoryResolver: { directoryPath },
      configDirectoryReader: { directoryPath }, configDirectoryWriter: { _ in })
    let fixture = Data(
      """
      {"actions":[
        {"key":"x","type":"command","label":"No-op","value":":"},
        {"key":"y","type":"url","label":"Example","value":"https://example.com"},
        {"key":"g","type":"group","label":"Mail","app":"com.apple.mail","actions":[
          {"key":"n","type":"command","label":"New","value":"new"}
        ]}
      ]}
      """.utf8)
    try fixture.write(to: config.url)
    config.ensureAndLoad()
    let state = UserState(userConfig: config)
    controller = Controller(
      userState: state, userConfig: config,
      usage: UsageStatistics(defaults: UserDefaults(suiteName: "ControllerTests-\(UUID())")!),
      sourceApplication: { [weak self] in (self?.sourceApp ?? "", "Editor") },
      pressedModifiers: { [weak self] in self?.modifiers ?? [] },
      actionRunner: { [weak self] action in self?.ranActions.append(action.value) })
    settle()
  }

  override func tearDownWithError() throws {
    controller.window?.orderOut(nil)
    controller = nil
    try? FileManager.default.removeItem(at: directory)
    try super.tearDownWithError()
  }

  @MainActor
  func testRepeatRunsTheLastActionAgain() {
    controller.repeatLastAction()
    XCTAssertEqual(ranActions, [], "nothing to repeat before an action ran")

    controller.show()
    settle()
    controller.handleKey("x", withModifiers: [])
    settle()
    XCTAssertEqual(ranActions, [":"])

    controller.repeatLastAction()
    XCTAssertEqual(ranActions, [":", ":"])
    XCTAssertEqual(controller.lastAction?.key, "x")
  }

  @MainActor
  func testStickyActionKeepsThePanelOpenWhileAnotherAppTakesFocus() {
    Defaults[.modifierKeyConfiguration] = .controlGroupOptionSticky
    controller.show()
    settle()

    controller.handleKey("y", withModifiers: [.option])
    XCTAssertEqual(ranActions, ["https://example.com"])
    XCTAssertTrue(controller.window.isVisible, "sticky mode keeps the panel open")
    XCTAssertTrue(controller.shouldStayOpenAfterResigningKey(now: Date()))
    XCTAssertFalse(
      controller.shouldStayOpenAfterResigningKey(
        now: Date().addingTimeInterval(Controller.stickyGracePeriod + 1)),
      "the grace period ends so a deliberate focus change still hides the panel")

    controller.windowDidResignKey()
    settle()
    XCTAssertTrue(controller.window.isVisible, "losing key status inside the grace period")

    controller.hide()
    settle()
    XCTAssertFalse(controller.shouldStayOpenAfterResigningKey(now: Date()))
    XCTAssertFalse(controller.window.isVisible)
  }

  @MainActor
  func testNormalActionHidesThePanel() {
    controller.show()
    settle()
    controller.handleKey("x", withModifiers: [])
    settle()
    XCTAssertFalse(controller.window.isVisible)
    XCTAssertFalse(controller.shouldStayOpenAfterResigningKey(now: Date()))
  }

  @MainActor
  func testTriggersConfiguredItemsWithoutTheGuide() {
    controller.trigger(at: [2, 0])
    XCTAssertEqual(ranActions, ["new"])
    XCTAssertFalse(controller.window.isVisible)

    controller.trigger(at: [2])
    XCTAssertTrue(controller.window.isVisible)
    XCTAssertEqual(controller.userState.keyPath, ["g"])

    controller.trigger(at: [9])
    XCTAssertEqual(ranActions, ["new"], "a path that no longer exists does nothing")
  }

  @MainActor
  func testOpensTheGroupOfTheCurrentApp() {
    controller.openCurrentAppGroup()
    XCTAssertEqual(controller.userState.keyPath, [], "no group for this app opens the root")
    controller.hide()
    settle()
    sourceApp = "com.apple.Mail"
    controller.openCurrentAppGroup()
    XCTAssertEqual(controller.userState.keyPath, ["g"])
  }

  /// Hyper+W, then Y while Hyper is still down: the held modifiers belong to the first press.
  @MainActor
  func testModifiersHeldFromTheActivationShortcutDoNotCount() throws {
    let hyper: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
    modifiers = hyper
    controller.show()
    controller.keyDown(with: try key("Y", ignoring: "Y", code: 16, modifiers: hyper))
    settle()
    XCTAssertEqual(ranActions, ["https://example.com"])
    XCTAssertFalse(controller.window.isVisible, "held ⌥ must not switch on sticky mode")
  }

  @MainActor
  func testModifiersCountAgainOnceReleased() throws {
    Defaults[.modifierKeyConfiguration] = .controlGroupOptionSticky
    modifiers = [.option]
    controller.show()
    controller.modifiersChanged([])
    controller.keyDown(with: try key("x", ignoring: "x", code: 7, modifiers: [.option]))
    settle()
    XCTAssertEqual(ranActions, [":"])
    XCTAssertTrue(controller.window.isVisible, "⌥ pressed again means sticky mode")
  }

  @MainActor
  func testClosesByItselfAfterTheChosenTime() {
    Defaults[.autoHideSeconds] = 1
    defer { Defaults.reset(.autoHideSeconds) }
    controller.show()
    settle()
    XCTAssertTrue(controller.window.isVisible)
    let closed = expectation(description: "closed")
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { closed.fulfill() }
    wait(for: [closed], timeout: 3)
    XCTAssertFalse(controller.window.isVisible)
  }

  @MainActor
  func testActionsRunWithoutWaitingForAnAnimation() {
    controller.show()
    settle()
    controller.handleKey("x", withModifiers: [])
    XCTAssertEqual(ranActions, [":"])
    XCTAssertFalse(controller.window.isVisible)
  }

  /// Every theme and a skin must open, take keys, and close.
  @MainActor
  func testEveryThemeOpensAndCloses() {
    defer { Defaults.reset(.theme, .skin) }
    Defaults[.skin] = "Phosphor"
    for theme in [Theme.topEdge] + Theme.originals + [.skin] {
      Defaults[.theme] = theme
      waitUntil("\(theme) is ready") {
        type(of: self.controller.window!) == Theme.classFor(theme)
      }
      controller.show()
      waitUntil("\(theme) opens") {
        self.controller.window.isVisible && self.controller.window.alphaValue == 1
      }
      controller.handleKey("g", withModifiers: [])
      controller.handleKey("?", withModifiers: [])
      XCTAssertEqual(controller.userState.keyPath, ["g"], "\(theme)")
      controller.hide()
      waitUntil("\(theme) closes") { !self.controller.window.isVisible }
    }
  }

  @MainActor
  func testChangingTheThemeKeepsTheGuideOpen() {
    defer { Defaults.reset(.theme, .skin) }
    controller.show()
    waitUntil("the guide opens") { self.controller.window.alphaValue == 1 }
    Defaults[.skin] = "Phosphor"
    Defaults[.theme] = .skin
    waitUntil("the skin takes over") {
      self.controller.window is SkinWindow && self.controller.window.isVisible
        && self.controller.window.alphaValue == 1
    }
    settle()
    XCTAssertTrue(controller.window.isVisible)
  }

  @MainActor
  private func waitUntil(_ description: String, _ condition: () -> Bool) {
    let deadline = Date().addingTimeInterval(5)
    while !condition() {
      guard Date() < deadline else { return XCTFail("timed out: \(description)") }
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
  }

  func testOnlyWebLinksComeToTheFrontByDefault() {
    func activates(_ value: String, _ choice: Bool? = nil) -> Bool {
      Controller.shouldActivate(
        Action(key: "a", type: .url, value: value, activate: choice),
        scheme: URL(string: value)!.scheme!)
    }
    XCTAssertTrue(activates("https://example.com"))
    XCTAssertFalse(activates("raycast://window"))
    XCTAssertTrue(activates("things:///add", true))
    XCTAssertFalse(activates("https://example.com", false))
  }

  private func key(
    _ characters: String, ignoring: String, code: UInt16, modifiers: NSEvent.ModifierFlags
  ) throws -> NSEvent {
    try XCTUnwrap(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
        context: nil, characters: characters, charactersIgnoringModifiers: ignoring,
        isARepeat: false, keyCode: code))
  }

  func testIsSameApplicationComparesResolvedBundlePaths() {
    let safari = URL(fileURLWithPath: "/Applications/Safari.app")
    XCTAssertTrue(Controller.isSameApplication(safari, "/Applications/Safari.app/"))
    XCTAssertFalse(Controller.isSameApplication(safari, "/Applications/Mail.app"))
    XCTAssertFalse(Controller.isSameApplication(nil, "/Applications/Safari.app"))
  }

  private func settle() {
    let settled = expectation(description: "UI settled")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { settled.fulfill() }
    wait(for: [settled], timeout: 2)
  }
}

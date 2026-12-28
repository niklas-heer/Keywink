import Cocoa
import Defaults
import XCTest

@testable import Keywink

/// Photographs every theme at the root, in a short group, and in a long one. Opt in with
/// `KEYWINK_SNAPSHOT_DIR` (`mise run snapshots`). A process may capture its own windows without
/// the screen-recording permission.
final class ThemeSnapshotTests: XCTestCase {
  @MainActor
  func testPhotographsEveryTheme() throws {
    guard let directory = ProcessInfo.processInfo.environment["KEYWINK_SNAPSHOT_DIR"] else {
      throw XCTSkip("set KEYWINK_SNAPSHOT_DIR to write theme snapshots")
    }
    let output = URL(fileURLWithPath: directory, isDirectory: true)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

    let home = output.appendingPathComponent("config-\(UUID().uuidString)").path
    try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: home) }
    let config = UserConfig(
      defaultDirectoryResolver: { home }, configDirectoryReader: { home },
      configDirectoryWriter: { _ in })
    let long = (0..<14).map { index in
      #"{"key":"\#(index)","type":"command","label":"Window layout \#(index)","value":"echo \#(index)"}"#
    }
    try Data(
      """
      {"actions":[
        {"key":"c","type":"application","value":"/System/Applications/Calendar.app"},
        {"key":"g","type":"url","label":"GitHub","value":"https://github.com"},
        {"key":"s","type":"group","label":"A short group","actions":[
          {"key":"a","type":"command","label":"Only one","value":":"}]},
        {"key":"w","type":"group","label":"A group with a fairly long name","actions":[
          \(long.joined(separator: ","))]}
      ]}
      """.utf8
    ).write(to: config.url)
    config.ensureAndLoad()

    Defaults[.autoOpenCheatsheet] = .always
    Defaults[.showFaviconsInCheatsheet] = false
    defer { Defaults.reset(.theme, .skin, .autoOpenCheatsheet, .showFaviconsInCheatsheet) }
    for theme in [Theme.topEdge] + Theme.originals {
      Defaults[.theme] = theme
      let controller = Controller(
        userState: UserState(userConfig: config), userConfig: config,
        usage: UsageStatistics(defaults: UserDefaults(suiteName: "Snapshots-\(UUID())")!),
        sourceApplication: { ("test.editor", "Editor") }, pressedModifiers: { [] })
      controller.show()
      pause()
      for (step, name) in [("", "root"), ("s", "short"), ("w", "long")] {
        if !step.isEmpty { controller.handleKey(step, withModifiers: []) }
        pause()
        for (window, kind) in [
          (controller.window as NSWindow?, ""), (controller.cheatsheetWindow, "-sheet"),
        ] {
          guard let window, window.isVisible else { continue }
          guard let image = Self.photograph(window) else {
            XCTFail("\(theme) \(name)\(kind) has no size: \(window.frame)")
            continue
          }
          try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: output.appendingPathComponent("theme-\(theme.rawValue)-\(name)\(kind).png"))
        }
        if step == "s" { controller.goBack() }
      }
      controller.hide()
      pause()
    }
  }

  @MainActor
  private func pause() {
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
  }

  /// `CGWindowListCreateImage` is hidden from Swift in favour of ScreenCaptureKit, which would
  /// need a permission even for our own windows.
  private static func photograph(_ window: NSWindow) -> CGImage? {
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage")
    else { return nil }
    let capture = unsafeBitCast(symbol, to: Capture.self)
    let onlyThisWindow: UInt32 = 1 << 3
    let ignoreFraming: UInt32 = 1 << 0
    return capture(.null, onlyThisWindow, UInt32(window.windowNumber), ignoreFraming)?
      .takeRetainedValue()
  }
}

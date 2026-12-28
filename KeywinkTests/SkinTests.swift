import AppKit
import Defaults
import WebKit
import XCTest

@testable import Keywink

final class SkinTests: XCTestCase {
  private var directory: URL!
  private var library: SkinLibrary!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    library = SkinLibrary(userDirectory: directory.appendingPathComponent("Skins"))
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory)
  }

  @discardableResult
  private func write(
    _ name: String, manifest: String = #"{"name":"Test","width":300,"height":200}"#,
    css: String? = "", html: String? = nil, in parent: URL? = nil
  ) throws -> URL {
    let folder = (parent ?? directory).appendingPathComponent("\(name).keywinkskin")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(manifest.utf8).write(to: folder.appendingPathComponent("skin.json"))
    if let css { try Data(css.utf8).write(to: folder.appendingPathComponent("skin.css")) }
    if let html { try Data(html.utf8).write(to: folder.appendingPathComponent("skin.html")) }
    return folder
  }

  // MARK: Format

  func testBuiltInSkinsAreValid() {
    XCTAssertEqual(
      library.skins.map(\.id).sorted(),
      ["Amplitude", "Cable Car", "Keycaps", "Phosphor", "Starter"])
    XCTAssertEqual(library.broken, [])
    XCTAssertTrue(library.skins.allSatisfy(\.isBuiltIn))
  }

  func testExplainsWhatIsWrong() throws {
    func reason(_ folder: URL) -> String? {
      do {
        _ = try Skin(folder: folder)
        return nil
      } catch { return error.localizedDescription }
    }
    XCTAssertEqual(
      reason(try write("a", manifest: #"{"name":"A","width":300}"#)),
      "skin.json cannot be used: \"height\" is missing.")
    XCTAssertEqual(
      reason(
        try write("b", manifest: #"{"name":"B","width":300,"height":200,"position":"middle"}"#)),
      "skin.json cannot be used: \"position\" has an unknown value.")
    XCTAssertEqual(
      reason(try write("c", manifest: "{")),
      "skin.json cannot be used: it is not valid JSON.")
    XCTAssertEqual(
      reason(try write("d", manifest: #"{"name":"D","width":9000,"height":200}"#)),
      "skin.json cannot be used: width and height must be between 50 and 4000.")
    XCTAssertEqual(reason(try write("e", css: nil)), "The skin has no skin.css.")
    XCTAssertEqual(
      reason(try write("f", html: "<p><SCRIPT>alert(1)</SCRIPT>")),
      "skin.html contains <script>. Skins can use HTML, CSS, images, and fonts only.")
    XCTAssertNil(reason(try write("g", html: "<base-ball>fine</base-ball><header></header>")))
  }

  func testPositionsAndShrinksToTheScreen() throws {
    let screen = NSRect(x: 100, y: 50, width: 1000, height: 600)
    func frame(_ position: String, _ width: Int = 300, _ height: Int = 200) throws -> NSRect {
      try Skin(
        folder: write(
          UUID().uuidString,
          manifest:
            #"{"name":"T","width":\#(width),"height":\#(height),"position":"\#(position)"}"#)
      ).layout(in: screen).frame
    }
    XCTAssertEqual(try frame("center"), NSRect(x: 450, y: 250, width: 300, height: 200))
    XCTAssertEqual(try frame("top"), NSRect(x: 450, y: 450, width: 300, height: 200))
    XCTAssertEqual(try frame("bottom-right"), NSRect(x: 800, y: 50, width: 300, height: 200))
    XCTAssertEqual(try frame("left"), NSRect(x: 100, y: 250, width: 300, height: 200))
    XCTAssertEqual(try frame("center", 2000, 600), NSRect(x: 100, y: 200, width: 1000, height: 300))
  }

  func testServesOnlyFilesInsideTheSkin() {
    let folder = URL(fileURLWithPath: "/skins/A.keywinkskin")
    XCTAssertEqual(
      SkinFiles.file(for: "/images/wood.png", in: folder)?.path,
      "/skins/A.keywinkskin/images/wood.png")
    XCTAssertNil(SkinFiles.file(for: "/../B.keywinkskin/skin.css", in: folder))
    XCTAssertNil(SkinFiles.file(for: "/images/../../secret", in: folder))
    XCTAssertNil(SkinFiles.file(for: "/", in: folder))
  }

  // MARK: Creating and installing

  func testCreatesAnEditableCopyUnderAFreeName() throws {
    let first = try library.create(named: "My/Skin")
    XCTAssertEqual(first.id, "My-Skin")
    XCTAssertEqual(first.manifest.name, "My-Skin")
    XCTAssertFalse(first.isBuiltIn)
    XCTAssertEqual(try library.create(named: "My/Skin").id, "My-Skin 2")
    XCTAssertNotNil(library.skin(id: "My-Skin"))
    XCTAssertEqual(
      try library.create(named: "../..").folder.deletingLastPathComponent().path,
      library.userDirectory.path)
  }

  func testInstallsFromAFolderAndAZip() throws {
    let folder = try write("Wood")
    XCTAssertEqual(try library.install(from: folder).id, "Wood")

    let zip = directory.appendingPathComponent("Download.zip")
    let pack = Process()
    pack.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    pack.arguments = ["-c", "-k", "--keepParent", folder.path, zip.path]
    try pack.run()
    pack.waitUntilExit()
    XCTAssertEqual(try library.install(from: zip).id, "Wood 2")

    pack.isRunning ? pack.terminate() : ()
    let flat = Process()
    flat.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    flat.arguments = ["-c", "-k", folder.path, zip.path]
    try flat.run()
    flat.waitUntilExit()
    XCTAssertEqual(try library.install(from: zip).id, "Download")
  }

  func testRefusesSkinsThatLinkToOtherFiles() throws {
    let folder = try write("Sneaky")
    try FileManager.default.createSymbolicLink(
      at: folder.appendingPathComponent("photo.png"),
      withDestinationURL: URL(fileURLWithPath: "/etc/hosts"))
    XCTAssertThrowsError(try library.install(from: folder)) {
      XCTAssertEqual($0 as? SkinError, .containsLink("photo.png"))
    }
    XCTAssertThrowsError(try library.install(from: directory.appendingPathComponent("none"))) {
      XCTAssertEqual($0 as? SkinError, .noSkinFound)
    }
  }

  // MARK: Rendering

  @MainActor private var content: SkinView.Content {
    var content = SkinView.Content()
    content.path = [("o", "Open")]
    content.sequence = ["✦ W", "o"]
    content.lastKey = "o"
    content.app = "Safari"
    content.items = [
      .init(
        key: "t", glyph: "t", type: "application", label: "Terminal <b>", detail: "Application",
        shortcut: "⌃⌥T"),
      .init(key: "g", glyph: "g", type: "group", label: "Go", detail: "Group"),
    ]
    return content
  }

  @MainActor
  private func query(_ view: SkinView, _ script: String) async throws -> String? {
    try await view.webView.callAsyncJavaScript(
      "return String(\(script))", arguments: [:], in: nil, contentWorld: SkinView.world) as? String
  }

  @MainActor
  private func shown(_ folder: URL) async throws -> SkinView {
    let view = try SkinView(skin: try Skin(folder: folder))
    view.frame = NSRect(x: 0, y: 0, width: 300, height: 200)
    let drawn = expectation(description: "drawn")
    view.render(content) { drawn.fulfill() }
    await fulfillment(of: [drawn], timeout: 10)
    return view
  }

  @MainActor
  func testFillsTheDefaultMarkup() async throws {
    let view = try await shown(write("Default"))
    let labels = try await query(
      view, "[...document.querySelectorAll('li [data-kw=label]')].map(e => e.textContent)")
    XCTAssertEqual(labels, "Terminal <b>,Go")
    let root = try await query(
      view,
      "JSON.stringify([document.documentElement.dataset.kwState, "
        + "document.documentElement.dataset.kwDepth, document.querySelector('[data-kw=group]').textContent])"
    )
    XCTAssertEqual(root, #"["open","1","Open"]"#)
  }

  /// The page's own code must not run, while clicks still reach Keywink's engine.
  @MainActor
  func testRunsNoCodeOfTheSkinButHandlesClicks() async throws {
    let view = try await shown(
      write(
        "Clicks",
        html: """
          <img src="missing.png" onerror="document.title='owned'">
          <button id="x" data-kw-key="t" onclick="document.title='owned'">T</button>
          <button id="c" data-kw="close"></button>
          """))
    var messages: [SkinView.Message] = []
    let received = expectation(description: "clicks")
    received.expectedFulfillmentCount = 2
    view.onMessage = {
      messages.append($0)
      received.fulfill()
    }
    _ = try await query(view, "document.querySelector('#x').click()")
    _ = try await query(view, "document.querySelector('#c').click()")
    await fulfillment(of: [received], timeout: 5)
    XCTAssertEqual(messages, [.choose("t"), .close])
    let title = try await query(view, "document.title")
    XCTAssertEqual(title, "")
  }

  @MainActor
  func testLoadsItsOwnFilesButNothingFromTheNetwork() async throws {
    let folder = try write(
      "Files", css: "#a { color: rgb(1, 2, 3) }",
      html: """
        <p id="a">x</p><img id="own" src="dot.png"><img id="web" src="https://example.com/a.png">
        """)
    let dot = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 3, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    try dot.representation(using: .png, properties: [:])!
      .write(to: folder.appendingPathComponent("dot.png"))
    let view = try await shown(folder)
    let color = try await query(view, "getComputedStyle(document.querySelector('#a')).color")
    XCTAssertEqual(color, "rgb(1, 2, 3)")
    let widths = try await query(
      view,
      "[own, web].map(e => document.getElementById(e.id).naturalWidth)"
        .replacingOccurrences(of: "[own, web]", with: "[{id:'own'},{id:'web'}]"))
    XCTAssertEqual(widths, "3,0")
    let blocked = try await query(
      view,
      """
      await new Promise((done) => {
        addEventListener("securitypolicyviolation", (event) => done(event.blockedURI), { once: true });
        document.querySelector("#web").src = "https://example.com/b.png";
        setTimeout(() => done("not blocked"), 3000);
      })
      """)
    XCTAssertEqual(blocked, "https://example.com/b.png")
  }

  /// Draws every built-in skin. With `KEYWINK_SNAPSHOT_DIR` the pictures are kept for review.
  @MainActor
  func testRendersEveryBuiltInSkin() async throws {
    for skin in library.skins {
      let view = try SkinView(skin: skin)
      let size = NSSize(width: skin.manifest.width, height: skin.manifest.height)
      view.frame = NSRect(origin: .zero, size: size)
      let window = NSWindow(
        contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.contentView = view
      let drawn = expectation(description: "drawn")
      view.render(content) { drawn.fulfill() }
      await fulfillment(of: [drawn], timeout: 10)
      let text = try await query(view, "document.body.textContent")
      XCTAssertTrue(text?.contains("Terminal <b>") == true, "\(skin.id) does not show its keys")
      if let output = ProcessInfo.processInfo.environment["KEYWINK_SNAPSHOT_DIR"] {
        try await Task.sleep(for: .seconds(1))
        let image = try await view.webView.takeSnapshot(configuration: nil)
        let png = NSBitmapImageRep(data: try XCTUnwrap(image.tiffRepresentation))?
          .representation(using: .png, properties: [:])
        let folder = URL(fileURLWithPath: output)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try png?.write(to: folder.appendingPathComponent("skin-\(skin.id).png"))
      }
      window.close()
    }
  }

  // MARK: Window

  @MainActor
  func testMissingSkinFallsBackToKeyGuide() {
    Defaults[.skin] = "gone"
    XCTAssertTrue(Theme.classFor(.skin) == TopEdge.Window.self)
    Defaults[.skin] = "Phosphor"
    XCTAssertTrue(Theme.classFor(.skin) == SkinWindow.self)
    Defaults.reset(.skin)
  }
}

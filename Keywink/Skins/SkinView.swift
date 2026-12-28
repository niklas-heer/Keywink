import AppKit
import UniformTypeIdentifiers
import WebKit

/// Shows a skin and fills it with keys. The skin itself runs no scripts and has no network;
/// Keywink's own engine works in a separate script world that the page cannot reach.
@MainActor
final class SkinView: NSView {
  struct Item: Equatable {
    var key: String
    var glyph: String
    var type: String
    var label: String
    var detail: String
    var shortcut: String?
    var icon: String?
  }

  struct Content: Equatable {
    var isReloaded = false
    var path: [(key: String, label: String)] = []
    var sequence: [String] = []
    var lastKey: String?
    var app: String?
    var items: [Item] = []

    static func == (lhs: Content, rhs: Content) -> Bool {
      lhs.isReloaded == rhs.isReloaded && lhs.path.elementsEqual(rhs.path, by: ==)
        && lhs.sequence == rhs.sequence && lhs.lastKey == rhs.lastKey && lhs.app == rhs.app
        && lhs.items == rhs.items
    }

    var javaScriptValue: [String: Any] {
      [
        "state": isReloaded ? "reloaded" : "open",
        "path": path.map { ["key": $0.key, "label": $0.label] },
        "sequence": sequence,
        "lastKey": lastKey ?? NSNull(),
        "app": app ?? "",
        "items": items.map { item in
          [
            "key": item.key, "glyph": item.glyph, "type": item.type, "label": item.label,
            "detail": item.detail, "shortcut": item.shortcut ?? "", "icon": item.icon ?? "",
          ]
        },
      ]
    }
  }

  enum Message: Equatable {
    case choose(String)
    case back
    case close
  }

  static let world = WKContentWorld.world(name: "Keywink")
  static let contentSecurityPolicy =
    "default-src 'none'; img-src \(SkinFiles.scheme): data:; font-src \(SkinFiles.scheme): data:; "
    + "style-src \(SkinFiles.scheme): 'unsafe-inline'; base-uri 'none'; form-action 'none'"

  let webView: WKWebView
  var onMessage: (Message) -> Void = { _ in }
  private let files = SkinFiles()
  private var isReady = false
  private var waiting: [() -> Void] = []
  private var generation = 0

  init(skin: Skin) throws {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.defaultWebpagePreferences.allowsContentJavaScript = false
    configuration.setURLSchemeHandler(files, forURLScheme: SkinFiles.scheme)
    configuration.userContentController.addUserScript(
      WKUserScript(
        source: try Skin.engine()
          + "\nKeywinkSkin.start((message) => webkit.messageHandlers.keywink.postMessage(message));",
        injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: Self.world))
    webView = PassiveWebView(frame: .zero, configuration: configuration)
    super.init(frame: .zero)

    configuration.userContentController.add(
      MessageProxy(target: self), contentWorld: Self.world, name: "keywink")
    webView.navigationDelegate = self
    webView.setValue(false, forKey: "drawsBackground")
    webView.underPageBackgroundColor = .clear
    webView.autoresizingMask = [.width, .height]
    addSubview(webView)
    try load(skin)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func load(_ skin: Skin) throws {
    let page = """
      <!doctype html>
      <meta charset="utf-8">
      <style>
      :root { background: transparent; cursor: default; -webkit-user-select: none; user-select: none }
      </style>
      <link rel="stylesheet" href="skin.css">
      <body>\(try skin.markup())</body>
      """
    isReady = false
    generation += 1
    files.serve(page: page, folder: skin.folder)
    // A fresh host each time, so an edited image never comes from WebKit's memory.
    webView.load(URLRequest(url: URL(string: "\(SkinFiles.scheme)://v\(generation)/")!))
  }

  func setScale(_ scale: Double) {
    if webView.pageZoom != scale { webView.pageZoom = scale }
  }

  /// Draws the content, then reports back so the window can appear with it.
  func render(_ content: Content, then: (() -> Void)? = nil) {
    whenReady { [weak self] in
      self?.call(
        "KeywinkSkin.render(content)", ["content": content.javaScriptValue], then: then)
    }
  }

  func reject() {
    whenReady { [weak self] in self?.call("KeywinkSkin.reject()") }
  }

  func setState(_ state: String, then: (() -> Void)? = nil) {
    whenReady { [weak self] in
      self?.call("KeywinkSkin.setState(state)", ["state": state], then: then)
    }
  }

  private func call(_ script: String, _ arguments: [String: Any] = [:], then: (() -> Void)? = nil) {
    webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: Self.world) { result in
      if case .failure(let error) = result { NSLog("Keywink skin: \(error)") }
      then?()
    }
  }

  private func whenReady(_ work: @escaping () -> Void) {
    if isReady { work() } else { waiting.append(work) }
  }

  fileprivate func receive(_ body: Any) {
    guard let body = body as? [String: Any] else { return }
    if let key = body["choose"] as? String {
      onMessage(.choose(key))
    } else if body["back"] != nil {
      onMessage(.back)
    } else if body["close"] != nil {
      onMessage(.close)
    }
  }
}

extension SkinView: WKNavigationDelegate {
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    isReady = true
    let work = waiting
    waiting = []
    for step in work { step() }
  }

  /// Only the skin's own page may load; links in it lead nowhere.
  func webView(
    _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    let url = navigationAction.request.url
    let isOwnPage =
      url?.scheme == SkinFiles.scheme && url?.host == "v\(generation)" && url?.path == "/"
    decisionHandler(isOwnPage && navigationAction.navigationType == .other ? .allow : .cancel)
  }

  /// The web process can be ended by the system, for example under memory pressure.
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    isReady = false
    generation += 1
    webView.load(URLRequest(url: URL(string: "\(SkinFiles.scheme)://v\(generation)/")!))
  }
}

/// Leaves the keyboard to the window, so keys keep working after a click on the skin.
private final class PassiveWebView: WKWebView {
  override var acceptsFirstResponder: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) { menu.removeAllItems() }
}

/// WebKit keeps message handlers alive, so the view must not be one itself.
private final class MessageProxy: NSObject, WKScriptMessageHandler {
  private weak var target: SkinView?

  init(target: SkinView) { self.target = target }

  func userContentController(
    _ controller: WKUserContentController, didReceive message: WKScriptMessage
  ) {
    target?.receive(message.body)
  }
}

/// Serves the page and the files of one skin folder, and nothing else.
final class SkinFiles: NSObject, WKURLSchemeHandler {
  static let scheme = "keywink-skin"

  private var page = Data()
  private var folder: URL?

  func serve(page: String, folder: URL) {
    self.page = Data(page.utf8)
    self.folder = folder
  }

  /// The file behind a URL path, or nil when the path leaves the skin's folder.
  static func file(for path: String, in folder: URL) -> URL? {
    let parts = path.split(separator: "/")
    guard !parts.isEmpty, !parts.contains(".."), !path.contains("\0") else { return nil }
    return folder.appendingPathComponent(parts.joined(separator: "/"))
  }

  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url, let folder else {
      return task.didFailWithError(URLError(.badURL))
    }
    let data: Data
    let type: String
    if url.path.isEmpty || url.path == "/" {
      data = page
      type = "text/html; charset=utf-8"
    } else if let file = Self.file(for: url.path, in: folder),
      let contents = try? Data(contentsOf: file)
    {
      data = contents
      type =
        UTType(filenameExtension: file.pathExtension)?.preferredMIMEType
        ?? "application/octet-stream"
    } else {
      return task.didFailWithError(URLError(.fileDoesNotExist))
    }
    let response = HTTPURLResponse(
      url: url, statusCode: 200, httpVersion: "HTTP/1.1",
      headerFields: [
        "Content-Type": type, "Content-Length": String(data.count), "Cache-Control": "no-store",
        "Content-Security-Policy": SkinView.contentSecurityPolicy,
        // Fonts are fetched with CORS, and a skin may only load its own.
        "Access-Control-Allow-Origin": "*",
      ])!
    task.didReceive(response)
    task.didReceive(data)
    task.didFinish()
  }

  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

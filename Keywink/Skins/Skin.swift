import AppKit

/// A folder of HTML, CSS, and images that draws Keywink's window. See docs/skins.md.
struct Skin: Identifiable, Equatable {
  static let folderExtension = "keywinkskin"
  static let maximumCloseDuration = 400

  enum Position: String, Decodable, CaseIterable {
    case center, top, bottom, left, right
    case topLeft = "top-left"
    case topRight = "top-right"
    case bottomLeft = "bottom-left"
    case bottomRight = "bottom-right"
  }

  struct Manifest: Decodable, Equatable {
    var name: String
    var author: String?
    var description: String?
    var width: Double
    var height: Double
    var position: Position?
    var closeDuration: Int?
  }

  let folder: URL
  let manifest: Manifest
  let isBuiltIn: Bool

  /// The folder name without its extension. Stored in the settings.
  var id: String { folder.deletingPathExtension().lastPathComponent }
  var closeDuration: TimeInterval {
    TimeInterval(min(max(manifest.closeDuration ?? 0, 0), Self.maximumCloseDuration)) / 1000
  }

  init(folder: URL, isBuiltIn: Bool = false) throws {
    let manifestURL = folder.appendingPathComponent("skin.json")
    guard let data = try? Data(contentsOf: manifestURL) else {
      throw SkinError.missing("skin.json")
    }
    let manifest: Manifest
    do {
      manifest = try JSONDecoder().decode(Manifest.self, from: data)
    } catch {
      throw SkinError.invalidManifest(Self.explain(error))
    }
    guard (50...4000).contains(manifest.width), (50...4000).contains(manifest.height) else {
      throw SkinError.invalidManifest("width and height must be between 50 and 4000")
    }
    guard
      FileManager.default.fileExists(atPath: folder.appendingPathComponent("skin.css").path)
    else { throw SkinError.missing("skin.css") }
    self.folder = folder
    self.manifest = manifest
    self.isBuiltIn = isBuiltIn
    _ = try markup()
  }

  private static func explain(_ error: Error) -> String {
    switch error {
    case DecodingError.keyNotFound(let key, _): return "\"\(key.stringValue)\" is missing"
    case DecodingError.typeMismatch(_, let context), DecodingError.valueNotFound(_, let context):
      return
        "\"\(context.codingPath.map(\.stringValue).joined(separator: "."))\" has the wrong type"
    case DecodingError.dataCorrupted(let context) where !context.codingPath.isEmpty:
      return
        "\"\(context.codingPath.map(\.stringValue).joined(separator: "."))\" has an unknown value"
    default: return "it is not valid JSON"
    }
  }

  /// A picture for the settings, when the skin brings one.
  var preview: NSImage? { NSImage(contentsOf: folder.appendingPathComponent("preview.png")) }

  /// Elements that could run code, load other pages, or reach the network. The content security
  /// policy blocks them as well; refusing them here tells the author why nothing happens.
  private static let forbiddenElements = [
    "script", "link", "meta", "base", "iframe", "object", "embed", "form",
  ]

  /// The skin's own page body, or the default one.
  func markup() throws -> String {
    let own = folder.appendingPathComponent("skin.html")
    guard FileManager.default.fileExists(atPath: own.path) else {
      return try String(contentsOf: Self.resource("default", "html"), encoding: .utf8)
    }
    let html = try String(contentsOf: own, encoding: .utf8)
    let pattern = "<(\(Self.forbiddenElements.joined(separator: "|")))(?![a-z0-9-])"
    if let match = html.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
      throw SkinError.forbiddenElement(html[match].dropFirst().lowercased())
    }
    return html
  }

  static func engine() throws -> String {
    try String(contentsOf: resource("engine", "js"), encoding: .utf8)
  }

  private static func resource(_ name: String, _ type: String) throws -> URL {
    guard let url = Bundle.main.url(forResource: name, withExtension: type) else {
      throw SkinError.missing("\(name).\(type)")
    }
    return url
  }

  /// The window frame on a screen, and how much the skin shrinks to fit.
  func layout(in visibleFrame: NSRect) -> (frame: NSRect, scale: Double) {
    let scale = min(
      1, visibleFrame.width / manifest.width, visibleFrame.height / manifest.height)
    let size = NSSize(
      width: (manifest.width * scale).rounded(), height: (manifest.height * scale).rounded())
    let position = manifest.position ?? .center
    let x: CGFloat
    switch position {
    case .left, .topLeft, .bottomLeft: x = visibleFrame.minX
    case .right, .topRight, .bottomRight: x = visibleFrame.maxX - size.width
    case .center, .top, .bottom: x = visibleFrame.midX - size.width / 2
    }
    let y: CGFloat
    switch position {
    case .top, .topLeft, .topRight: y = visibleFrame.maxY - size.height
    case .bottom, .bottomLeft, .bottomRight: y = visibleFrame.minY
    case .center, .left, .right: y = visibleFrame.midY - size.height / 2
    }
    return (NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size), scale)
  }
}

enum SkinError: LocalizedError, Equatable {
  case missing(String)
  case invalidManifest(String)
  case forbiddenElement(String)
  case containsLink(String)
  case noSkinFound
  case unpackFailed

  var errorDescription: String? {
    switch self {
    case .missing(let file): return "The skin has no \(file)."
    case .invalidManifest(let reason): return "skin.json cannot be used: \(reason)."
    case .forbiddenElement(let name):
      return "skin.html contains <\(name)>. Skins can use HTML, CSS, images, and fonts only."
    case .containsLink(let file):
      return "\(file) links to a file outside the skin, so it was not installed."
    case .noSkinFound: return "There is no Keywink skin in this file or folder."
    case .unpackFailed: return "The ZIP file could not be opened."
    }
  }
}

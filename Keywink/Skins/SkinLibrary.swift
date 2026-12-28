import AppKit
import Combine
import Defaults

/// Finds, creates, and installs skins.
final class SkinLibrary: ObservableObject {
  static let shared = SkinLibrary()
  static let starterID = "Starter"

  struct Broken: Identifiable, Equatable {
    let id: String
    let reason: String
  }

  @Published private(set) var skins: [Skin] = []
  /// Folders that look like skins but cannot be used, with the reason to show their author.
  @Published private(set) var broken: [Broken] = []

  let userDirectory: URL
  private let builtInDirectory: URL?
  private let fileManager = FileManager.default

  init(userDirectory: URL? = nil, builtInDirectory: URL? = nil) {
    self.userDirectory = userDirectory ?? Self.defaultUserDirectory
    self.builtInDirectory =
      builtInDirectory ?? Bundle.main.resourceURL?.appendingPathComponent("skins")
    refresh()
  }

  private static var defaultUserDirectory: URL {
    if let tests = RuntimeEnvironment.testConfigDirectory {
      return URL(fileURLWithPath: tests).appendingPathComponent("Skins", isDirectory: true)
    }
    return fileManagerSupportDirectory.appendingPathComponent("Keywink/Skins", isDirectory: true)
  }

  private static var fileManagerSupportDirectory: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  }

  /// A person's own skin wins over a built-in one with the same folder name.
  func refresh() {
    var found: [String: Skin] = [:]
    var problems: [Broken] = []
    for (directory, isBuiltIn) in [(builtInDirectory, true), (Optional(userDirectory), false)] {
      for folder in Self.skinFolders(in: directory) {
        do {
          let skin = try Skin(folder: folder, isBuiltIn: isBuiltIn)
          found[skin.id] = skin
        } catch {
          problems.append(
            Broken(
              id: folder.deletingPathExtension().lastPathComponent,
              reason: error.localizedDescription))
        }
      }
    }
    skins = found.values.sorted {
      $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending
    }
    broken = problems
  }

  private static func skinFolders(in directory: URL?) -> [URL] {
    guard let directory,
      let contents = try? FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
    else { return [] }
    return contents.filter { $0.pathExtension == Skin.folderExtension }
  }

  func skin(id: String) -> Skin? {
    skins.first { $0.id == id }
  }

  /// Copies the starter skin under a new name for someone to edit.
  func create(named name: String) throws -> Skin {
    guard
      let starter = Self.skinFolders(in: builtInDirectory).first(where: {
        $0.deletingPathExtension().lastPathComponent == Self.starterID
      })
    else { throw SkinError.noSkinFound }
    let destination = try unusedFolder(for: name)
    try fileManager.copyItem(at: starter, to: destination)
    // The picture shows the starter, not what comes next.
    try? fileManager.removeItem(at: destination.appendingPathComponent("preview.png"))

    let manifestURL = destination.appendingPathComponent("skin.json")
    let data = try Data(contentsOf: manifestURL)
    var manifest = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    manifest["name"] = destination.deletingPathExtension().lastPathComponent
    manifest["description"] = nil
    try JSONSerialization.data(
      withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    ).write(to: manifestURL)
    refresh()
    return try Skin(folder: destination)
  }

  /// Installs a skin from a folder or a ZIP file.
  func install(from source: URL) throws -> Skin {
    var isDirectory: ObjCBool = false
    guard fileManager.fileExists(atPath: source.path, isDirectory: &isDirectory) else {
      throw SkinError.noSkinFound
    }
    if isDirectory.boolValue { return try install(folder: source) }

    let temporary = fileManager.temporaryDirectory
      .appendingPathComponent("KeywinkSkin-\(UUID().uuidString)", isDirectory: true)
    defer { try? fileManager.removeItem(at: temporary) }
    try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true)
    let unpack = Process()
    unpack.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
    unpack.arguments = ["-x", "-k", source.path, temporary.path]
    unpack.standardError = FileHandle.nullDevice
    try unpack.run()
    unpack.waitUntilExit()
    guard unpack.terminationStatus == 0 else { throw SkinError.unpackFailed }
    return try install(
      folder: temporary, fallbackName: source.deletingPathExtension().lastPathComponent)
  }

  private func install(folder: URL, fallbackName: String? = nil) throws -> Skin {
    let candidates =
      [folder]
      + ((try? fileManager.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [])
    guard
      let source = candidates.first(where: {
        fileManager.fileExists(atPath: $0.appendingPathComponent("skin.json").path)
      })
    else { throw SkinError.noSkinFound }

    let skin = try Skin(folder: source)
    try rejectLinks(in: source)
    let isWrapper = source == folder && fallbackName != nil
    let name = isWrapper ? (fallbackName ?? skin.id) : skin.id
    let destination = try unusedFolder(for: name)
    try fileManager.copyItem(at: source, to: destination)
    refresh()
    return try Skin(folder: destination)
  }

  /// A downloaded skin must bring its own files, not point at someone's private ones.
  private func rejectLinks(in folder: URL) throws {
    let files = fileManager.enumerator(at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey])
    while let file = files?.nextObject() as? URL {
      if try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
        throw SkinError.containsLink(file.lastPathComponent)
      }
    }
  }

  private func unusedFolder(for name: String) throws -> URL {
    try fileManager.createDirectory(at: userDirectory, withIntermediateDirectories: true)
    let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/:\\"))
      .joined(separator: "-").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    let base = cleaned.isEmpty ? "My Skin" : cleaned
    for number in 1... {
      let candidate = userDirectory.appendingPathComponent(
        (number == 1 ? base : "\(base) \(number)") + "." + Skin.folderExtension, isDirectory: true)
      if !fileManager.fileExists(atPath: candidate.path) { return candidate }
    }
    fatalError("unreachable")
  }
}

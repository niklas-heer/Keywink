import Cocoa
import Combine
import CryptoKit
import Defaults
import TOMLKit

/// On-disk format of the configuration. JSON is the default and what Leader Key uses;
/// TOML is opt-in for people who edit the file by hand and want comments.
enum ConfigFormat: String, CaseIterable, Identifiable {
  case json
  case toml
  case kdl

  var id: Self { self }
  var fileName: String { "config.\(rawValue)" }
  var displayName: String { rawValue.uppercased() }

  init?(fileExtension: String) {
    self.init(rawValue: fileExtension.lowercased())
  }

  /// The first non-JSON file wins when several exist; converting leaves only a backup behind.
  static func detect(in directory: String, fileManager: FileManager = .default) -> ConfigFormat {
    for format in [ConfigFormat.toml, .kdl] {
      let path = (directory as NSString).appendingPathComponent(format.fileName)
      if fileManager.fileExists(atPath: path) { return format }
    }
    return .json
  }
}

let emptyRoot = Group(key: "🚫", label: "Config error", actions: [])

enum ConfigImportError: LocalizedError {
  case sourceMatchesDestination
  case unsupportedFormat(String)
  case notText
  case validationFailed([ValidationError])

  var errorDescription: String? {
    switch self {
    case .sourceMatchesDestination:
      return "Choose a config file other than Keywink's current configuration file."
    case .unsupportedFormat(let ext):
      return "Cannot import '.\(ext)' files. Choose a JSON, TOML, or KDL configuration."
    case .notText:
      return "The selected file is not UTF-8 text."
    case .validationFailed(let errors):
      let details = errors.prefix(3).map(\.message).joined(separator: "\n")
      return "The selected config contains invalid shortcuts.\n\(details)"
    }
  }
}

class UserConfig: ObservableObject {
  @Published var root = emptyRoot {
    didSet {
      if !isLoading && root != emptyRoot && root != oldValue {
        saveConfigAsync()
      }
    }
  }
  @Published var validationErrors: [ValidationError] = []
  // O(1) lookup for row validation; keys are path strings like "1/0/3"
  @Published var validationErrorsByPath: [String: ValidationErrorType] = [:]

  @Published private(set) var format: ConfigFormat = .json
  var fileName: String { format.fileName }
  /// Why the file on disk could not be used after another program changed it. The last working
  /// configuration stays active meanwhile.
  @Published private(set) var fileError: String?
  private var fileWatcher: ConfigFileWatcher?
  private let alertHandler: AlertHandler
  private let fileManager: FileManager
  private let defaultDirectoryResolver: () -> String
  private let configDirectoryReader: () -> String
  private let configDirectoryWriter: (String) -> Void
  private var lastReadChecksum: String?
  private var isLoading = false
  private let configIOQueue = DispatchQueue(label: "ConfigIO", qos: .userInitiated)
  private var saveWorkItem: DispatchWorkItem?
  private var savePending = false
  private var saveGeneration: UInt = 0
  private var ioRevision: UInt = 0

  init(
    alertHandler: AlertHandler = DefaultAlertHandler(),
    fileManager: FileManager = .default,
    defaultDirectoryResolver: @escaping () -> String = UserConfig.defaultDirectory,
    configDirectoryReader: @escaping () -> String = { Defaults[.configDir] },
    configDirectoryWriter: @escaping (String) -> Void = { Defaults[.configDir] = $0 }
  ) {
    self.alertHandler = alertHandler
    self.fileManager = fileManager
    self.defaultDirectoryResolver = defaultDirectoryResolver
    self.configDirectoryReader = configDirectoryReader
    self.configDirectoryWriter = configDirectoryWriter
  }

  // MARK: - Public Interface

  func ensureAndLoad() {
    ensureValidConfigDirectory()
    format = ConfigFormat.detect(in: configDirectoryReader(), fileManager: fileManager)
    ensureConfigFileExists()
    loadConfig(synchronously: true)
  }

  func reloadFromFile() {
    Events.send(.willReload)
    format = ConfigFormat.detect(in: configDirectoryReader(), fileManager: fileManager)
    loadConfig(suppressAlerts: true, sendReloadEvent: true)
  }

  /// Follows changes that other programs make to the configuration file.
  func startWatching() {
    fileWatcher = ConfigFileWatcher(file: url) { [weak self] in self?.reloadIfChangedOnDisk() }
  }

  /// Uses the configuration in a newly chosen directory, or creates it from the current one.
  func directoryDidChange() {
    guard fileManager.fileExists(atPath: configDirectoryReader()) else { return }
    invalidatePendingIO()
    let detected = ConfigFormat.detect(in: configDirectoryReader(), fileManager: fileManager)
    if fileManager.fileExists(
      atPath: (configDirectoryReader() as NSString).appendingPathComponent(detected.fileName))
    {
      format = detected
      reloadIfChangedOnDisk()
    } else if root != emptyRoot {
      lastReadChecksum = nil
      saveConfig()
    }
    if fileWatcher != nil { startWatching() }
  }

  /// Loads the file quietly when its content differs from what Keywink last read or wrote. A
  /// file that does not parse, for example halfway through an edit, changes nothing.
  func reloadIfChangedOnDisk() {
    // An edit in Settings is about to be saved; saving detects the conflict and asks.
    guard !savePending else { return }
    let detected = ConfigFormat.detect(in: configDirectoryReader(), fileManager: fileManager)
    let detectedPath = (configDirectoryReader() as NSString).appendingPathComponent(
      detected.fileName)
    guard let text = try? String(contentsOfFile: detectedPath, encoding: .utf8) else { return }
    let checksum = calculateChecksum(text)
    guard checksum != lastReadChecksum || detected != format else {
      fileError = nil
      return
    }
    do {
      let loaded = try Self.decode(text, as: detected)
      invalidatePendingIO()
      isLoading = true
      format = detected
      root = loaded
      isLoading = false
      lastReadChecksum = checksum
      setValidationErrors(ConfigValidator.validate(group: loaded))
      fileError = nil
    } catch {
      fileError = Self.describe(error)
    }
  }

  /// A short, readable reason. Decoding errors otherwise print their whole internal structure.
  static func describe(_ error: Error) -> String {
    guard let decodingError = error as? DecodingError else { return error.localizedDescription }
    let context: DecodingError.Context
    switch decodingError {
    case .dataCorrupted(let c), .keyNotFound(_, let c), .typeMismatch(_, let c),
      .valueNotFound(_, let c):
      context = c
    @unknown default: return error.localizedDescription
    }
    let underlying = (context.underlyingError as NSError?)?.userInfo["NSDebugDescription"]
    return underlying as? String ?? context.debugDescription
  }

  /// Rewrites the configuration in `newFormat`, keeps the previous file as a backup, and
  /// returns the backup location. Does nothing when the format is already in use.
  @discardableResult
  func convert(to newFormat: ConfigFormat) throws -> URL? {
    guard newFormat != format else { return nil }
    let encoded = try Self.encode(root, as: newFormat)
    let directory = URL(fileURLWithPath: configDirectoryReader(), isDirectory: true)
    let oldURL = url
    let newURL = directory.appendingPathComponent(newFormat.fileName)

    invalidatePendingIO()
    var backupURL: URL?
    try configIOQueue.sync {
      if fileManager.fileExists(atPath: oldURL.path) {
        let candidate = directory.appendingPathComponent(
          "\(oldURL.lastPathComponent).backup-\(UUID().uuidString)")
        try fileManager.moveItem(at: oldURL, to: candidate)
        backupURL = candidate
      }
      try encoded.write(to: newURL, options: .atomic)
    }

    format = newFormat
    lastReadChecksum = calculateChecksum(encoded)
    return backupURL
  }

  /// Adds the items of another configuration to the current one and returns how many keys were
  /// already taken. Groups with the same key are combined; existing actions always win.
  @discardableResult
  func mergeConfig(from sourceURL: URL) throws -> Int {
    let imported = try readImport(from: sourceURL.standardizedFileURL).root
    let (merged, skipped) = root.merging(imported)
    root = merged
    return skipped
  }

  private func readImport(from sourceURL: URL) throws -> (
    root: Group, data: Data, format: ConfigFormat
  ) {
    guard let sourceFormat = ConfigFormat(fileExtension: sourceURL.pathExtension) else {
      throw ConfigImportError.unsupportedFormat(sourceURL.pathExtension)
    }
    let data = try Data(contentsOf: sourceURL)
    guard let text = String(data: data, encoding: .utf8) else {
      throw ConfigImportError.notText
    }
    let importedRoot = try Self.decode(text, as: sourceFormat)
    let errors = ConfigValidator.validate(group: importedRoot)
    guard errors.isEmpty else {
      throw ConfigImportError.validationFailed(errors)
    }
    return (importedRoot, data, sourceFormat)
  }

  @discardableResult
  func importConfig(from sourceURL: URL) throws -> URL? {
    let sourceURL = sourceURL.standardizedFileURL.resolvingSymlinksInPath()
    let destinationURL = url.standardizedFileURL.resolvingSymlinksInPath()

    guard try !referencesSameFile(sourceURL, destinationURL) else {
      throw ConfigImportError.sourceMatchesDestination
    }

    let (importedRoot, sourceData, sourceFormat) = try readImport(from: sourceURL)
    // Same format: keep the file byte for byte. Otherwise re-encode for the current format.
    let data = sourceFormat == format ? sourceData : try Self.encode(importedRoot, as: format)

    invalidatePendingIO()
    Events.send(.willReload)
    isLoading = true
    defer {
      isLoading = false
      Events.send(.didReload)
    }

    var backupURL: URL?
    try configIOQueue.sync {
      let destinationDirectory = destinationURL.deletingLastPathComponent()
      try fileManager.createDirectory(
        at: destinationDirectory, withIntermediateDirectories: true)

      if fileManager.fileExists(atPath: destinationURL.path) {
        let candidate = destinationDirectory.appendingPathComponent(
          "\(destinationURL.lastPathComponent).backup-\(UUID().uuidString)")
        try fileManager.copyItem(at: destinationURL, to: candidate)
        backupURL = candidate
      }

      try data.write(to: destinationURL, options: .atomic)
    }

    root = importedRoot
    lastReadChecksum = calculateChecksum(data)
    setValidationErrors([])

    return backupURL
  }

  func saveConfig() {
    // Check for file conflicts before saving
    if exists {
      let currentChecksum = getCurrentFileChecksum()
      if currentChecksum != lastReadChecksum {
        let result = alertHandler.showAlert(
          style: .warning,
          message: "Configuration file changed on disk",
          informativeText:
            "The configuration file has been modified outside of the app. Choose 'Read from File' to load the external changes, or 'Overwrite' to save your current changes.",
          buttons: ["Overwrite", "Cancel", "Read from File"]
        )

        switch result {
        case .alertThirdButtonReturn:  // Read from File (rightmost, default)
          reloadFromFile()
          return
        case .alertFirstButtonReturn:  // Overwrite
          break  // Continue with save
        default:  // Cancel
          return
        }
      }
    }

    setValidationErrors(ConfigValidator.validate(group: root))

    do {
      let jsonData = try Self.encode(root, as: format)

      try writeFile(data: jsonData)

      // Update checksum after successful write using data directly
      lastReadChecksum = calculateChecksum(jsonData)
    } catch {
      handleError(error, critical: true)
    }
  }

  private func saveConfigAsync() {
    // Cancel any pending save
    saveWorkItem?.cancel()

    // Create a new debounced save work item
    let currentRoot = root
    let currentFormat = format
    let revision = ioRevision
    savePending = true
    saveGeneration &+= 1
    let generation = saveGeneration
    let workItem = DispatchWorkItem { [weak self] in
      guard let self = self else { return }

      do {
        let jsonData = try Self.encode(currentRoot, as: currentFormat)

        // Check conflicts on background queue first, then switch to main for UI
        // A file that never loaded counts as changed too, so a typo in a hand-edited file
        // cannot be overwritten silently.
        if self.exists {
          let currentChecksum = self.getCurrentFileChecksum()
          if currentChecksum != self.lastReadChecksum {
            DispatchQueue.main.async {
              guard self.ioRevision == revision else { return }
              self.finishSave(generation)
              let result = self.alertHandler.showAlert(
                style: .warning,
                message: "Configuration file changed on disk",
                informativeText:
                  "The configuration file has been modified outside of the app. Choose 'Read from File' to load the external changes, or 'Overwrite' to save your current changes.",
                buttons: ["Overwrite", "Cancel", "Read from File"]
              )

              switch result {
              case .alertThirdButtonReturn:  // Read from File
                self.reloadFromFile()
                return
              case .alertFirstButtonReturn:  // Overwrite
                break  // Continue with save
              default:  // Cancel
                return
              }

              // Continue with save after conflict resolution
              self.performSaveWithData(
                jsonData, currentRoot: currentRoot, revision: revision, generation: generation)
            }
            return
          }
        }

        DispatchQueue.main.async {
          guard self.ioRevision == revision else { return }
          self.performSaveWithData(
            jsonData, currentRoot: currentRoot, revision: revision, generation: generation)
        }
      } catch {
        DispatchQueue.main.async {
          guard self.ioRevision == revision else { return }
          self.finishSave(generation)
          self.handleError(error, critical: true)
        }
      }
    }

    saveWorkItem = workItem

    // Execute with 300ms debounce
    configIOQueue.asyncAfter(deadline: .now() + .milliseconds(300), execute: workItem)
  }

  /// Marks a save as done unless a newer edit is already waiting.
  private func finishSave(_ generation: UInt) {
    if generation == saveGeneration { savePending = false }
  }

  private func performSaveWithData(
    _ jsonData: Data, currentRoot: Group, revision: UInt, generation: UInt
  ) {
    guard ioRevision == revision else { return }

    // Validation on main queue
    let validationErrors = ConfigValidator.validate(group: currentRoot)
    setValidationErrors(validationErrors)

    // Back to background for file write
    configIOQueue.async { [weak self] in
      guard let self = self else { return }

      do {
        try self.writeFile(data: jsonData)

        DispatchQueue.main.async {
          guard self.ioRevision == revision else { return }
          // Update checksum on main queue using data directly
          self.lastReadChecksum = self.calculateChecksum(jsonData)
          self.fileError = nil
          self.finishSave(generation)
        }
      } catch {
        DispatchQueue.main.async {
          guard self.ioRevision == revision else { return }
          self.finishSave(generation)
          self.handleError(error, critical: true)
        }
      }
    }
  }

  // MARK: - Directory Management

  static func defaultDirectory() -> String {
    if let testConfigDirectory = RuntimeEnvironment.testConfigDirectory {
      do {
        try FileManager.default.createDirectory(
          atPath: testConfigDirectory, withIntermediateDirectories: true)
      } catch {
        fatalError("Failed to create test config directory: \(error)")
      }
      return testConfigDirectory
    }

    let appSupportDir = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let path = (appSupportDir.path as NSString).appendingPathComponent(
      "Keywink")
    do {
      try FileManager.default.createDirectory(
        atPath: path, withIntermediateDirectories: true)
    } catch {
      fatalError("Failed to create config directory")
    }
    return path
  }

  private func ensureValidConfigDirectory() {
    let dir = configDirectoryReader()
    let defaultDir = defaultDirectoryResolver()

    if !fileManager.fileExists(atPath: dir) {
      alertHandler.showAlert(
        style: .warning,
        message:
          "Config directory does not exist: \(dir)\nResetting to default location."
      )
      configDirectoryWriter(defaultDir)
    }
  }

  // MARK: - File Operations

  var path: String {
    (configDirectoryReader() as NSString).appendingPathComponent(fileName)
  }

  var url: URL {
    URL(fileURLWithPath: path)
  }

  var exists: Bool {
    fileManager.fileExists(atPath: path)
  }

  private func ensureConfigFileExists() {
    guard !exists else { return }

    do {
      try bootstrapConfig()
    } catch {
      handleError(error, critical: true)
    }
  }

  private func bootstrapConfig() throws {
    guard let data = defaultConfig.data(using: .utf8) else {
      throw NSError(
        domain: "UserConfig",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Failed to encode default config"]
      )
    }
    try writeFile(data: data)
  }

  private func writeFile(data: Data) throws {
    try data.write(to: url, options: .atomic)
  }

  private func referencesSameFile(_ firstURL: URL, _ secondURL: URL) throws -> Bool {
    if firstURL == secondURL {
      return true
    }

    guard fileManager.fileExists(atPath: secondURL.path) else {
      return false
    }

    let firstAttributes = try fileManager.attributesOfItem(atPath: firstURL.path)
    let secondAttributes = try fileManager.attributesOfItem(atPath: secondURL.path)
    return firstAttributes[.systemNumber] as? NSNumber
      == secondAttributes[.systemNumber] as? NSNumber
      && firstAttributes[.systemFileNumber] as? NSNumber
        == secondAttributes[.systemFileNumber] as? NSNumber
  }

  private func readFile() throws -> String {
    try String(contentsOfFile: path, encoding: .utf8)
  }

  // MARK: - Encoding

  static func encode(_ root: Group, as format: ConfigFormat) throws -> Data {
    switch format {
    case .json:
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
      return try encoder.encode(root)
    case .toml:
      let table: TOMLTable = try TOMLEncoder().encode(root)
      return Data(table.convert(to: .toml).utf8)
    case .kdl:
      return Data(KDLConfig.encode(root).utf8)
    }
  }

  static func decode(_ text: String, as format: ConfigFormat) throws -> Group {
    switch format {
    case .json:
      guard let data = text.data(using: .utf8) else {
        throw NSError(
          domain: "UserConfig", code: 1,
          userInfo: [NSLocalizedDescriptionKey: "Failed to encode config file as UTF-8"])
      }
      return try JSONDecoder().decode(Group.self, from: data)
    case .toml:
      return try TOMLDecoder().decode(Group.self, from: text)
    case .kdl:
      return try KDLConfig.decode(text)
    }
  }

  private func calculateChecksum(_ content: String) -> String {
    let data = Data(content.utf8)
    return calculateChecksum(data)
  }

  private func calculateChecksum(_ data: Data) -> String {
    let digest = SHA256.hash(data: data)
    return digest.compactMap { String(format: "%02x", $0) }.joined()
  }

  private func getCurrentFileChecksum() -> String? {
    guard exists else { return nil }
    do {
      let content = try readFile()
      return calculateChecksum(content)
    } catch {
      return nil
    }
  }

  // Background queue version
  private func getCurrentFileChecksumAsync(completion: @escaping (String?) -> Void) {
    configIOQueue.async { [weak self] in
      guard let self = self else {
        DispatchQueue.main.async { completion(nil) }
        return
      }

      let checksum = self.getCurrentFileChecksum()
      DispatchQueue.main.async { completion(checksum) }
    }
  }

  // MARK: - Config Loading

  /// Loads the configuration file. The launch path loads synchronously so the global
  /// shortcut can never open an empty root group while the first read is still pending;
  /// reloads stay asynchronous.
  private func loadConfig(
    suppressAlerts: Bool = false, sendReloadEvent: Bool = false, synchronously: Bool = false
  ) {
    invalidatePendingIO()
    let revision = ioRevision
    isLoading = true

    guard exists else {
      root = emptyRoot
      validationErrors = []
      isLoading = false
      if sendReloadEvent {
        Events.send(.didReload)
      }
      return
    }

    let finish: (Result<LoadedConfig, Error>) -> Void = { [weak self] outcome in
      guard let self = self, self.ioRevision == revision else { return }
      switch outcome {
      case .success(let loaded):
        self.root = loaded.root
        self.lastReadChecksum = loaded.checksum
        self.setValidationErrors(loaded.validationErrors)
        self.fileError = nil
      case .failure(let error):
        self.fileError = Self.describe(error)
        self.handleError(error, critical: false)
      }
      self.isLoading = false
      if sendReloadEvent {
        Events.send(.didReload)
      }
    }

    if synchronously {
      let outcome = configIOQueue.sync { Result { try readAndDecodeConfig() } }
      finish(outcome)
      return
    }

    configIOQueue.async { [weak self] in
      guard let self = self else { return }
      let outcome = Result { try self.readAndDecodeConfig() }
      DispatchQueue.main.async { finish(outcome) }
    }
  }

  private struct LoadedConfig {
    let root: Group
    let checksum: String
    let validationErrors: [ValidationError]
  }

  /// Reads and validates the configuration file. Call on `configIOQueue`.
  private func readAndDecodeConfig() throws -> LoadedConfig {
    let configString = try readFile()
    let root = try Self.decode(configString, as: format)
    return LoadedConfig(
      root: root,
      checksum: calculateChecksum(configString),
      validationErrors: ConfigValidator.validate(group: root))
  }

  private func invalidatePendingIO() {
    ioRevision &+= 1
    saveWorkItem?.cancel()
    saveWorkItem = nil
    savePending = false
  }

  // MARK: - Validation

  func validateWithoutAlerts() {
    setValidationErrors(ConfigValidator.validate(group: root))
  }

  func finishEditingKey() {
    validateWithoutAlerts()
    // Config saves automatically via didSet on root
  }

  // MARK: - Error Handling

  private func handleError(_ error: Error, critical: Bool) {
    alertHandler.showAlert(
      style: critical ? .critical : .warning, message: "\(error)")
    if critical {
      root = emptyRoot
      validationErrors = []
    }
  }
}

// MARK: - Validation helpers
extension UserConfig {
  private func pathKey(_ path: [Int]) -> String { path.map(String.init).joined(separator: "/") }

  func setValidationErrors(_ errors: [ValidationError]) {
    validationErrors = errors
    var map: [String: ValidationErrorType] = [:]
    for e in errors {
      map[pathKey(e.path)] = e.type
    }
    validationErrorsByPath = map
  }

  func validationError(at path: [Int]) -> ValidationErrorType? {
    validationErrorsByPath[pathKey(path)]
  }
}

let defaultConfig = """
  {
      "type": "group",
      "actions": [
          { "key": "t", "type": "application", "value": "/System/Applications/Utilities/Terminal.app" },
          {
              "key": "o",
              "type": "group",
              "actions": [
                  { "key": "s", "type": "application", "value": "/Applications/Safari.app" },
                  { "key": "e", "type": "application", "value": "/Applications/Mail.app" },
                  { "key": "i", "type": "application", "value": "/System/Applications/Music.app" },
                  { "key": "m", "type": "application", "value": "/Applications/Messages.app" }
              ]
          },
          {
              "key": "r",
              "type": "group",
              "actions": [
                  { "key": "e", "type": "url", "value": "raycast://extensions/raycast/emoji-symbols/search-emoji-symbols" },
                  { "key": "p", "type": "url", "value": "raycast://confetti" },
                  { "key": "c", "type": "url", "value": "raycast://extensions/raycast/system/open-camera" }
              ]
          }
      ]
  }
  """

enum Type: String, Codable, CaseIterable {
  case group
  case application
  case url
  case command
  case folder
  /// Types the value into the frontmost app. Needs Accessibility permission.
  case text
  /// Presses a key combination such as "cmd+shift+4" in the frontmost app.
  case shortcut
}

extension Type {
  /// Actions that send keyboard input to the frontmost application.
  var sendsKeyboardInput: Bool { self == .text || self == .shortcut }
}

protocol Item {
  var key: String? { get }
  var type: Type { get }
  var label: String? { get }
  var displayName: String { get }
  var iconPath: String? { get set }
  var globalShortcut: String? { get set }
}

struct Action: Item, Codable, Equatable {
  // UI-only stable identity. Not persisted to JSON.
  var uiid: UUID = UUID()

  var key: String?
  var type: Type
  var label: String?
  var value: String
  var iconPath: String?
  /// Whether opening the target brings its app to the front. `nil` keeps the default: web
  /// links and applications come forward, other URL schemes stay in the background.
  var activate: Bool?
  /// Global shortcut such as "hyper+t" that runs this action without opening the guide.
  var globalShortcut: String?

  var displayName: String {
    guard let labelValue = label else { return bestGuessDisplayName }
    guard !labelValue.isEmpty else { return bestGuessDisplayName }
    return labelValue
  }

  var bestGuessDisplayName: String {
    switch type {
    case .application:
      return (value as NSString).lastPathComponent.replacingOccurrences(
        of: ".app", with: "")
    case .command:
      return value.components(separatedBy: " ").first ?? value
    case .folder:
      return (value as NSString).lastPathComponent
    case .url:
      return "URL"
    case .text:
      let firstLine = value.split(whereSeparator: \.isNewline).first.map(String.init) ?? value
      return firstLine.count > 24 ? String(firstLine.prefix(24)) + "…" : firstLine
    case .shortcut:
      return value
    default:
      return value
    }
  }
  /// Compares what is saved. The identity used by the editor differs after every load.
  static func == (lhs: Action, rhs: Action) -> Bool {
    lhs.key == rhs.key && lhs.type == rhs.type && lhs.label == rhs.label && lhs.value == rhs.value
      && lhs.iconPath == rhs.iconPath && lhs.activate == rhs.activate
      && lhs.globalShortcut == rhs.globalShortcut
  }

  private enum CodingKeys: String, CodingKey {
    case key, type, label, value, iconPath, activate, globalShortcut
  }

  init(
    uiid: UUID = UUID(), key: String?, type: Type, label: String? = nil, value: String,
    iconPath: String? = nil, activate: Bool? = nil, globalShortcut: String? = nil
  ) {
    self.uiid = uiid
    self.key = key
    self.type = type
    self.label = label
    self.value = value
    self.iconPath = iconPath
    self.activate = activate
    self.globalShortcut = globalShortcut
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.uiid = UUID()
    self.key = try c.decodeIfPresent(String.self, forKey: .key)
    self.type = try c.decode(Type.self, forKey: .type)
    self.label = try c.decodeIfPresent(String.self, forKey: .label)
    self.value = try c.decode(String.self, forKey: .value)
    self.iconPath = try c.decodeIfPresent(String.self, forKey: .iconPath)
    self.activate = try c.decodeIfPresent(Bool.self, forKey: .activate)
    self.globalShortcut = try c.decodeIfPresent(String.self, forKey: .globalShortcut)
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    // Always encode key in textual form for JSON
    if let keyValue = key {
      let textualKey = KeyMaps.text(for: keyValue) ?? keyValue
      try c.encode(textualKey, forKey: .key)
    }
    try c.encode(type, forKey: .type)
    try c.encode(value, forKey: .value)
    if let l = label, !l.isEmpty { try c.encode(l, forKey: .label) }
    try c.encodeIfPresent(iconPath, forKey: .iconPath)
    try c.encodeIfPresent(activate, forKey: .activate)
    try c.encodeIfPresent(globalShortcut, forKey: .globalShortcut)
  }
}

struct Group: Item, Codable, Equatable {
  // UI-only stable identity. Not persisted to JSON.
  var uiid: UUID = UUID()

  var key: String?
  var type: Type = .group
  var label: String?
  var iconPath: String?
  /// Global shortcut such as "hyper+o" that opens this group directly, at any depth.
  var globalShortcut: String?
  /// Bundle identifier of the app this group belongs to. "Open the current app's group"
  /// jumps here while that app is in front.
  var app: String?
  var actions: [ActionOrGroup]

  var displayName: String {
    guard let labelValue = label else { return "Group" }
    if labelValue.isEmpty { return "Group" }
    return labelValue
  }

  static func == (lhs: Group, rhs: Group) -> Bool {
    return lhs.key == rhs.key && lhs.type == rhs.type && lhs.label == rhs.label
      && lhs.iconPath == rhs.iconPath && lhs.globalShortcut == rhs.globalShortcut
      && lhs.app == rhs.app && lhs.actions == rhs.actions
  }
  private enum CodingKeys: String, CodingKey {
    case key, type, label, iconPath, globalShortcut, app, actions
  }

  init(
    uiid: UUID = UUID(), key: String?, type: Type = .group, label: String? = nil,
    iconPath: String? = nil, globalShortcut: String? = nil, app: String? = nil,
    actions: [ActionOrGroup]
  ) {
    self.uiid = uiid
    self.key = key
    self.type = type
    self.label = label
    self.iconPath = iconPath
    self.globalShortcut = globalShortcut
    self.app = app
    self.actions = actions
  }

  init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.uiid = UUID()
    self.key = try c.decodeIfPresent(String.self, forKey: .key)
    self.type = .group
    self.label = try c.decodeIfPresent(String.self, forKey: .label)
    self.iconPath = try c.decodeIfPresent(String.self, forKey: .iconPath)
    self.globalShortcut = try c.decodeIfPresent(String.self, forKey: .globalShortcut)
    self.app = try c.decodeIfPresent(String.self, forKey: .app)
    self.actions = try c.decode([ActionOrGroup].self, forKey: .actions)
  }

  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    // Always encode key in textual form for JSON
    if let keyValue = key {
      let textualKey = KeyMaps.text(for: keyValue) ?? keyValue
      try c.encode(textualKey, forKey: .key)
    }
    try c.encode(Type.group, forKey: .type)
    try c.encode(actions, forKey: .actions)
    if let l = label, !l.isEmpty { try c.encode(l, forKey: .label) }
    try c.encodeIfPresent(iconPath, forKey: .iconPath)
    try c.encodeIfPresent(globalShortcut, forKey: .globalShortcut)
    try c.encodeIfPresent(app, forKey: .app)
  }
}

extension Group {
  /// Combines two groups. Items whose key is free are appended, groups that share a key are
  /// combined recursively, and everything else that collides is counted as skipped.
  func merging(_ other: Group) -> (group: Group, skipped: Int) {
    func normalized(_ item: ActionOrGroup) -> String? {
      guard let key = item.item.key, !key.isEmpty else { return nil }
      return KeyMaps.glyph(for: key) ?? key
    }

    var result = self
    var skipped = 0
    for item in other.actions {
      guard let key = normalized(item),
        let index = result.actions.firstIndex(where: { normalized($0) == key })
      else {
        result.actions.append(item)
        continue
      }
      switch (result.actions[index], item) {
      case (.group(let mine), .group(let theirs)):
        let merged = mine.merging(theirs)
        result.actions[index] = .group(merged.group)
        skipped += merged.skipped
      case (let mine, let theirs) where mine == theirs:
        break
      default:
        skipped += 1
      }
    }
    return (result, skipped)
  }

  /// Index path of the first group that belongs to the app with this bundle identifier.
  func path(forApp bundleIdentifier: String) -> [Int]? {
    for (index, item) in actions.enumerated() {
      guard case .group(let group) = item else { continue }
      if group.app?.caseInsensitiveCompare(bundleIdentifier) == .orderedSame { return [index] }
      if let nested = group.path(forApp: bundleIdentifier) { return [index] + nested }
    }
    return nil
  }
}

enum ActionOrGroup: Codable, Equatable {
  case action(Action)
  case group(Group)

  var item: Item {
    switch self {
    case .group(let group): return group
    case .action(let action): return action
    }
  }

  private enum CodingKeys: String, CodingKey { case type }

  var uiid: UUID {
    switch self {
    case .action(let a): return a.uiid
    case .group(let g): return g.uiid
    }
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    switch try container.decode(Type.self, forKey: .type) {
    case .group: self = .group(try Group(from: decoder))
    default: self = .action(try Action(from: decoder))
    }
  }

  func encode(to encoder: Encoder) throws {
    switch self {
    case .action(let action): try action.encode(to: encoder)
    case .group(let group): try group.encode(to: encoder)
    }
  }
}

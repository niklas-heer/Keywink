import AppKit
import Combine
import Defaults

/// The transparent window a skin draws in.
final class SkinWindow: MainWindow {
  override var hasCheatsheet: Bool { false }

  private(set) var skinView: SkinView?
  private var skin: Skin?
  private var selectedScreen: NSScreen?
  private var observations: Set<AnyCancellable> = []
  private var watcher: ConfigFileWatcher?
  private var drawn: SkinView.Content?
  private var presentation: UInt = 0
  private var dismissing = false
  private var reveal: DispatchWorkItem?

  /// Longest wait for a skin's first frame. The keyboard works from the start either way.
  private static let revealTimeout = 0.25

  required init(controller: Controller) {
    super.init(controller: controller, contentRect: .zero)
    // Skins draw their own shadows; the system's would outline every transparent pixel.
    hasShadow = false
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

    if let skin = SkinLibrary.shared.skin(id: Defaults[.skin]) {
      self.skin = skin
      do {
        let view = try SkinView(skin: skin)
        view.onMessage = { [weak controller] message in
          switch message {
          case .choose(let key): controller?.handleKey(key)
          case .back: controller?.goBack()
          case .close: controller?.hide()
          }
        }
        skinView = view
        contentView = view
        setContentSize(NSSize(width: skin.manifest.width, height: skin.manifest.height))
      } catch {
        NSLog("Keywink could not load the skin \(skin.id): \(error)")
      }
      watcher = ConfigFileWatcher(file: skin.folder.appendingPathComponent("skin.css")) {
        [weak self] in self?.reload()
      }
    }

    Publishers.Merge3(
      controller.userState.objectWillChange, controller.userConfig.objectWillChange,
      Defaults.publisher(keys: .rankByFrequency, .groupShortcuts, options: []).map { _ in }
    )
    .receive(on: RunLoop.main)
    .sink { [weak self] in
      guard let self, self.isVisible, !self.dismissing else { return }
      self.draw()
      if self.reveal != nil { self.scheduleReveal() }
    }
    .store(in: &observations)
    NotificationCenter.default.publisher(
      for: NSApplication.didChangeScreenParametersNotification
    )
    .receive(on: RunLoop.main)
    .sink { [weak self] _ in
      guard let self, self.isVisible, !self.dismissing else { return }
      self.selectedScreen = NSScreen.main
      self.position()
    }
    .store(in: &observations)

    // Draw once ahead of time, so the first appearance is as quick as the later ones.
    draw()
  }

  /// Picks up edits while someone works on their skin. A half-saved file keeps the old look.
  private func reload() {
    SkinLibrary.shared.refresh()
    guard let id = skin?.id, let updated = SkinLibrary.shared.skin(id: id) else { return }
    skin = updated
    do {
      try skinView?.load(updated)
    } catch {
      NSLog("Keywink could not reload the skin \(id): \(error)")
      return
    }
    position()
    draw(force: true)
  }

  private func draw(force: Bool = false, then: (() -> Void)? = nil) {
    let content = SkinContent.make(
      state: controller.userState, config: controller.userConfig, usage: controller.usage)
    guard force || content != drawn else {
      then?()
      return
    }
    drawn = content
    skinView?.render(content, then: then)
  }

  private func position() {
    guard let skin, let screen = selectedScreen ?? NSScreen.main else { return }
    let layout = skin.layout(in: screen.visibleFrame)
    skinView?.setScale(layout.scale)
    setFrame(layout.frame, display: true)
  }

  override func show(on screen: NSScreen, after: (() -> Void)? = nil) {
    selectedScreen = screen
    if isVisible && !dismissing {
      position()
      draw()
      after?()
      return
    }
    presentation &+= 1
    let current = presentation
    dismissing = false
    position()
    alphaValue = 0
    makeKeyAndOrderFront(nil)

    let delay = controller.userState.isShowingRefreshState ? 0 : Defaults[.guideDelayMS]
    if delay > 0 {
      draw(force: true)
      scheduleReveal()
    } else {
      let appear = { [weak self] in
        guard let self, self.presentation == current, !self.dismissing else { return }
        self.appear()
      }
      draw(force: true, then: appear)
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.revealTimeout, execute: appear)
    }
    after?()
  }

  private func scheduleReveal() {
    reveal?.cancel()
    ignoresMouseEvents = true
    let item = DispatchWorkItem { [weak self] in
      guard let self, self.isVisible, !self.dismissing else { return }
      // Draw again so that the skin's entrance plays now.
      self.draw(force: true) { [weak self] in self?.appear() }
    }
    reveal = item
    DispatchQueue.main.asyncAfter(
      deadline: .now() + .milliseconds(Defaults[.guideDelayMS]), execute: item)
  }

  private func appear() {
    reveal?.cancel()
    reveal = nil
    ignoresMouseEvents = false
    alphaValue = 1
  }

  override func hide(after: (() -> Void)? = nil) {
    guard isVisible, !dismissing else {
      after?()
      return
    }
    let wait = reveal == nil && alphaValue > 0 ? skin?.closeDuration ?? 0 : 0
    reveal?.cancel()
    reveal = nil
    presentation &+= 1
    let current = presentation
    dismissing = true
    skinView?.setState("closing")
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
      guard let self else { return }
      if self.presentation == current { self.finishHiding() }
      after?()
    }
  }

  override func hideImmediately(after: (() -> Void)? = nil) {
    presentation &+= 1
    finishHiding()
    after?()
  }

  private func finishHiding() {
    reveal?.cancel()
    reveal = nil
    orderOut(nil)
    dismissing = false
    // Leaving the open state makes the entrance play again next time.
    skinView?.setState("closed")
  }

  override func notFound() {
    if reveal != nil { appear() }
    skinView?.reject()
  }
}

/// Turns the current group into what a skin shows.
@MainActor
enum SkinContent {
  static func make(
    state: UserState, config: UserConfig, usage: UsageStatistics
  ) -> SkinView.Content {
    let configured = TopEdge.reachable(state.currentGroup?.actions ?? config.root.actions)
    let items =
      Defaults[.rankByFrequency]
      ? usage.ranked(configured, parentPath: state.keyPath, appID: state.sourceAppID)
      : configured
    var content = SkinView.Content()
    content.isReloaded = state.isShowingRefreshState
    content.path = state.navigationPath.map { ($0.key ?? "", $0.displayName) }
    content.sequence = TopEdge.sequence(for: state.keyPath)
    content.lastKey = state.display.map { KeyMaps.glyph(for: $0) ?? $0 }
    content.app = state.sourceAppID.flatMap(appName)
    content.items = items.map { item in
      let key = item.item.key ?? ""
      return SkinView.Item(
        key: key, glyph: KeyMaps.glyph(for: key) ?? key, type: item.item.type.rawValue,
        label: item.item.displayName, detail: detail(for: item.item.type),
        shortcut: TopEdge.globalShortcut(for: item, atRoot: state.navigationPath.isEmpty)
          .map(TopEdge.shortcutLabel),
        icon: SkinIcons.dataURL(for: item))
    }
    return content
  }

  private static func appName(_ bundleID: String) -> String? {
    NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName
  }

  private static func detail(for type: Type) -> String {
    switch type {
    case .group: return "Group"
    case .application: return "Application"
    case .url: return "Link"
    case .command: return "Command"
    case .folder: return "Folder"
    case .text: return "Text"
    case .shortcut: return "Shortcut"
    }
  }
}

/// Icons as data URLs, because a skin's page cannot read files outside its folder.
enum SkinIcons {
  private static let cache = NSCache<NSString, NSString>()
  private static let pixels = 72

  static func dataURL(for item: ActionOrGroup) -> String? {
    let (path, fallback) = source(for: item)
    let key = (path ?? "symbol:\(fallback)") as NSString
    if let known = cache.object(forKey: key) { return known as String }
    let size = NSSize(width: pixels, height: pixels)
    let image =
      path.flatMap { CustomIcon.isImagePath($0) ? CustomIcon.image(atPath: $0, size: size) : nil }
      ?? path.flatMap(fileIcon) ?? symbol(path ?? fallback) ?? symbol(fallback)
    guard let image, let png = png(of: image, size: size) else { return nil }
    let url = "data:image/png;base64," + png.base64EncodedString()
    cache.setObject(url as NSString, forKey: key)
    return url
  }

  /// A file or symbol name chosen for the item, and the symbol for its type.
  private static func source(for item: ActionOrGroup) -> (String?, String) {
    let symbol: String
    switch item.item.type {
    case .group, .folder: symbol = "folder.fill"
    case .application: symbol = "app.dashed"
    case .url: symbol = "link"
    case .command: symbol = "terminal"
    case .text: symbol = "text.cursor"
    case .shortcut: symbol = "keyboard"
    }
    if let custom = item.item.iconPath, !custom.isEmpty { return (custom, symbol) }
    if case .action(let action) = item, action.type == .application {
      return ((action.value as NSString).expandingTildeInPath, symbol)
    }
    return (nil, symbol)
  }

  private static func fileIcon(_ path: String) -> NSImage? {
    let expanded = (path as NSString).expandingTildeInPath
    guard path.contains("/"), FileManager.default.fileExists(atPath: expanded) else { return nil }
    return NSWorkspace.shared.icon(forFile: expanded)
  }

  /// White on a gray tile, which reads on light and dark skins alike.
  private static func symbol(_ name: String) -> NSImage? {
    let configuration = NSImage.SymbolConfiguration(pointSize: 34, weight: .medium)
      .applying(.init(paletteColors: [.white]))
    guard
      let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration)
    else { return nil }
    let side = CGFloat(pixels)
    return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
      NSColor(calibratedWhite: 0.46, alpha: 1).setFill()
      NSBezierPath(roundedRect: rect.insetBy(dx: 5, dy: 5), xRadius: 15, yRadius: 15).fill()
      let scale = min(1, 42 / max(glyph.size.width, glyph.size.height))
      let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
      glyph.draw(
        in: NSRect(
          x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width,
          height: size.height))
      return true
    }
  }

  private static func png(of image: NSImage, size: NSSize) -> Data? {
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    image.draw(in: NSRect(origin: .zero, size: size))
    return bitmap.representation(using: .png, properties: [:])
  }
}

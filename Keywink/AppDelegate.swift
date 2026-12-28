import Cocoa
import Combine
import Defaults
import KeyboardShortcuts
import Settings
import Sparkle
import SwiftUI
import UserNotifications

let updateLocationIdentifier = "UpdateCheck"

@NSApplicationMain
class AppDelegate: NSObject, NSApplicationDelegate,
  SPUStandardUserDriverDelegate,
  UNUserNotificationCenterDelegate,
  NSWindowDelegate
{
  var controller: Controller!

  let statusItem = StatusItem()
  let config = UserConfig()

  var state: UserState!
  private var updaterController: SPUStandardUpdaterController?
  private var rootObservation: AnyCancellable?
  private var registeredGroupKeys: Set<String> = []
  private var registeredShortcuts: [GlobalShortcuts.Configured] = []
  private var shortcutTasks: [Task<Void, Never>] = []
  private var modifierTrigger: ModifierTrigger?
  /// URLs that launched Keywink arrive before it is ready to handle them.
  private var pendingURLs: [URL] = []

  lazy var settingsWindowController = SettingsWindowController(
    panes: [
      Settings.Pane(
        identifier: .general, title: "General",
        toolbarIcon: NSImage(named: NSImage.preferencesGeneralName)!,
        contentView: { GeneralPane().environmentObject(self.config) }
      ),
      Settings.Pane(
        identifier: .opening, title: "Opening",
        toolbarIcon: NSImage(
          systemSymbolName: "keyboard", accessibilityDescription: "Opening")!,
        contentView: { OpeningPane() }),
      Settings.Pane(
        identifier: .advanced, title: "Advanced",
        toolbarIcon: NSImage(named: NSImage.advancedName)!,
        contentView: {
          AdvancedPane().environmentObject(self.config)
        }),
      Settings.Pane(
        identifier: .statistics, title: "Statistics",
        toolbarIcon: NSImage(
          systemSymbolName: "chart.bar", accessibilityDescription: "Statistics")!,
        contentView: { StatisticsPane() }),
    ],
    style: .segmentedControl,
  )

  func applicationDidFinishLaunching(_: Notification) {

    guard
      ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1"
    else { return }
    guard !isRunningTests() else { return }

    if Self.hasUpdateConfiguration(Bundle.main.infoDictionary ?? [:]) {
      updaterController = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    UNUserNotificationCenter.current().delegate = self

    NSApp.mainMenu = MainMenu()

    _ = ActiveApplication.shared
    config.ensureAndLoad()
    config.startWatching()
    state = UserState(userConfig: config)
    controller = Controller(userState: state, userConfig: config)

    statusItem.handlePreferences = {
      self.showSettings()
    }
    statusItem.handleAbout = {
      NSApp.orderFrontStandardAboutPanel(nil)
    }
    statusItem.handleReloadConfig = {
      self.config.reloadFromFile()
    }
    statusItem.handleRevealConfig = {
      NSWorkspace.shared.activateFileViewerSelecting([self.config.url])
    }
    statusItem.updateMenuTitle =
      updaterController == nil ? "Keywink Releases…" : "Check for Updates…"
    statusItem.handleCheckForUpdates = {
      if let updaterController = self.updaterController {
        updaterController.checkForUpdates(nil)
      } else {
        NSWorkspace.shared.open(URL(string: "https://github.com/niklas-heer/Keywink/releases")!)
      }
    }

    Task {
      for await value in Defaults.updates(.showMenuBarIcon) {
        if value {
          self.statusItem.enable()
        } else {
          self.statusItem.disable()
        }
      }
    }

    // Initialize status item according to current preference
    if Defaults[.showMenuBarIcon] {
      statusItem.enable()
    } else {
      statusItem.disable()
    }

    // Activation policy is managed solely by the Settings window

    registerGlobalShortcuts()
    observeGroupShortcutChanges()

    Task { @MainActor in
      for await key in Defaults.updates(.modifierTrigger) {
        self.modifierTrigger?.stop()
        self.modifierTrigger = ModifierTrigger(key: key) { outcome in
          self.handleModifierTrigger(outcome)
        }
      }
    }
    Task { @MainActor in
      for await _ in Defaults.updates(.configDir, initial: false) {
        self.config.directoryDidChange()
      }
    }

    let urls = pendingURLs
    pendingURLs = []
    urls.forEach(handleURL)
  }

  private func handleModifierTrigger(_ outcome: ModifierTriggerState.Outcome) {
    switch outcome {
    case .open: activate()
    case .close: if controller.window.isVisible { hide() }
    case .none: break
    }
  }

  /// Opening Keywink again, for example from Finder, Spotlight, or `open -a Keywink`, shows
  /// the guide. That also helps when the menu bar item is hidden.
  func applicationShouldHandleReopen(
    _ sender: NSApplication, hasVisibleWindows: Bool
  ) -> Bool {
    guard controller != nil,
      !sender.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) })
    else { return true }
    show()
    return false
  }

  func activate() {
    if self.controller.window.isKeyWindow {
      switch Defaults[.reactivateBehavior] {
      case .hide:
        self.hide()
      case .reset:
        self.controller.userState.clear()
      case .nothing:
        return
      }
    } else if self.controller.window.isVisible {
      // should never happen as the window will self-hide when not key
      self.controller.window.makeKeyAndOrderFront(nil)
    } else {
      self.show()
    }
  }

  /// Registers the activation shortcut and one shortcut per first-level group that still
  /// exists in the configuration. Stored shortcuts of deleted or renamed groups stay
  /// unregistered, so they cannot grab their key combination anymore.
  @MainActor
  public func registerGlobalShortcuts() {
    // The test host keeps shortcuts in memory; KeyboardShortcuts would read the real ones.
    guard !isRunningTests() else { return }
    KeyboardShortcuts.removeAllHandlers()

    KeyboardShortcuts.onKeyDown(for: .activate) {
      self.activate()
    }
    KeyboardShortcuts.onKeyDown(for: .repeatLastAction) {
      self.controller.repeatLastAction()
    }

    KeyboardShortcuts.onKeyDown(for: .openCurrentAppGroup) {
      self.controller.openCurrentAppGroup()
    }

    for task in shortcutTasks { task.cancel() }
    registeredShortcuts = GlobalShortcuts.configured(in: config.root)
    shortcutTasks = registeredShortcuts.map { item in
      Task { @MainActor [weak self] in
        for await _ in KeyboardShortcuts.events(.keyDown, for: item.shortcut) {
          self?.controller.trigger(at: item.path)
        }
      }
    }

    let groupKeys = GlobalShortcuts.activeGroupKeys(
      in: config.root, stored: Defaults[.groupShortcuts])
    registeredGroupKeys = groupKeys
    for groupKey in groupKeys {
      KeyboardShortcuts.onKeyDown(for: GlobalShortcuts.groupName(for: groupKey)) {
        self.controller.openRootGroup(for: groupKey)
      }
    }
    if groupKeys.isEmpty && registeredShortcuts.isEmpty && Defaults[.modifierTrigger] == .off
      && !KeyboardShortcuts.isEnabled(for: .activate)
    {
      showSettings()
    }
  }

  /// Re-registers group shortcuts whenever the set of first-level groups with a shortcut
  /// changes, for example after a reload, an import, or deleting a group in the editor.
  private func observeGroupShortcutChanges() {
    rootObservation = config.$root
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self else { return }
          let groupKeys = GlobalShortcuts.activeGroupKeys(
            in: self.config.root, stored: Defaults[.groupShortcuts])
          if groupKeys != self.registeredGroupKeys
            || GlobalShortcuts.configured(in: self.config.root) != self.registeredShortcuts
          {
            self.registerGlobalShortcuts()
          }
        }
      }
  }

  func applicationWillTerminate(_ notification: Notification) {
    // Config saves automatically on changes
  }

  @IBAction
  func settingsMenuItemActionHandler(_: NSMenuItem) {
    showSettings()
  }

  func show() {
    controller.show()
  }

  func hide() {
    controller.hide()
  }

  // MARK: - Sparkle Gentle Reminders

  @objc var supportsGentleScheduledUpdateReminders: Bool {
    return true
  }

  func standardUserDriverWillHandleShowingUpdate(
    _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
    state: SPUUserUpdateState
  ) {
    // Do not change activation policy here; Settings drives visibility

    if !state.userInitiated {
      NSApp.dockTile.badgeLabel = "1"

      requestNotificationsAuthorizationIfNeeded { granted in
        guard granted else { return }
        let content = UNMutableNotificationContent()
        content.title = "Keywink Update Available"
        content.body = "Version \(update.displayVersionString) is now available"

        let request = UNNotificationRequest(
          identifier: updateLocationIdentifier, content: content,
          trigger: nil)
        UNUserNotificationCenter.current().add(request)
      }
    }
  }

  func standardUserDriverDidReceiveUserAttention(
    forUpdate update: SUAppcastItem
  ) {
    NSApp.dockTile.badgeLabel = ""

    UNUserNotificationCenter.current().removeDeliveredNotifications(
      withIdentifiers: [
        updateLocationIdentifier
      ])
  }

  func standardUserDriverWillFinishUpdateSession() {}

  // MARK: - UNUserNotificationCenter Delegate

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.notification.request.identifier
      == updateLocationIdentifier
      && response.actionIdentifier == UNNotificationDefaultActionIdentifier
    {
      updaterController?.checkForUpdates(nil)
    }
    completionHandler()
  }

  func isRunningTests() -> Bool {
    RuntimeEnvironment.isRunningTests
  }

  static func hasUpdateConfiguration(_ info: [String: Any]) -> Bool {
    guard let feed = info["SUFeedURL"] as? String,
      let url = URL(string: feed), url.scheme == "https", url.host?.isEmpty == false,
      let publicKey = info["SUPublicEDKey"] as? String,
      let keyData = Data(base64Encoded: publicKey), keyData.count == 32
    else { return false }
    return true
  }

  // MARK: - URL Scheme Handling

  func application(_ application: NSApplication, open urls: [URL]) {
    guard controller != nil else {
      pendingURLs += urls
      return
    }
    urls.forEach(handleURL)
  }

  private func handleURL(_ url: URL) {
    let action = URLSchemeHandler.parse(url)

    switch action {
    case .settings:
      showSettings()
    case .about:
      NSApp.orderFrontStandardAboutPanel(nil)
    case .configReload:
      config.reloadFromFile()
    case .configReveal:
      NSWorkspace.shared.selectFile(config.path, inFileViewerRootedAtPath: "")
    case .activate:
      activate()
    case .hide:
      hide()
    case .reset:
      state.clear()
    case .repeatLastAction:
      controller.repeatLastAction()
    case .openCurrentAppGroup:
      controller.openCurrentAppGroup()
    case .navigate(let keys, let execute):
      show()
      processKeys(keys, execute: execute)
    case .show:
      show()
    case .invalid:
      return
    }
  }

  private func processKeys(_ keys: [String], execute: Bool = true) {
    for key in keys {
      // Stop after an action has run; the remaining keys have nothing to act on.
      guard controller.window.isVisible else { return }
      controller.handleKey(key, execute: execute)
    }
  }

  // MARK: - Activation Policy: Only Settings Visibility Controls It

  private func showSettings() {
    // Behave like a normal app while Settings is open
    NSApp.setActivationPolicy(.regular)
    settingsWindowController.show()
    NSApp.activate(ignoringOtherApps: true)
    settingsWindowController.window?.delegate = self
  }

  // Revert to accessory when Settings window closes
  func windowWillClose(_ notification: Notification) {
    guard let win = notification.object as? NSWindow,
      win == settingsWindowController.window
    else { return }
    NSApp.setActivationPolicy(.accessory)
  }

  private func requestNotificationsAuthorizationIfNeeded(
    completion: @escaping (Bool) -> Void
  ) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      switch settings.authorizationStatus {
      case .notDetermined:
        UNUserNotificationCenter.current().requestAuthorization(options: [
          .alert, .badge, .sound,
        ]) { granted, _ in
          DispatchQueue.main.async { completion(granted) }
        }
      case .authorized, .provisional, .ephemeral:
        DispatchQueue.main.async { completion(true) }
      case .denied:
        DispatchQueue.main.async { completion(false) }
      @unknown default:
        DispatchQueue.main.async { completion(false) }
      }
    }
  }
}

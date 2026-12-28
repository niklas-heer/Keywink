import AppKit

/// Remembers which app the user was in, even while Keywink itself is active. Opening Keywink
/// from Finder, a launcher, or a URL activates it, and macOS does not hand focus back when only
/// a panel closes.
@MainActor
final class ActiveApplication {
  static let shared = ActiveApplication()

  private var lastOther: NSRunningApplication?
  private var observer: NSObjectProtocol?

  private init() {
    let frontmost = NSWorkspace.shared.frontmostApplication
    if frontmost != .current { lastOther = frontmost }
    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
    ) { [weak self] notification in
      let app =
        notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
      MainActor.assumeIsolated {
        guard let app, app != .current else { return }
        self?.lastOther = app
      }
    }
  }

  /// The app the user is working in: the frontmost one, or the previous one while Keywink is
  /// active.
  var current: NSRunningApplication? {
    let frontmost = NSWorkspace.shared.frontmostApplication
    return frontmost == .current ? lastOther : frontmost
  }

  /// Gives focus back to the previous app when Keywink is active without a regular window.
  func restore() {
    // The test host has to stay active: another app coming forward closes the next test's guide.
    guard !RuntimeEnvironment.isRunningTests else { return }
    guard NSApp.isActive, let lastOther, !lastOther.isTerminated,
      !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) })
    else { return }
    if #available(macOS 14, *) {
      NSApp.yieldActivation(to: lastOther)
      lastOther.activate(from: .current)
    } else {
      lastOther.activate(options: [])
    }
  }
}

import AppKit
import Defaults

/// Modifier keys that can open Keywink on their own, without another key.
enum ModifierTriggerKey: String, CaseIterable, Identifiable, Defaults.Serializable {
  case off
  case hyper
  case rightCommand
  case rightOption
  case rightControl
  case rightShift

  var id: Self { self }

  var description: String {
    switch self {
    case .off: return "Off"
    case .hyper: return "✦ Hyper (⌃⌥⇧⌘)"
    case .rightCommand: return "Right ⌘"
    case .rightOption: return "Right ⌥"
    case .rightControl: return "Right ⌃"
    case .rightShift: return "Right ⇧"
    }
  }

  /// True when exactly this trigger is held. Right-hand keys are told apart by the
  /// device-dependent bits that macOS keeps in the low half of the flags.
  func isHeld(_ flags: NSEvent.ModifierFlags) -> Bool {
    let held = flags.intersection([.command, .option, .control, .shift])
    func onlyRight(_ modifier: NSEvent.ModifierFlags, right: UInt, left: UInt) -> Bool {
      held == modifier && flags.rawValue & right != 0 && flags.rawValue & left == 0
    }
    switch self {
    case .off: return false
    case .hyper: return held == [.command, .option, .control, .shift]
    case .rightCommand: return onlyRight(.command, right: 0x10, left: 0x08)
    case .rightOption: return onlyRight(.option, right: 0x40, left: 0x20)
    case .rightControl: return onlyRight(.control, right: 0x2000, left: 0x01)
    case .rightShift: return onlyRight(.shift, right: 0x04, left: 0x02)
    }
  }
}

/// Decides what pressing and releasing the trigger means. Holding it opens Keywink at once and
/// letting go closes it again; a short tap leaves it open for typing.
struct ModifierTriggerState {
  enum Outcome: Equatable {
    case none
    case open
    case close
  }

  static let tapDuration: TimeInterval = 0.4

  private var pressedAt: TimeInterval?
  private var keyCountAtPress: UInt32 = 0

  /// `keyCount` is the system-wide number of key presses so far. When it moved, the trigger was
  /// part of a sequence or of another app's shortcut, so releasing it always closes Keywink.
  mutating func update(isHeld: Bool, time: TimeInterval, keyCount: UInt32) -> Outcome {
    if isHeld {
      guard pressedAt == nil else { return .none }
      pressedAt = time
      keyCountAtPress = keyCount
      return .open
    }
    guard let start = pressedAt else { return .none }
    pressedAt = nil
    let tapped = time - start < Self.tapDuration && keyCount == keyCountAtPress
    return tapped ? .none : .close
  }
}

/// Watches modifier keys in every app and feeds `ModifierTriggerState`.
@MainActor
final class ModifierTrigger {
  private let key: ModifierTriggerKey
  private let onOutcome: (ModifierTriggerState.Outcome) -> Void
  private var state = ModifierTriggerState()
  private var monitors: [Any] = []

  init(key: ModifierTriggerKey, onOutcome: @escaping (ModifierTriggerState.Outcome) -> Void) {
    self.key = key
    self.onOutcome = onOutcome
    guard key != .off else { return }
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: .flagsChanged, handler: { [weak self] event in self?.handle(event) })
    {
      monitors.append(global)
    }
    // Global monitors skip the app's own windows, so watch those separately.
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: .flagsChanged,
      handler: { [weak self] event in
        self?.handle(event)
        return event
      })
    {
      monitors.append(local)
    }
  }

  func stop() {
    monitors.forEach(NSEvent.removeMonitor)
    monitors = []
  }

  private func handle(_ event: NSEvent) {
    let outcome = state.update(
      isHeld: key.isHeld(event.modifierFlags), time: event.timestamp,
      keyCount: CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown))
    if outcome != .none { onOutcome(outcome) }
  }
}

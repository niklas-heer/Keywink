import Defaults
import Settings
import SwiftUI

/// How Keywink opens, where it appears, and when it closes.
struct OpeningPane: View {
  private let contentWidth = 640.0

  @Default(.reactivateBehavior) private var reactivateBehavior
  @Default(.screen) private var screen
  @Default(.modifierTrigger) private var modifierTrigger
  @Default(.guideDelayMS) private var guideDelayMS
  @Default(.autoHideSeconds) private var autoHideSeconds
  @State private var isTrusted = KeySimulator.isTrusted(prompt: false)

  var body: some View {
    Settings.Container(contentWidth: contentWidth) {
      Settings.Section(title: "Activation", bottomDivider: true) {
        VStack(alignment: .leading) {
          Text(
            "Pressing the global shortcut key while Keywink is active should …"
          )

          Picker(
            "Reactivation behavior", selection: $reactivateBehavior
          ) {
            Text("Hide Keywink").tag(ReactivateBehavior.hide)
            Text("Reset group selection").tag(ReactivateBehavior.reset)
            Text("Do nothing").tag(ReactivateBehavior.nothing)
          }
          .labelsHidden()
          .frame(width: 220)
        }
      }

      Settings.Section(
        title: "Open with a modifier", bottomDivider: true, verticalAlignment: .top
      ) {
        VStack(alignment: .leading, spacing: 6) {
          Picker("Open with a modifier", selection: $modifierTrigger) {
            ForEach(ModifierTriggerKey.allCases) { key in
              Text(key.description).tag(key)
            }
          }
          .labelsHidden()
          .frame(width: 220)
          Text(
            "Tap the key to open Keywink, or hold it while you type and let go to close. This works next to the global shortcut."
          )
          .font(.caption)
          .foregroundColor(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          if modifierTrigger != .off && !isTrusted {
            HStack {
              Text("Needs Accessibility permission to notice the key in other apps.")
                .font(.caption)
                .foregroundColor(.red)
              Button("Allow…") { isTrusted = KeySimulator.isTrusted(prompt: true) }
            }
          }
        }
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in isTrusted = KeySimulator.isTrusted(prompt: false) }
      }

      Settings.Section(title: "Timing", bottomDivider: true, verticalAlignment: .top) {
        VStack(alignment: .leading, spacing: 6) {
          HStack {
            Text("Show Key Guide or a skin after")
            TextField("Delay", value: $guideDelayMS, formatter: Self.wholeNumbers(upTo: 5000))
              .labelsHidden()
              .frame(width: 50)
            Text("milliseconds")
          }
          Text(
            "Keys work at once. With a delay, shortcuts you know by heart run without the guide."
          )
          .font(.caption)
          .foregroundColor(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          HStack {
            Text("Close after")
            TextField("Close", value: $autoHideSeconds, formatter: Self.wholeNumbers(upTo: 3600))
              .labelsHidden()
              .frame(width: 50)
            Text("seconds without a key press (0 = never)")
          }
        }
      }

      Settings.Section(title: "Show Keywink on") {
        Picker("", selection: $screen) {
          Text("Screen containing mouse").tag(Screen.mouse)
          Text("Primary screen").tag(Screen.primary)
          Text("Screen with active window").tag(Screen.activeWindow)
        }
        .labelsHidden()
        .frame(width: 220)
      }
    }
  }

  private static func wholeNumbers(upTo maximum: Int) -> NumberFormatter {
    let formatter = NumberFormatter()
    formatter.allowsFloats = false
    formatter.minimum = 0
    formatter.maximum = NSNumber(value: maximum)
    return formatter
  }
}

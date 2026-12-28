import CoreServices
import Foundation

/// Reports changes to the configuration file made by other programs: text editors that save in
/// place, editors that replace the file, and folder sync. Watches the directory, and the real
/// location too when the file is a symbolic link, as in many dotfiles setups.
final class ConfigFileWatcher {
  private var stream: FSEventStreamRef?
  private let onChange: () -> Void

  /// `onChange` runs on the main queue, at most once per `latency` for a burst of changes.
  init(file: URL, latency: TimeInterval = 0.3, onChange: @escaping () -> Void) {
    self.onChange = onChange
    let directories = Set([
      file.deletingLastPathComponent().path,
      file.resolvingSymlinksInPath().deletingLastPathComponent().path,
    ])
    var context = FSEventStreamContext(
      version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil,
      copyDescription: nil)
    stream = FSEventStreamCreate(
      nil,
      { _, info, _, _, _, _ in
        guard let info else { return }
        Unmanaged<ConfigFileWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
      },
      &context, Array(directories) as CFArray,
      FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
      FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents))
    if let stream {
      FSEventStreamSetDispatchQueue(stream, .main)
      FSEventStreamStart(stream)
    }
  }

  deinit {
    guard let stream else { return }
    FSEventStreamStop(stream)
    FSEventStreamInvalidate(stream)
    FSEventStreamRelease(stream)
  }
}

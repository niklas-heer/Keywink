import XCTest

@testable import Keywink

final class ConfigFileWatcherTests: XCTestCase {
  private var directory: URL!
  private var other: URL!

  override func setUpWithError() throws {
    let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    directory = base.appendingPathComponent("config")
    other = base.appendingPathComponent("dotfiles")
    for folder in [directory!, other!] {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
  }

  override func tearDownWithError() throws {
    try? FileManager.default.removeItem(at: directory.deletingLastPathComponent())
  }

  func testReportsReplacedFiles() throws {
    let file = directory.appendingPathComponent("config.json")
    try Data("{}".utf8).write(to: file)
    let changed = expectation(description: "change reported")
    changed.assertForOverFulfill = false
    let watcher = ConfigFileWatcher(file: file, latency: 0.05) { changed.fulfill() }
    try withExtendedLifetime(watcher) {
      try Data("{\"actions\":[]}".utf8).write(to: file, options: .atomic)
      wait(for: [changed], timeout: 5)
    }
  }

  func testFollowsSymbolicLinks() throws {
    let target = other.appendingPathComponent("config.json")
    try Data("{}".utf8).write(to: target)
    let link = directory.appendingPathComponent("config.json")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
    let changed = expectation(description: "change reported")
    changed.assertForOverFulfill = false
    let watcher = ConfigFileWatcher(file: link, latency: 0.05) { changed.fulfill() }
    try withExtendedLifetime(watcher) {
      try Data("{\"actions\":[]}".utf8).write(to: target)
      wait(for: [changed], timeout: 5)
    }
  }
}

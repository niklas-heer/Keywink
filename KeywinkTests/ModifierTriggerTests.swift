import AppKit
import XCTest

@testable import Keywink

final class ModifierTriggerTests: XCTestCase {
  func testTapLeavesTheGuideOpen() {
    var state = ModifierTriggerState()
    XCTAssertEqual(state.update(isHeld: true, time: 1, keyCount: 5), .open)
    XCTAssertEqual(state.update(isHeld: true, time: 1.1, keyCount: 5), .none)
    XCTAssertEqual(state.update(isHeld: false, time: 1.2, keyCount: 5), .none)
  }

  func testHoldingClosesOnRelease() {
    var state = ModifierTriggerState()
    XCTAssertEqual(state.update(isHeld: true, time: 1, keyCount: 5), .open)
    XCTAssertEqual(state.update(isHeld: false, time: 2, keyCount: 5), .close)
    XCTAssertEqual(state.update(isHeld: false, time: 3, keyCount: 5), .none)
  }

  func testUsingTheModifierInAnotherShortcutCloses() {
    var state = ModifierTriggerState()
    XCTAssertEqual(state.update(isHeld: true, time: 1, keyCount: 5), .open)
    XCTAssertEqual(state.update(isHeld: false, time: 1.1, keyCount: 6), .close)
  }

  func testTellsRightAndLeftModifiersApart() {
    func flags(_ modifiers: NSEvent.ModifierFlags, device: UInt) -> NSEvent.ModifierFlags {
      NSEvent.ModifierFlags(rawValue: modifiers.rawValue | device)
    }
    XCTAssertTrue(ModifierTriggerKey.rightCommand.isHeld(flags(.command, device: 0x10)))
    XCTAssertFalse(ModifierTriggerKey.rightCommand.isHeld(flags(.command, device: 0x08)))
    XCTAssertFalse(ModifierTriggerKey.rightCommand.isHeld(flags(.command, device: 0x18)))
    XCTAssertFalse(ModifierTriggerKey.rightCommand.isHeld(flags([.command, .shift], device: 0x10)))
    XCTAssertTrue(ModifierTriggerKey.hyper.isHeld([.command, .option, .control, .shift]))
    XCTAssertFalse(ModifierTriggerKey.hyper.isHeld([.command, .option, .control]))
    XCTAssertFalse(ModifierTriggerKey.off.isHeld([]))
  }
}

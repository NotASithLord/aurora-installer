#if os(macOS)
  import Foundation
  import XCTest
  @testable import AuroraAppleInstallerTrustCore

  final class SpeakerFillStatusTests: XCTestCase {
    func testOnlyAFillThatWasNeededAndLeftOutKeepsTheSpeakersMuted() {
      XCTAssertEqual(SpeakerFillStatus.of(.success(Data("fill".utf8))), .collected)
      XCTAssertEqual(SpeakerFillStatus.of(.success(nil)), .notNeeded)
      XCTAssertEqual(
        SpeakerFillStatus.of(.failure(NativeLSM2Fill.Failure.componentMismatch)),
        .componentMismatch)
      XCTAssertEqual(
        SpeakerFillStatus.of(.failure(NativeLSM2Fill.Failure("lsm2 parameter readback timed out"))),
        .readbackFailed)
      XCTAssertEqual(SpeakerFillStatus.of(.failure(CocoaError(.fileReadUnknown))), .readbackFailed)
      XCTAssertFalse(SpeakerFillStatus.collected.leavesSpeakersMuted)
      XCTAssertFalse(SpeakerFillStatus.notNeeded.leavesSpeakersMuted)
      XCTAssertTrue(SpeakerFillStatus.componentMismatch.leavesSpeakersMuted)
      XCTAssertTrue(SpeakerFillStatus.readbackFailed.leavesSpeakersMuted)
    }

    /// The pinned reader throws the very failure the status names.
    func testThePinnedReaderReportsAComponentMismatch() {
      let reader = NativeLSM2Fill.pinned(
        { _, _, _ in throw NativeLSM2Fill.Failure("never called") },
        componentSHA256: String(repeating: "5a", count: 32),
        installed: { String(repeating: "6b", count: 32) })
      XCTAssertThrowsError(try reader("strip", NSDictionary(), [:])) {
        XCTAssertEqual($0 as? NativeLSM2Fill.Failure, .componentMismatch)
      }
    }

    /// Ready cautions only when both digests are known and differ.
    func testTheReadyCautionNeedsTwoKnownDifferentDigests() {
      let pinned = String(repeating: "5a", count: 32)
      let other = String(repeating: "6b", count: 32)
      typealias Preflight = SpeakerFillPreflight
      XCTAssertTrue(Preflight.componentDiffers(pinned: pinned, installed: { other }))
      XCTAssertFalse(Preflight.componentDiffers(pinned: pinned, installed: { pinned }))
      XCTAssertFalse(Preflight.componentDiffers(pinned: nil, installed: { other }))
      XCTAssertFalse(Preflight.componentDiffers(pinned: "not a digest", installed: { other }))
      XCTAssertFalse(
        Preflight.componentDiffers(
          pinned: pinned, installed: { throw NativeLSM2Fill.Failure("lsm2 component unreadable") }))
      XCTAssertFalse(Preflight.componentDiffers(pinned: pinned, installed: { "" }))
    }
  }
#endif

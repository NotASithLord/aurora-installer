#if os(macOS)
  import AuroraAppleInstallerTrustCore
  import AuroraInstallerUXCore
  import XCTest
  @testable import AuroraAppleInstallerApp

  /// The Done screen tells the owner about muted speakers only when this
  /// Mac's speakers needed the lsm2 fill and the installer left it out.
  final class SpeakerFillDisplayTests: XCTestCase {
    func testDoneShowsTheSpeakerWarningOnlyForAMissingFill() {
      let actions: [InstallerNextAction] = [
        .enterRecovery, .attachInstallationMedia, .verifyInstalledSystem,
      ]
      for action in actions {
        for status: SpeakerFillStatus? in [nil, .collected, .notNeeded] {
          let display = LiveInstallerEnvironment.completionDisplay(
            nextAction: action, requiredHumanSteps: [], speakerFill: status)
          XCTAssertNil(display.notice, "\(action) \(String(describing: status))")
          XCTAssertNil(display.handoff?.notice)
        }
        for status in [SpeakerFillStatus.componentMismatch, .readbackFailed] {
          let display = LiveInstallerEnvironment.completionDisplay(
            nextAction: action, requiredHumanSteps: [], speakerFill: status)
          XCTAssertEqual(display.notice, PlainLanguage.speakerFillMissing)
          if action == .verifyInstalledSystem {
            XCTAssertNil(display.handoff)
          } else {
            XCTAssertEqual(display.handoff?.notice, PlainLanguage.speakerFillMissing)
          }
        }
      }
    }

    /// The speaker line never replaces the encryption choice's warning.
    func testTheSpeakerWarningSitsBesideTheInstallConfWarning() {
      let display = LiveInstallerEnvironment.completionDisplay(
        nextAction: .enterRecovery, requiredHumanSteps: [], installConf: .notRecorded,
        speakerFill: .componentMismatch)
      XCTAssertEqual(display.handoff?.warning, PlainLanguage.installConfWarning(.notRecorded))
      XCTAssertEqual(display.handoff?.notice, PlainLanguage.speakerFillMissing)
    }
  }
#endif

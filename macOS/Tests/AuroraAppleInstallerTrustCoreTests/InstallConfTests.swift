#if os(macOS)
  import XCTest

  @testable import AuroraAppleInstallerTrustCore

  final class InstallConfTests: XCTestCase {
    func testSerializesFormatEncryptAndLane() throws {
      let conf = try InstallConf(encrypt: true, lane: "rc")
      XCTAssertEqual(conf.serialized, "format=1\nencrypt=1\nlane=rc\n")
      XCTAssertEqual(try InstallConf.parse(conf.serialized), conf)
      XCTAssertEqual(try InstallConf.parse(conf.serializedData), conf)
    }

    func testSerializesOptOutAndEveryAppChannel() throws {
      XCTAssertEqual(InstallConf.allowedLanes, Set(ReleaseChannel.allCases.map(\.rawValue)))
      for lane in ["stable", "rc", "testing", "edge"] {
        let conf = try InstallConf(encrypt: false, lane: lane)
        XCTAssertEqual(conf.serialized, "format=1\nencrypt=0\nlane=\(lane)\n")
        XCTAssertEqual(try InstallConf.parse(conf.serialized).lane, lane)
        XCTAssertFalse(try InstallConf.parse(conf.serialized).encrypt)
      }
    }

    func testCarriesMacOSKeyboardLayoutAsAFourthLine() throws {
      let conf = try InstallConf(
        encrypt: false, lane: "stable", keyboard: "com.apple.keylayout.Belgian")
      XCTAssertEqual(
        conf.serialized, "format=1\nencrypt=0\nlane=stable\nkeyboard=com.apple.keylayout.Belgian\n")
      XCTAssertEqual(try InstallConf.parse(conf.serialized), conf)
      // A document without the line is still valid and names no layout.
      XCTAssertNil(try InstallConf.parse("format=1\nencrypt=0\nlane=stable\n").keyboard)
    }

    func testRejectsKeyboardLayoutsAFirstBootCouldMisread() {
      for id in [
        "", "com.apple.keylayout.Swiss French", "a\nlane=edge", "-x",
        String(repeating: "a", count: 129),
      ] {
        XCTAssertFalse(InstallConf.isValidKeyboard(id))
        XCTAssertThrowsError(try InstallConf(encrypt: true, lane: "rc", keyboard: id)) {
          XCTAssertEqual($0 as? InstallConfError, .invalidKeyboard)
        }
      }
      for text in [
        "format=1\nencrypt=1\nlane=rc\nkeyboard=\n",
        "format=1\nencrypt=1\nlane=rc\nkeyboard=a b\n",
        "format=1\nencrypt=1\nlane=rc\nlayout=us\n",
        "format=1\nencrypt=1\nlane=rc\nkeyboard=us\nkeyboard=us\n",
      ] {
        XCTAssertThrowsError(try InstallConf.parse(text)) {
          XCTAssertEqual($0 as? InstallConfError, .invalidDocument)
        }
      }
    }

    func testRejectsUnknownLanesAndMalformedDocuments() {
      for lane in ["dev", "rc-aurora", ""] {
        XCTAssertThrowsError(try InstallConf(encrypt: true, lane: lane)) {
          XCTAssertEqual($0 as? InstallConfError, .invalidLane)
        }
      }
      XCTAssertThrowsError(try InstallConf.parse("format=1\nencrypt=1\n")) {
        XCTAssertEqual($0 as? InstallConfError, .invalidDocument)
      }
      XCTAssertThrowsError(try InstallConf.parse("format=2\nencrypt=1\nlane=rc\n")) {
        XCTAssertEqual($0 as? InstallConfError, .invalidDocument)
      }
      XCTAssertThrowsError(try InstallConf.parse("format=1\nencrypt=yes\nlane=rc\n")) {
        XCTAssertEqual($0 as? InstallConfError, .invalidDocument)
      }
    }
  }
#endif

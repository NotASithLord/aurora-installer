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

    func testCarriesTheLayoutsKeymapAfterItsName() throws {
      let keymap = "2:26,31,,b7 16:61,41,e6,c6 57:20,20,a0,"
      let conf = try InstallConf(
        encrypt: true, lane: "edge", keyboard: "com.apple.keylayout.Belgian", keymap: keymap)
      XCTAssertEqual(
        conf.serialized,
        "format=1\nencrypt=1\nlane=edge\nkeyboard=com.apple.keylayout.Belgian\nkeymap=\(keymap)\n")
      XCTAssertEqual(try InstallConf.parse(conf.serialized), conf)
      let alone = try InstallConf(encrypt: true, lane: "edge", keymap: keymap)
      XCTAssertEqual(try InstallConf.parse(alone.serialized), alone)
      // Every typing key at four levels, each U+EFFF, fits the helper's limit.
      let full = (1...64).map { "\(100 + $0):efff,efff,efff,efff" }.joined(separator: " ")
      let largest = try InstallConf(
        encrypt: true, lane: "testing", keyboard: String(repeating: "a", count: 128),
        keymap: full)
      XCTAssertLessThanOrEqual(largest.serializedData.count, InstallConf.maximumBytes)
    }

    func testRejectsKeymapsAFirstBootCouldMisread() {
      for keymap in [
        "", "16:61,41,e6", "16:61,41,e6,c6,", "0:61,,,", "1000:61,,,", "16:6A,,,",
        "16:61,,,  30:71,,,", "16:61,,, ", "16:12345,,,", "16:61,,,\nlane=edge",
        String(repeating: "16:61,41,e6,c6 ", count: 205) + "16:,,,",
      ] {
        XCTAssertFalse(InstallConf.isValidKeymap(keymap))
        XCTAssertThrowsError(try InstallConf(encrypt: true, lane: "rc", keymap: keymap)) {
          XCTAssertEqual($0 as? InstallConfError, .invalidKeymap)
        }
      }
      for text in [
        "format=1\nencrypt=1\nlane=rc\nkeymap=\n",
        "format=1\nencrypt=1\nlane=rc\nkeymap=16:61,,,\nkeyboard=us\n",
        "format=1\nencrypt=1\nlane=rc\nkeymap=16:61,,,\nkeymap=16:61,,,\n",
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

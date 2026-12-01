import Foundation

public enum InstallConfError: Error, Equatable, Sendable {
  case invalidLane
  case invalidKeyboard
  case invalidKeymap
  case invalidDocument
}

/// First-boot handover written to `omarchy/install.conf` on the target ESP
/// after the engine finishes. The signed payload zip is never modified.
/// The distributions' first-boot code reads this path, so the `omarchy`
/// directory name is a published contract and stays as is.
///
/// `keyboard`, when present, is macOS's keyboard layout (its input source ID,
/// such as `com.apple.keylayout.Belgian`): a Mac's keyboard doesn't tell
/// Linux its layout, so a first boot that asks for typing can start with the
/// one the owner uses. Documents without it keep their three lines.
///
/// `keymap`, when present, is what that layout types on each key, so a first
/// boot can load it as the console's keymap whatever the layout is. Entries
/// are space-separated `KEYCODE:PLAIN,SHIFT,OPTION,SHIFT_OPTION`: a Linux
/// keycode, then the four levels' Unicode code points in hex, empty for none.
/// It follows `keyboard` when both are present.
public struct InstallConf: Equatable, Sendable {
  public static let relativePath = "omarchy/install.conf"
  public static let directoryName = "omarchy"
  public static let fileName = "install.conf"
  public static let allowedLanes: Set<String> = ["stable", "rc", "testing", "edge"]
  /// The largest document the helper accepts.
  public static let maximumBytes = 4096

  public let encrypt: Bool
  public let lane: String
  public let keyboard: String?
  public let keymap: String?

  public init(
    encrypt: Bool, lane: String, keyboard: String? = nil, keymap: String? = nil
  ) throws {
    guard Self.allowedLanes.contains(lane) else {
      throw InstallConfError.invalidLane
    }
    if let keyboard, !Self.isValidKeyboard(keyboard) {
      throw InstallConfError.invalidKeyboard
    }
    if let keymap, !Self.isValidKeymap(keymap) {
      throw InstallConfError.invalidKeymap
    }
    self.encrypt = encrypt
    self.lane = lane
    self.keyboard = keyboard
    self.keymap = keymap
  }

  /// A reverse-DNS input source ID on one line: nothing a first boot could misread.
  public static func isValidKeyboard(_ id: String) -> Bool {
    id.utf8.count <= 128 && id.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._-]*/) != nil
  }

  /// Keycodes and hex code points only, within the helper's document limit.
  public static func isValidKeymap(_ keymap: String) -> Bool {
    let entry = /[1-9][0-9]{0,2}:[0-9a-f]{0,4}(?:,[0-9a-f]{0,4}){3}/
    let entries = keymap.split(separator: " ", omittingEmptySubsequences: false)
    return keymap.utf8.count <= 3072 && entries.allSatisfy { $0.wholeMatch(of: entry) != nil }
  }

  public var serialized: String {
    var lines = ["format=1", "encrypt=\(encrypt ? "1" : "0")", "lane=\(lane)"]
    if let keyboard {
      lines.append("keyboard=\(keyboard)")
    }
    if let keymap {
      lines.append("keymap=\(keymap)")
    }
    return lines.map { $0 + "\n" }.joined()
  }

  public var serializedData: Data {
    Data(serialized.utf8)
  }

  public static func parse(_ text: String) throws -> InstallConf {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
      .map(String.init)
    let body = lines.last == "" ? Array(lines.dropLast()) : lines
    guard body.count >= 3, body[0] == "format=1" else {
      throw InstallConfError.invalidDocument
    }
    let encrypt: Bool
    switch body[1] {
    case "encrypt=1":
      encrypt = true
    case "encrypt=0":
      encrypt = false
    default:
      throw InstallConfError.invalidDocument
    }
    guard body[2].hasPrefix("lane=") else {
      throw InstallConfError.invalidDocument
    }
    let lane = String(body[2].dropFirst("lane=".count))
    // The optional lines, each at most once and in this order.
    var rest = body.dropFirst(3)
    func optional(_ key: String) -> String? {
      guard let line = rest.first, line.hasPrefix(key + "=") else { return nil }
      rest = rest.dropFirst()
      return String(line.dropFirst(key.count + 1))
    }
    let keyboard = optional("keyboard")
    let keymap = optional("keymap")
    guard rest.isEmpty else {
      throw InstallConfError.invalidDocument
    }
    do {
      return try InstallConf(encrypt: encrypt, lane: lane, keyboard: keyboard, keymap: keymap)
    } catch InstallConfError.invalidKeyboard, InstallConfError.invalidKeymap {
      throw InstallConfError.invalidDocument
    }
  }

  public static func parse(_ data: Data) throws -> InstallConf {
    guard let text = String(data: data, encoding: .utf8) else {
      throw InstallConfError.invalidDocument
    }
    return try parse(text)
  }
}

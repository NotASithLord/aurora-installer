import Foundation

public enum InstallConfError: Error, Equatable, Sendable {
  case invalidLane
  case invalidKeyboard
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
public struct InstallConf: Equatable, Sendable {
  public static let relativePath = "omarchy/install.conf"
  public static let directoryName = "omarchy"
  public static let fileName = "install.conf"
  public static let allowedLanes: Set<String> = ["stable", "rc", "testing", "edge"]

  public let encrypt: Bool
  public let lane: String
  public let keyboard: String?

  public init(encrypt: Bool, lane: String, keyboard: String? = nil) throws {
    guard Self.allowedLanes.contains(lane) else {
      throw InstallConfError.invalidLane
    }
    if let keyboard, !Self.isValidKeyboard(keyboard) {
      throw InstallConfError.invalidKeyboard
    }
    self.encrypt = encrypt
    self.lane = lane
    self.keyboard = keyboard
  }

  /// A reverse-DNS input source ID on one line: nothing a first boot could misread.
  public static func isValidKeyboard(_ id: String) -> Bool {
    id.utf8.count <= 128 && id.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._-]*/) != nil
  }

  public var serialized: String {
    let lines = [
      "format=1", "encrypt=\(encrypt ? "1" : "0")", "lane=\(lane)",
    ] + (keyboard.map { ["keyboard=\($0)"] } ?? [])
    return lines.map { $0 + "\n" }.joined()
  }

  public var serializedData: Data {
    Data(serialized.utf8)
  }

  public static func parse(_ text: String) throws -> InstallConf {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
      .map(String.init)
    let body = lines.last == "" ? Array(lines.dropLast()) : lines
    guard body.count == 3 || (body.count == 4 && body[3].hasPrefix("keyboard=")) else {
      throw InstallConfError.invalidDocument
    }
    guard body[0] == "format=1" else {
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
    let keyboard = body.count == 4 ? String(body[3].dropFirst("keyboard=".count)) : nil
    do {
      return try InstallConf(encrypt: encrypt, lane: lane, keyboard: keyboard)
    } catch InstallConfError.invalidKeyboard {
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

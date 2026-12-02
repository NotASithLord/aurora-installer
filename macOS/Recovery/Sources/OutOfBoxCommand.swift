import Darwin
import Foundation

/// `aura oobe-install` (`AuroraRecovery --oobe-command ...`): out-of-box
/// installation from System Recovery, before any Aurora installation exists,
/// so it doesn't use `RecoveryActions.cli`'s paired-Recovery checks. Each
/// command reads the disk again and does only the step `OutOfBox.next` names.
///
///   status  --request R [--owner-mechanism first-token|startup-disk]
///   owner   --request R --username NAME [--owner-mechanism M]   (password on stdin)
///   startup-disk --request R --username NAME                    (password on stdin)
///
/// R is the disk stage's request (disk, stubBytes, espBytes, bootBytes,
/// rootMinimumBytes, label). The disk stage itself is `aurora-fresh-install`;
/// filling the startup container isn't built, so on a real Mac `status` stops
/// at `fillStub` until it is.
enum OutOfBoxCommand {
  static let usage =
    "Usage: aura oobe-install status|owner|startup-disk --request REQUEST.json [--owner-mechanism first-token|startup-disk] [--username NAME]"

  static func main(_ arguments: [String]) -> Int32 {
    do {
      try run(arguments)
      return 0
    } catch let refusal as OutOfBoxRefusal {
      fputs("Refused: \(refusal.message)\n", stderr)
      return 2
    } catch let refusal as FreshWholeDiskRefusal {
      fputs("Refused: \(refusal.message)\n", stderr)
      return 2
    } catch {
      fputs("Failed: \(error.localizedDescription)\n", stderr)
      return 1
    }
  }

  static func run(_ arguments: [String]) throws {
    var args = arguments
    func value(_ flag: String) -> String? {
      guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
      let v = args[i + 1]
      args.removeSubrange(i...i + 1)
      return v
    }
    guard let command = args.first else { throw OutOfBoxRefusal(message: usage) }
    args.removeFirst()
    let requestPath = value("--request")
    let mechanismName = value("--owner-mechanism")
    let username = value("--username")
    guard args.isEmpty, let requestPath else { throw OutOfBoxRefusal(message: usage) }
    let mechanism = try mechanismName.map {
      guard let m = OutOfBoxOwnerMechanism(rawValue: $0) else {
        throw OutOfBoxRefusal(message: usage)
      }
      return m
    }
    // recoveryOS only (its RAM disk has CDIS; a booted macOS doesn't), as root.
    guard RecoveryActions.inRecovery, geteuid() == 0 else {
      throw OutOfBoxRefusal(message: "Out-of-box installation runs only as root in recoveryOS.")
    }
    let (disk, request) = try readRequest(requestPath)
    let account: (OutOfBoxStubGroup) throws -> OutOfBoxInstall.Account? = { group in
      guard let record = try RecoveryAccountInstaller.inspect(target(group)) else { return nil }
      return (record.generatedUID, record.phase == "finalized")
    }
    let (_, group, step) = try OutOfBoxInstall.status(
      disk: disk, request: request, mechanism: mechanism, account: account)
    switch command {
    case "status":
      print(OutOfBoxInstall.describe(step))
    case "owner":
      guard let username, let group else { throw OutOfBoxRefusal(message: usage) }
      let password = try readPassword()
      let t = target(group)
      try RecoveryAccountInstaller.refreshMountedGroup(t)
      switch step {
      case .createOwner(let m):
        print("Creating \(username) as this Mac’s first owner (\(m.rawValue)).")
        _ = try RecoveryAccountInstaller.prepare(
          t, username: username, password: password, firstToken: m == .firstToken)
        let record = try RecoveryAccountInstaller.finalize(t, password: password)
        print("Account \(record.username): \(record.phase).")
      case .awaitOwnership, .publishOwner:
        guard try RecoveryAccountInstaller.inspect(t)?.username == username else {
          throw OutOfBoxRefusal(message: "This installation’s account has another name.")
        }
        let record = try RecoveryAccountInstaller.finalize(t, password: password)
        print("Account \(record.username): \(record.phase).")
      default:
        throw OutOfBoxRefusal(message: "Not now. " + OutOfBoxInstall.describe(step))
      }
      let (_, _, after) = try OutOfBoxInstall.status(
        disk: disk, request: request, mechanism: mechanism, account: account)
      print(OutOfBoxInstall.describe(after))
    case "startup-disk":
      guard step == .makeStartupDisk, let username, let group else {
        throw OutOfBoxRefusal(message: "Not now. " + OutOfBoxInstall.describe(step))
      }
      guard try RecoveryAccountInstaller.inspect(target(group))?.username == username else {
        throw OutOfBoxRefusal(message: "Only this installation’s owner can authorize it.")
      }
      guard
        let device = try AccountNativeCommand.disk(group.systemUUID)["DeviceIdentifier"]
          as? String
      else { throw OutOfBoxRefusal(message: "The startup container’s System volume isn’t listed.") }
      var input = try readPassword()
      input.append(10)
      let result = try AccountNativeCommand.run(
        "/usr/sbin/bless", OutOfBoxInstall.blessArguments(systemDevice: device, username: username),
        input: input, timeout: 90)
      guard result.status == 0 else {
        throw OutOfBoxInstall.failure(
          "bless couldn’t make the startup container the startup disk (\(result.status)): \(String(decoding: result.output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))"
        )
      }
      let (_, _, after) = try OutOfBoxInstall.status(
        disk: disk, request: request, mechanism: mechanism, account: account)
      guard after == .setupInStubRecovery else {
        throw OutOfBoxInstall.failure("bless succeeded but the startup disk didn’t change.")
      }
      print(OutOfBoxInstall.describe(after))
    default:
      throw OutOfBoxRefusal(message: usage)
    }
  }

  static func target(_ g: OutOfBoxStubGroup) -> RecoveryAccountTarget {
    RecoveryAccountTarget(
      volumeName: g.name, systemUUID: g.systemUUID, dataUUID: g.dataUUID, groupUUID: g.groupUUID,
      prebootUUID: g.prebootUUID)
  }

  static func readRequest(_ path: String) throws -> (String, FreshWholeDiskRequest) {
    guard let data = FileManager.default.contents(atPath: path),
      let r = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      let disk = r["disk"] as? String, let label = r["label"] as? String
    else { throw OutOfBoxRefusal(message: "The request at \(path) can’t be read.") }
    func n(_ v: Any?) -> UInt64 {
      guard let x = v as? NSNumber, x.int64Value > 0 else { return 0 }
      return x.uint64Value
    }
    return (
      disk,
      FreshWholeDiskRequest(
        stubBytes: n(r["stubBytes"]), espBytes: n(r["espBytes"]), bootBytes: n(r["bootBytes"]),
        rootMinimumBytes: n(r["rootMinimumBytes"]), label: label)
    )
  }

  /// The password: typed at a terminal without echo, or one line on a pipe.
  /// Never an argument, never logged.
  static func readPassword() throws -> Data {
    var line: String?
    if isatty(STDIN_FILENO) != 0 {
      line = getpass("Password: ").map { String(cString: $0) }
    } else {
      line = readLine(strippingNewline: true)
    }
    guard let line, !line.isEmpty else {
      throw OutOfBoxRefusal(message: "No password was given. Nothing was changed.")
    }
    return Data(line.utf8)
  }
}

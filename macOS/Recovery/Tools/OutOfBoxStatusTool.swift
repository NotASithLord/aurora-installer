import Foundation

// `aura oobe-install status` without the app, for disk-image tests
// (tools/whole-disk/oobe-image-test.py): the same reading and planner
// (`OutOfBoxInstall.status`) with stand-in diskutil and bless. The account
// record, which the app reads from the startup container's Data volume, comes
// from a JSON file here ({"uuid": ..., "finalized": bool}, or no file).
//
//   oobe-status-tool --request R --test-tools DIR [--test-account JSON] [--owner-mechanism M]
//
// Prints {"step", "describe"}; exits 2 with {"refused"} on a refusal.

@main struct OutOfBoxStatusTool {
  static func emit(_ value: [String: Any], status: Int32 = 0) -> Never {
    let data = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    FileHandle.standardOutput.write(data + Data("\n".utf8))
    exit(status)
  }

  static func main() {
    var args = Array(CommandLine.arguments.dropFirst())
    func value(_ flag: String) -> String? {
      guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
      let v = args[i + 1]
      args.removeSubrange(i...i + 1)
      return v
    }
    let requestPath = value("--request")
    let dir = value("--test-tools")
    let accountPath = value("--test-account")
    let mechanismName = value("--owner-mechanism")
    guard args.isEmpty, let requestPath, let dir,
      let data = FileManager.default.contents(atPath: requestPath),
      let r = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      let disk = r["disk"] as? String
    else {
      FileHandle.standardError.write(
        Data(
          "usage: oobe-status-tool --request R --test-tools DIR [--test-account JSON] [--owner-mechanism M]\n"
            .utf8))
      exit(64)
    }
    let mechanism = mechanismName.flatMap(OutOfBoxOwnerMechanism.init(rawValue:))
    if mechanismName != nil, mechanism == nil { exit(64) }
    func n(_ v: Any?) -> UInt64 { (v as? NSNumber)?.uint64Value ?? 0 }
    let request = FreshWholeDiskRequest(
      stubBytes: n(r["stubBytes"]), espBytes: n(r["espBytes"]), bootBytes: n(r["bootBytes"]),
      rootMinimumBytes: n(r["rootMinimumBytes"]), label: r["label"] as? String ?? "Aurora")
    var tools = OutOfBoxTools()
    tools.disk.diskutil = dir + "/diskutil"
    tools.bless = dir + "/bless"
    do {
      let (_, _, step) = try OutOfBoxInstall.status(
        disk: disk, request: request, mechanism: mechanism,
        account: { _ in
          guard let accountPath, let data = FileManager.default.contents(atPath: accountPath),
            let a = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let uuid = a["uuid"] as? String
          else { return nil }
          return (uuid.uppercased(), a["finalized"] as? Bool ?? false)
        }, tools: tools)
      emit(["step": OutOfBoxInstall.name(step), "describe": OutOfBoxInstall.describe(step)])
    } catch let refusal as OutOfBoxRefusal {
      emit(["refused": refusal.message], status: 2)
    } catch let refusal as FreshWholeDiskRefusal {
      emit(["refused": refusal.message], status: 2)
    } catch {
      emit(["failed": error.localizedDescription], status: 1)
    }
  }
}

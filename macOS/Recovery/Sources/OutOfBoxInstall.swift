import Foundation

/// Reads everything `OutOfBox.next` decides from, with diskutil and bless
/// only: the disk (`FreshWholeDiskInstall.read`), the APFS users of every
/// Data volume, the startup container's receipt and the startup disk.
/// Only Foundation, so the same reading runs against the stand-in diskutil
/// on disk images (tools/whole-disk/oobe-image-test.py).
struct OutOfBoxTools {
  var disk = FreshWholeDiskTools()
  var bless = "/usr/sbin/bless"
}

/// The startup container's group once it is filled, as the account code
/// names it (`RecoveryAccountTarget`).
struct OutOfBoxStubGroup: Equatable {
  let container: String
  let name: String
  let systemUUID: String
  let dataUUID: String
  let groupUUID: String
  let prebootUUID: String
}

enum OutOfBoxInstall {
  static func failure(_ message: String) -> FreshWholeDiskInstallFailure {
    FreshWholeDiskInstallFailure(message: message)
  }

  /// `diskutil apfs listUsers` for every Data volume on the disk.
  static func users(_ layout: WholeDiskLayout, tools: OutOfBoxTools) throws
    -> [OutOfBoxVolumeUsers]
  {
    try layout.containers.flatMap { c in
      try c.volumes.filter { $0.roles.contains("Data") }.map { v in
        let listing = try FreshWholeDiskInstall.plist(
          FreshWholeDiskInstall.run(tools.disk.diskutil, ["apfs", "listUsers", v.uuid, "-plist"]))
        return OutOfBoxVolumeUsers(
          container: c.uuid, volume: v.uuid, users: try OutOfBox.cryptoUsers(listing))
      }
    }
  }

  /// The filled startup container's System/Data group and its Preboot.
  static func stubGroup(_ plan: FreshWholeDiskPlan, _ layout: WholeDiskLayout)
    -> OutOfBoxStubGroup?
  {
    guard let c = OutOfBox.stubContainer(plan, layout) else { return nil }
    let systems = c.volumes.filter { $0.roles.contains("System") }
    let data = c.volumes.filter { $0.roles.contains("Data") }
    let preboots = c.volumes.filter { $0.roles.contains("Preboot") }
    guard systems.count == 1, data.count == 1, preboots.count == 1,
      let group = systems[0].group, data[0].group == group
    else { return nil }
    return OutOfBoxStubGroup(
      container: c.uuid, name: systems[0].name, systemUUID: systems[0].uuid,
      dataUUID: data[0].uuid, groupUUID: group, prebootUUID: preboots[0].uuid)
  }

  /// `bless --getBoot` names a volume of the startup container's group.
  static func isStartupDisk(_ group: OutOfBoxStubGroup, tools: OutOfBoxTools) throws -> Bool {
    let info = try FreshWholeDiskInstall.plist(
      FreshWholeDiskInstall.run(tools.bless, ["--getBoot", "--plist"]))
    guard let boot = info["Boot Volume"] as? String, !boot.isEmpty else { return false }
    let volume = try FreshWholeDiskInstall.plist(
      FreshWholeDiskInstall.run(tools.disk.diskutil, ["info", "-plist", boot]))
    return (volume["APFSVolumeGroupID"] as? String)?.uppercased() == group.groupUUID
  }

  /// The receipt's `status` (Aurora/Recovery/State/installation.json on the
  /// startup container's System volume): stage 2 leaves `awaiting-owner`,
  /// `aura setup` in the startup container's Recovery leaves `installed`.
  static func receiptStatus(_ group: OutOfBoxStubGroup, tools: OutOfBoxTools) throws -> String? {
    let info = try FreshWholeDiskInstall.plist(
      FreshWholeDiskInstall.run(tools.disk.diskutil, ["info", "-plist", group.systemUUID]))
    guard let mount = info["MountPoint"] as? String, !mount.isEmpty else { return nil }
    let url = URL(fileURLWithPath: mount).appendingPathComponent(
      "Aurora/Recovery/State/installation.json")
    guard let data = FileManager.default.contents(atPath: url.path) else { return nil }
    guard let value = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      let status = value["status"] as? String
    else { throw failure("The startup container’s receipt can’t be read. Nothing was changed.") }
    return status
  }

  /// The recovery account's own record (`RecoveryAccountInstaller.inspect`)
  /// reduced to what the planner needs: its UUID and whether it is
  /// finalized (owner, published to Preboot).
  typealias Account = (uuid: String, finalized: Bool)

  /// One full reading and the step it calls for.
  static func status(
    disk: String, request: FreshWholeDiskRequest, mechanism: OutOfBoxOwnerMechanism?,
    account: (OutOfBoxStubGroup) throws -> Account?, tools: OutOfBoxTools = OutOfBoxTools()
  ) throws -> (plan: FreshWholeDiskPlan, group: OutOfBoxStubGroup?, step: OutOfBoxStep) {
    let layout = try FreshWholeDiskInstall.read(disk, tools: tools.disk)
    let plan = try FreshWholeDisk.plan(layout, request: request)
    let users = try users(layout, tools: tools)
    var records = OutOfBoxRecords()
    let group = stubGroup(plan, layout)
    if let group, try FreshWholeDisk.next(plan, now: layout) == .laidOut {
      let receipt = try receiptStatus(group, tools: tools)
      guard receipt == nil || ["awaiting-owner", "installed"].contains(receipt!) else {
        throw OutOfBoxRefusal(
          message:
            "The startup container’s receipt says “\(receipt!)”, not an out-of-box installation. Nothing was changed."
        )
      }
      records.stubFilled = receipt != nil
      records.enrolled = receipt == "installed"
      // The account and the startup disk only mean something once the
      // startup container is filled; before that its Data volume is empty.
      if records.stubFilled {
        if let a = try account(group) {
          records.accountUUID = a.uuid
          records.prebootListsAccount = a.finalized
        }
        records.startupDisk = try isStartupDisk(group, tools: tools)
      }
    }
    let step = try OutOfBox.next(
      plan, now: layout, users: users, records: records, mechanism: mechanism)
    return (plan, group, step)
  }

  /// What to do for a step, in words, with the command when one runs it.
  static func describe(_ step: OutOfBoxStep) -> String {
    switch step {
    case .disk(.removeMacOS):
      return
        "Delete macOS and lay out the disk: aurora-fresh-install --request REQUEST --journal JOURNAL"
    case .disk(.create(let role, _)):
      return
        "Continue the disk stage (next: the \(role.rawValue) partition): aurora-fresh-install --request REQUEST --journal JOURNAL"
    case .disk(.laidOut):
      return "The disk is laid out."
    case .fillStub:
      return "Fill the startup container (stage 2, not built yet)."
    case .createOwner(let m):
      return
        "Create the Mac’s first owner: aurora-oobe-install owner --owner-mechanism \(m.rawValue) --username NAME (password on standard input)"
    case .awaitOwnership(.startupDisk):
      return
        "Open Startup Disk, select the Aurora startup container, click Restart, then Authorize Users… and authorize the account. Then run status again."
    case .awaitOwnership(.firstToken):
      return
        "The account exists but APFS didn’t make it the volume owner. Run owner again; if it still isn’t, first-token doesn’t work here: save the Installer Log."
    case .publishOwner:
      return
        "Publish the owner to Preboot: aurora-oobe-install owner --username NAME (password on standard input)"
    case .makeStartupDisk:
      return
        "Make the startup container the startup disk: aurora-oobe-install startup-disk --username NAME (password on standard input)"
    case .setupInStubRecovery:
      return
        "Shut down. Hold the power button until Options appears, choose Options, pick the Aurora startup container, and run aura setup there (Stage 1, authorized by the new owner)."
    case .finished:
      return "Aurora is installed."
    }
  }

  static func name(_ step: OutOfBoxStep) -> String {
    switch step {
    case .disk(.removeMacOS): return "removeMacOS"
    case .disk(.create): return "createPartition"
    case .disk(.laidOut): return "laidOut"
    case .fillStub: return "fillStub"
    case .createOwner: return "createOwner"
    case .awaitOwnership: return "awaitOwnership"
    case .publishOwner: return "publishOwner"
    case .makeStartupDisk: return "makeStartupDisk"
    case .setupInStubRecovery: return "setupInStubRecovery"
    case .finished: return "finished"
    }
  }

  /// `bless --setBoot` for the startup container's System volume, authorized
  /// by the owner (proven from booted macOS with a macOS owner on 11-19; with
  /// a first owner made in recoveryOS it is the hardware row's question).
  static func blessArguments(systemDevice: String, username: String) -> [String] {
    ["--setBoot", "--device", "/dev/" + systemDevice, "--user", username, "--stdinpass"]
  }
}

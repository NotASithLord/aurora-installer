import Foundation

// Out-of-box installation, planned on the J473's factory layout (iSC, one
// macOS, System Recovery; 4096-byte sectors), then walked through every stage
// with the APFS users each reading would show.
@main struct Check {
  static let sector: UInt64 = 4096
  static let isc = WholeDiskPartition(
    identifier: "disk0s1", uuid: "A4F8108B-5947-4704-8443-270DA7A387F6", type: "Apple_APFS_ISC",
    offset: 6 * sector, size: 128_000 * sector)
  static let macOSPart = WholeDiskPartition(
    identifier: "disk0s2", uuid: "BC0BE725-522A-482A-A65E-2920C3DCF8D8", type: "Apple_APFS",
    offset: 128_006 * sector, size: 59_840_624 * sector)
  static let sfr = WholeDiskPartition(
    identifier: "disk0s3", uuid: "BDEC1911-82EA-4D1E-BD69-BE51B7920694",
    type: "Apple_APFS_Recovery", offset: 59_968_630 * sector, size: 1_310_709 * sector)
  static let macGroup = "1C4CD44A-0C57-46F1-A834-58808BFF3A68"
  static let macData = macGroup
  static func vol(_ uuid: String, _ name: String, _ role: String?, _ group: String? = nil)
    -> WholeDiskVolume
  {
    WholeDiskVolume(uuid: uuid, name: name, roles: role.map { [$0] } ?? [], group: group)
  }
  static let macOS = WholeDiskContainer(
    uuid: "22222222-2222-4222-8222-222222222222", reference: "disk3", storeUUID: macOSPart.uuid,
    volumes: [
      vol("289201F6-2691-4B71-8CB2-42C376C6986D", "Macintosh HD", "System", macGroup),
      vol(macData, "Data", "Data", macGroup),
      vol("B383A990-6E71-458A-880B-A18AA4CBD078", "Preboot", "Preboot"),
      vol("515CA90E-4695-49FD-A254-4EDA5A16FD34", "Recovery", "Recovery"),
      vol("F19BDFD6-EA36-4F24-A96E-083159C0319B", "Update", "Update"),
      vol("95FEA450-5D7B-480E-B582-09BDC69F8122", "VM", "VM"),
    ])
  static let iscContainer = WholeDiskContainer(
    uuid: "11111111-1111-4111-8111-111111111111", reference: "disk1", storeUUID: isc.uuid,
    volumes: [vol("08393B35-B9B9-4FC3-94C6-3D41B0F3F82C", "iSCPreboot", "Preboot")])
  static let sfrContainer = WholeDiskContainer(
    uuid: "44444444-4444-4444-8444-444444444444", reference: "disk2", storeUUID: sfr.uuid,
    volumes: [vol("BEDC4AAE-2A98-4FD1-A663-55A8C9DD4321", "Recovery", "Recovery")])
  static let request = FreshWholeDiskRequest(
    stubBytes: 5_999_951_872, espBytes: 524_288_000, bootBytes: 2_147_483_648,
    rootMinimumBytes: 34_359_738_368, label: "Aurora")
  static let stubUUID = "55555555-5555-4555-8555-555555555555"
  static let stubGroup = "0E3F2FC4-18DE-42ED-955F-2CF407EB27E2"
  static let stubData = stubGroup
  static let account = "7D1E36D2-3B83-4C55-9E0B-4D1A3C2F6A10"

  static func layout(_ parts: [WholeDiskPartition], _ containers: [WholeDiskContainer])
    -> WholeDiskLayout
  {
    WholeDiskLayout(
      disk: "disk0", diskSize: 251_000_193_024, partitions: parts.sorted { $0.offset < $1.offset },
      containers: containers)
  }
  static var factory: WholeDiskLayout {
    layout([isc, macOSPart, sfr], [iscContainer, macOS, sfrContainer])
  }
  /// The disk once the disk stage is done. `filled`: the startup container
  /// holds its System/Data group (stage 2), else only diskutil's first volume.
  static func laidOut(_ plan: FreshWholeDiskPlan, filled: Bool) -> WholeDiskLayout {
    var parts = [isc, sfr]
    for (i, row) in plan.rows.enumerated() {
      parts.append(
        WholeDiskPartition(
          identifier: "disk0s\(i + 4)",
          uuid: String(format: "00000000-0000-4000-8000-%012d", i + 1),
          type: row.role.type, offset: row.offset, size: row.size))
    }
    let volumes =
      filled
      ? [
        vol("A4514508-89A3-43F3-8DF8-0F6950D2FA3E", "Aurora", "System", stubGroup),
        vol(stubData, "Aurora - Data", "Data", stubGroup),
        vol("C1B3A2D4-1111-4222-8333-444455556666", "Preboot", "Preboot"),
        vol("D1B3A2D4-1111-4222-8333-444455556666", "Recovery", "Recovery"),
      ] : [vol(stubData, "Aurora", nil)]
    let stub = WholeDiskContainer(
      uuid: stubUUID, reference: "disk4", storeUUID: "00000000-0000-4000-8000-000000000001",
      volumes: volumes)
    return layout(parts, [iscContainer, stub, sfrContainer])
  }

  static func user(_ uuid: String, owner: Bool = true) -> OutOfBoxCryptoUser {
    OutOfBoxCryptoUser(uuid: uuid, type: "Local Open Directory User", volumeOwner: owner)
  }

  static var failures = 0
  static func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok {
      failures += 1
      print("FAIL line \(line): \(what)")
    }
  }
  static func refuses(_ what: String, line: Int = #line, _ body: () throws -> Any) {
    do {
      let got = try body()
      check(false, "expected a refusal: \(what), got \(got)", line: line)
    } catch let r as OutOfBoxRefusal {
      check(!r.message.isEmpty, what, line: line)
    } catch let r as FreshWholeDiskRefusal {
      check(!r.message.isEmpty, what, line: line)
    } catch {
      check(false, "\(what): unexpected \(error)", line: line)
    }
  }

  static func main() throws {
    let plan = try FreshWholeDisk.plan(factory, request: request)
    let none = OutOfBoxRecords()
    let macUsers = { (u: [OutOfBoxCryptoUser]) in
      [OutOfBoxVolumeUsers(container: macOS.uuid, volume: macData, users: u)]
    }

    // Stage 1: an out-of-box macOS (no users) is deleted first.
    check(
      try OutOfBox.next(plan, now: factory, users: macUsers([]), records: none, mechanism: nil)
        == .disk(.removeMacOS), "out-of-box macOS: delete it")
    refuses("a macOS whose owner exists (someone set this Mac up)") {
      try OutOfBox.next(
        plan, now: factory, users: macUsers([user(account)]), records: none, mechanism: .firstToken)
    }
    refuses("any APFS user, owner or not") {
      try OutOfBox.next(
        plan, now: factory, users: macUsers([user(account, owner: false)]), records: none,
        mechanism: nil)
    }
    refuses("a recorded account UUID doesn't excuse a user in macOS") {
      var r = none
      r.accountUUID = account
      return try OutOfBox.next(
        plan, now: factory, users: macUsers([user(account)]), records: r, mechanism: nil)
    }
    refuses("macOS's users weren't read") {
      try OutOfBox.next(plan, now: factory, users: [], records: none, mechanism: nil)
    }

    // Disk stage steps pass straight through.
    var afterDelete = factory
    afterDelete = layout([isc, sfr], [iscContainer, sfrContainer])
    check(
      try OutOfBox.next(plan, now: afterDelete, users: [], records: none, mechanism: nil)
        == .disk(.create(.stub, predecessor: "disk0s1")), "after deletion: create the stub")

    // Stage 2: laid out, the startup container is still empty.
    let bare = laidOut(plan, filled: false)
    let bareUsers = [OutOfBoxVolumeUsers(container: stubUUID, volume: stubData, users: [])]
    check(
      try OutOfBox.next(plan, now: bare, users: [], records: none, mechanism: nil) == .fillStub,
      "laid out: fill the startup container (role-less volume needs no read)")
    check(
      try OutOfBox.next(plan, now: bare, users: bareUsers, records: none, mechanism: nil)
        == .fillStub, "laid out: fill the startup container")
    refuses("an account before the stub is filled") {
      var r = none
      r.accountUUID = account
      return try OutOfBox.next(plan, now: bare, users: bareUsers, records: r, mechanism: nil)
    }

    // Stage 3: the first owner.
    let full = laidOut(plan, filled: true)
    let stubUsers = { (u: [OutOfBoxCryptoUser]) in
      [OutOfBoxVolumeUsers(container: stubUUID, volume: stubData, users: u)]
    }
    var r = none
    r.stubFilled = true
    refuses("no mechanism chosen") {
      try OutOfBox.next(plan, now: full, users: stubUsers([]), records: r, mechanism: nil)
    }
    refuses("the filled stub's Data users weren't read") {
      try OutOfBox.next(plan, now: full, users: [], records: r, mechanism: .firstToken)
    }
    for m in OutOfBoxOwnerMechanism.allCases {
      check(
        try OutOfBox.next(plan, now: full, users: stubUsers([]), records: r, mechanism: m)
          == .createOwner(m), "create the owner with \(m.rawValue)")
    }
    refuses("a user nobody recorded appeared in the stub") {
      try OutOfBox.next(
        plan, now: full, users: stubUsers([user(account)]), records: r, mechanism: .firstToken)
    }
    r.accountUUID = account
    check(
      try OutOfBox.next(plan, now: full, users: stubUsers([]), records: r, mechanism: .startupDisk)
        == .awaitOwnership(.startupDisk), "account without a credential: await ownership")
    check(
      try OutOfBox.next(
        plan, now: full, users: stubUsers([user(account, owner: false)]), records: r,
        mechanism: .firstToken) == .awaitOwnership(.firstToken),
      "credential but not the volume owner: await ownership")
    refuses("awaiting ownership with no mechanism") {
      try OutOfBox.next(plan, now: full, users: stubUsers([]), records: r, mechanism: nil)
    }
    refuses("a second user beside the owner") {
      try OutOfBox.next(
        plan, now: full,
        users: stubUsers([
          user(account), user("8D1E36D2-3B83-4C55-9E0B-4D1A3C2F6A10", owner: false),
        ]),
        records: r, mechanism: nil)
    }

    // Stage 4/5: publish, startup disk, setup in the stub's Recovery.
    let owned = stubUsers([user(account)])
    check(
      try OutOfBox.next(plan, now: full, users: owned, records: r, mechanism: nil) == .publishOwner,
      "owner: publish to Preboot (no mechanism needed any more)")
    r.prebootListsAccount = true
    check(
      try OutOfBox.next(plan, now: full, users: owned, records: r, mechanism: nil)
        == .makeStartupDisk, "published: make it the startup disk")
    var bad = r
    bad.enrolled = true
    refuses("enrolled but not the startup disk") {
      try OutOfBox.next(plan, now: full, users: owned, records: bad, mechanism: nil)
    }
    r.startupDisk = true
    check(
      try OutOfBox.next(plan, now: full, users: owned, records: r, mechanism: nil)
        == .setupInStubRecovery, "startup disk: aura setup in the stub's Recovery")
    refuses("the startup disk is set but the owner is gone") {
      try OutOfBox.next(plan, now: full, users: stubUsers([]), records: r, mechanism: .firstToken)
    }
    r.enrolled = true
    check(
      try OutOfBox.next(plan, now: full, users: owned, records: r, mechanism: nil) == .finished,
      "enrolled: finished")

    // diskutil apfs listUsers parsing.
    let listing: [String: Any] = [
      "Users": [
        [
          "APFSCryptoUserUUID": account.lowercased(), "APFSCryptoUserType": "LocalOpenDirectory",
          "VolumeOwner": true,
        ]
      ]
    ]
    check(
      try OutOfBox.cryptoUsers(listing)
        == [OutOfBoxCryptoUser(uuid: account, type: "LocalOpenDirectory", volumeOwner: true)],
      "listUsers parsed, UUID normalized")
    check(try OutOfBox.cryptoUsers([:]).isEmpty, "a volume with no users lists none")
    refuses("a user without a UUID") {
      try OutOfBox.cryptoUsers(["Users": [["VolumeOwner": true]]])
    }
    refuses("a malformed Users value") { try OutOfBox.cryptoUsers(["Users": "x"]) }
    check(OutOfBox.consequences().contains("first owner"), "consequences name the owner")

    if failures > 0 {
      print("out-of-box check: \(failures) FAILED")
      exit(1)
    }
    print("out-of-box check: PASS")
  }
}

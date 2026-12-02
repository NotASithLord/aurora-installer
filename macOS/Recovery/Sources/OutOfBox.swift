import Foundation

/// Out-of-box installation: Aurora on a Mac that nobody has set up (a new Mac,
/// or one just restored in DFU mode), from recoveryOS, with no macOS user ever
/// created and no macOS ever started.
///
///   1. In recoveryOS (System Recovery), delete the only macOS and lay out
///      [iSC][startup container][EFI][Boot][Root][System Recovery]
///      (`FreshWholeDisk`, the disk stage).
///   2. Fill the startup container (volumes, boot files, Aurora Recovery).
///   3. Create the Mac's first owner in the startup container's own group.
///   4. Publish that owner to the group's Preboot and make the startup
///      container the startup disk as that owner.
///   5. Shut down; hold the power button; in the startup container's own
///      Recovery, `aura setup` authorizes Stage 1 as that owner.
///
/// This file is the pure part. From one reading of the disk, of every Data
/// volume's APFS users and of the installation's own records, it decides
/// whether this Mac is out of box at all and which single step comes next.
/// It runs no commands (`Tests/OutOfBoxCheck.swift`).
///
/// The rule that keeps it safe: an out-of-box Mac has no owner anywhere. If any
/// APFS volume on the disk has a crypto user (other than the account this
/// installation recorded, in its own startup container), the Mac has been set
/// up, and this path refuses before anything is deleted. Such a Mac uses the
/// normal installer and then Remove macOS, where the existing owner consents.

/// One APFS crypto user, as `diskutil apfs listUsers <volume> -plist` lists it.
struct OutOfBoxCryptoUser: Equatable {
  let uuid: String
  let type: String
  let volumeOwner: Bool
}

/// The crypto users of one Data volume.
struct OutOfBoxVolumeUsers: Equatable {
  /// The APFS container's UUID and the Data volume's UUID.
  let container: String
  let volume: String
  let users: [OutOfBoxCryptoUser]
}

/// How the first owner gets its APFS credential. None is proven on a Mac
/// with no owner yet (traces/installer/20261202-oobe-install/README.md §4);
/// the installer runs only the one the person names.
enum OutOfBoxOwnerMechanism: String, CaseIterable, Equatable {
  /// Create the account without `;DisabledTags;SecureToken`, so the first
  /// password on a volume with no token holders brings the first token.
  case firstToken = "first-token"
  /// Create the account as today, then Apple's Startup Disk "Authorize
  /// Users…" hands it ownership (with no owner to ask, Apple's empty-password
  /// handoff).
  case startupDisk = "startup-disk"
}

/// What this installation itself has recorded so far.
struct OutOfBoxRecords: Equatable {
  /// Stage 2 finished: the startup container holds its boot files, Recovery
  /// and InstallData (its receipt is `awaiting-owner` or later).
  var stubFilled = false
  /// The account record's GeneratedUID once the account exists.
  var accountUUID: String?
  /// The group's Preboot lists that account as an administrator
  /// (AdminUserRecoveryInfo.plist).
  var prebootListsAccount = false
  /// `bless --getBoot` names the startup container's System volume.
  var startupDisk = false
  /// Stage 1 is enrolled (the startup container's receipt is `installed`).
  var enrolled = false
}

enum OutOfBoxStep: Equatable {
  /// The disk stage's next step (`aurora-fresh-install`).
  case disk(FreshWholeDiskStep)
  /// Fill the startup container.
  case fillStub
  /// Create the first owner's account with this mechanism.
  case createOwner(OutOfBoxOwnerMechanism)
  /// The account exists but APFS doesn't list it as the volume owner yet.
  case awaitOwnership(OutOfBoxOwnerMechanism)
  /// Publish the owner to Preboot (`diskutil apfs updatePreboot`).
  case publishOwner
  /// Make the startup container the startup disk as the owner.
  case makeStartupDisk
  /// Shut down, then hold the power button and run `aura setup` in the
  /// startup container's own Recovery.
  case setupInStubRecovery
  case finished
}

struct OutOfBoxRefusal: Error, LocalizedError, Equatable {
  let message: String
  var errorDescription: String? { message }
}

enum OutOfBox {
  static func refuse(_ message: String) -> OutOfBoxRefusal { OutOfBoxRefusal(message: message) }

  /// Reads `diskutil apfs listUsers <volume> -plist`. Every entry must carry
  /// a well-formed UUID; anything unreadable refuses, never "no users".
  static func cryptoUsers(_ listing: [String: Any]) throws -> [OutOfBoxCryptoUser] {
    guard let users = listing["Users"] as? [[String: Any]], users.count <= 64 else {
      if listing["Users"] == nil { return [] }
      throw refuse("diskutil’s list of APFS users couldn’t be read. Nothing was changed.")
    }
    return try users.map {
      guard let raw = $0["APFSCryptoUserUUID"] as? String,
        let uuid = UUID(uuidString: raw)
      else { throw refuse("diskutil listed an APFS user without a UUID. Nothing was changed.") }
      return OutOfBoxCryptoUser(
        uuid: uuid.uuidString, type: $0["APFSCryptoUserType"] as? String ?? "",
        volumeOwner: $0["VolumeOwner"] as? Bool ?? false)
    }
  }

  /// The startup container's APFS container, once the disk stage made it.
  static func stubContainer(_ plan: FreshWholeDiskPlan, _ layout: WholeDiskLayout)
    -> WholeDiskContainer?
  {
    let parts = layout.partitions.sorted { $0.offset < $1.offset }
    guard let row = plan.rows.first, row.role == .stub,
      let part = parts.first(where: { $0.offset == row.offset && $0.size == row.size })
    else { return nil }
    return layout.containers.first { $0.storeUUID == part.uuid }
  }

  /// The single step this reading calls for. `mechanism` is nil until the
  /// person names one; owner steps then refuse.
  static func next(
    _ plan: FreshWholeDiskPlan, now layout: WholeDiskLayout, users: [OutOfBoxVolumeUsers],
    records: OutOfBoxRecords, mechanism: OutOfBoxOwnerMechanism?
  ) throws -> OutOfBoxStep {
    // Every Data volume on the disk must have been read.
    let dataVolumes = layout.containers.flatMap { c in
      c.volumes.filter { $0.roles.contains("Data") }.map { (c.uuid, $0.uuid) }
    }
    for (container, volume) in dataVolumes {
      guard users.contains(where: { $0.container == container && $0.volume == volume }) else {
        throw refuse(
          "The APFS users of volume \(volume) weren’t read, so whether this Mac has an owner is unknown. Nothing was changed."
        )
      }
    }
    let stub = stubContainer(plan, layout)
    let disk = try FreshWholeDisk.next(plan, now: layout)
    // Out of box: nobody owns anything, except the account this
    // installation recorded, in its own startup container, once laid out.
    for entry in users {
      for user in entry.users {
        let ours =
          disk == .laidOut && entry.container == stub?.uuid && user.uuid == records.accountUUID
        guard ours else {
          throw refuse(
            "This Mac has been set up: volume \(entry.volume) has an APFS user (\(user.type.isEmpty ? user.uuid : user.type)). Out-of-box installation is only for a Mac nobody has set up. Use the normal installer, then Remove macOS. Nothing was changed."
          )
        }
      }
    }
    guard disk == .laidOut else { return .disk(disk) }
    guard let stub else {
      throw refuse(
        "The startup container isn’t listed as an APFS container. Nothing more was changed.")
    }
    guard records.stubFilled else {
      guard !records.startupDisk, !records.enrolled, records.accountUUID == nil else {
        throw refuse("This installation’s records don’t match its disk. Nothing more was changed.")
      }
      return .fillStub
    }
    let systems = stub.volumes.filter { $0.roles.contains("System") }
    let data = stub.volumes.filter { $0.roles.contains("Data") }
    guard systems.count == 1, data.count == 1, let group = systems[0].group,
      data[0].group == group
    else {
      throw refuse(
        "The startup container doesn’t hold exactly one System and Data group. Nothing more was changed."
      )
    }
    let stubUsers =
      users.first { $0.container == stub.uuid && $0.volume == data[0].uuid }?.users ?? []
    guard let account = records.accountUUID else {
      guard stubUsers.isEmpty, !records.prebootListsAccount, !records.startupDisk,
        !records.enrolled
      else {
        throw refuse("This installation’s records don’t match its disk. Nothing more was changed.")
      }
      guard let mechanism else {
        throw refuse(
          "Creating this Mac’s first owner needs a chosen mechanism (\(OutOfBoxOwnerMechanism.allCases.map(\.rawValue).joined(separator: " or "))). None is proven on a Mac yet. Nothing more was changed."
        )
      }
      return .createOwner(mechanism)
    }
    guard let entry = stubUsers.first(where: { $0.uuid == account }), entry.volumeOwner else {
      guard !records.startupDisk, !records.enrolled else {
        throw refuse(
          "The startup disk is set but its owner is gone. Nothing more was changed; save the Installer Log."
        )
      }
      guard let mechanism else {
        throw refuse(
          "The first owner’s account exists but isn’t the volume owner yet, and no mechanism was chosen. Nothing more was changed."
        )
      }
      return .awaitOwnership(mechanism)
    }
    guard stubUsers.count == 1 else {
      throw refuse("The startup container has more than one APFS user. Nothing more was changed.")
    }
    guard records.prebootListsAccount else { return .publishOwner }
    guard records.startupDisk else {
      guard !records.enrolled else {
        throw refuse(
          "Stage 1 is enrolled but the startup container isn’t the startup disk. Nothing more was changed."
        )
      }
      return .makeStartupDisk
    }
    return records.enrolled ? .finished : .setupInStubRecovery
  }

  /// What the person is told before the first step. Deleting macOS is the
  /// destructive part; creating the owner decides who controls the Mac.
  static func consequences() -> String {
    """
    Out-of-box installation deletes this Mac's macOS and everything in it, then installs Aurora on the whole disk. No macOS user is created and macOS never starts. \
    The account you create becomes this Mac's first owner: only its password can change the Mac's startup security from then on, including going back to macOS. \
    Keep the password safe. Without it the only way back is a DFU restore from another computer.
    """
  }
}

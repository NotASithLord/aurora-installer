#if os(macOS)
  import AuroraFirmware
  import Foundation

  /// What became of this Mac's lsm2 parameter fill (`NativeLSM2Fill`) in an
  /// installation: the helper records it while it collects the speaker
  /// tuning, and the installation job's status carries it to the app, which
  /// tells the owner when the built-in speakers stay muted on Linux for want
  /// of it. A job without one (an older helper, or a Mac whose speaker
  /// tuning was not collected at all) tells nothing.
  public enum SpeakerFillStatus: String, Codable, Equatable, Sendable {
    /// The fill was read back and is in the speaker tuning bundle.
    case collected
    /// No lsm2 preset of this Mac is short: there is nothing to fill.
    case notNeeded = "not_needed"
    /// A preset is short, but this Mac's AudioDSP component is not the
    /// pinned restore image's, so its lsm2 unit was never hosted.
    case componentMismatch = "component_mismatch"
    /// A preset is short, but the readback failed or was refused.
    case readbackFailed = "readback_failed"

    /// The short lsm2 presets stay muted on Linux until the owner collects
    /// the fill on macOS.
    public var leavesSpeakersMuted: Bool {
      switch self {
      case .collected, .notNeeded: false
      case .componentMismatch, .readbackFailed: true
      }
    }

    /// The status of `NativeLSM2Fill.collect`'s outcome: its fill, nil
    /// when nothing is short, or the error it threw.
    static func of(_ outcome: Result<Data?, any Error>) -> SpeakerFillStatus {
      switch outcome {
      case .success(let fill): fill == nil ? .notNeeded : .collected
      case .failure(let error as NativeLSM2Fill.Failure)
      where error == NativeLSM2Fill.Failure.componentMismatch:
        .componentMismatch
      case .failure: .readbackFailed
      }
    }
  }

  /// The speaker fill status of the engine run in progress, in the helper
  /// process. The helper runs one installation job at a time: it resets the
  /// record before a run and takes it after.
  final class SpeakerFillRecord: @unchecked Sendable {
    static let process = SpeakerFillRecord()
    private let lock = NSLock()
    private var status: SpeakerFillStatus?

    func reset() { lock.withLock { status = nil } }
    func record(_ value: SpeakerFillStatus) { lock.withLock { status = value } }
    func take() -> SpeakerFillStatus? {
      lock.withLock {
        defer { status = nil }
        return status
      }
    }
  }

  /// What the app can tell before installing: whether this Mac's AudioDSP
  /// component already differs from the one the pinned restore image for
  /// its board names, in which case a short lsm2 preset cannot be filled.
  /// Whether this Mac has a short preset is only known once its tuning is
  /// collected, so this is a caution, never a refusal.
  public enum SpeakerFillPreflight {
    /// True only when both digests are known and differ.
    static func componentDiffers(pinned: String?, installed: () throws -> String) -> Bool {
      guard let pinned, NativeLSM2Fill.validDigest(pinned),
        let installed = try? installed(), NativeLSM2Fill.validDigest(installed)
      else { return false }
      return installed != pinned
    }

    /// This Mac, read without privileges: its board and acoustic ID from
    /// the device tree, the compiled-in pin's component digest for them,
    /// and the installed component's SHA-256. False when any is unknown.
    public static func componentDiffersOnThisMac() -> Bool {
      guard let device = try? NativeMachineUnitInputs.audio(), let board = device.board,
        let source = try? SpeakerTuningRestoreImages.source(
          board: board, acousticID: device.acousticID)
      else { return false }
      return componentDiffers(
        pinned: source.componentSHA256, installed: { try NativeLSM2Fill.componentDigest() })
    }
  }
#endif

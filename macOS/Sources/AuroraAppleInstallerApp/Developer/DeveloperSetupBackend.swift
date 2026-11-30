import AuroraAppleInstallerTrustCore
import AuroraInstallerUXCore
import Foundation

/// How a Developer mode stub boots, as the Developer setup screen offers it
/// (Ryan 12-01 23:58).
enum DeveloperBootMode: String, CaseIterable, Identifiable, Sendable {
  /// Aura Stage 1 only: it waits in the Aura proxy for a host.
  case proxyOnly
  /// Aura Stage 1 and Stage 2: the host chainloads its own build.
  case chainload
  /// A regular distribution install, plus aura's `aura-proxy` marker so the
  /// developer can drop into the proxy at any boot.
  case install

  var id: String { rawValue }

  var title: String {
    switch self {
    case .proxyOnly: "Proxy only (Stage 1)"
    case .chainload: "Chainload (+ Stage 2)"
    case .install: "Install"
    }
  }

  var help: String {
    switch self {
    case .proxyOnly: "Stage 1 only. Boots into the Aura proxy and waits for a host."
    case .chainload: "Stage 1 + Stage 2. Chainloads your own build from the host."
    case .install:
      "A regular install, plus the aura-proxy marker so you can drop into the proxy any time."
    }
  }

  /// The page's primary action.
  var primaryAction: String {
    switch self {
    case .proxyOnly: "Set Up Proxy Stub"
    case .chainload: "Set Up Chainload Stub"
    case .install: "Choose a Distribution"
    }
  }

  /// The `aurora-installer` arguments that ask for the same setup.
  var commandLineFlags: String {
    switch self {
    case .proxyOnly: "--proxy"
    case .chainload: "--chainload"
    case .install: "--install --proxy-marker"
    }
  }

  /// Whether the task goes on to the distribution chooser.
  var choosesDistribution: Bool { self == .install }

  /// The step bar for this task.
  var stepBar: [StepBarItem] {
    switch self {
    case .proxyOnly, .chainload:
      [
        StepBarItem(title: PlainLanguage.developerStepSetUp, steps: [.choose]),
        StepBarItem(title: PlainLanguage.developerStepInstall, steps: [.review, .install]),
        StepBarItem(title: PlainLanguage.developerStepFinish, steps: [.restart, .done]),
      ]
    case .install:
      [
        StepBarItem(title: PlainLanguage.developerStepSetUp, steps: [.choose]),
        StepBarItem(title: "Space", steps: [.space]),
        StepBarItem(title: PlainLanguage.developerStepInstall, steps: [.review, .install]),
        StepBarItem(title: PlainLanguage.developerStepFinish, steps: [.restart, .done]),
      ]
    }
  }
}

/// aura's own name for the marker: an `aura-proxy` file at the root of the
/// ESP Aura Stage 1 boots from (or `aura-proxy` in the boot arguments) makes
/// Stage 1 wait up to 15 s for a host (aura docs/boot-options.md). The
/// installer does not write it yet.
enum AuraProxyMarker {
  static let fileName = "aura-proxy"
}

/// One row of the stub selector: a channel's qualified default, or Custom.
struct DeveloperStubOption: Identifiable, Hashable, Sendable {
  /// The version or build asked for; empty for Custom, which takes the free
  /// field's text.
  let request: String
  /// What the row says after the version: "Qualified Default", "Edge".
  let note: String
  /// Whether this is the Mac's default stub (no override at all).
  let isDefault: Bool

  var id: String { isCustom ? "custom" : request + " " + note }
  var isCustom: Bool { request.isEmpty }
  var title: String {
    if isCustom { return PlainLanguage.developerStubCustom }
    return note.isEmpty ? request : "\(request) (\(note))"
  }

  static let custom = DeveloperStubOption(request: "", note: "", isDefault: false)
}

/// What Developer setup asks for.
struct DeveloperSetupRequest: Equatable, Sendable {
  var stub: DeveloperStubOption
  /// The free field's text, used when `stub` is Custom.
  var customStub: String
  var mode: DeveloperBootMode
  var stubName: String
  var stubSize: String

  /// The version or build the engine is asked for, or nil for the default.
  var requestedStub: String? {
    if stub.isCustom {
      let typed = customStub.trimmingCharacters(in: .whitespaces)
      return typed.isEmpty ? nil : typed
    }
    return stub.isDefault ? nil : stub.request
  }

  /// "aurora-installer …": the command line that asks for the same.
  var commandLine: String {
    var parts = [String]()
    if let requestedStub { parts.append("--stub-version \(requestedStub)") }
    parts.append(mode.commandLineFlags)
    return parts.joined(separator: " ")
  }
}

/// The seam between the Developer setup screen and the stub backend
/// (INSTALLER-ALPHA27 owns the backend: `DeveloperMode`, `NativeStubOverride`
/// and the stub policy). The screen only reads what a backend can do and
/// hands it the request; it never touches stub, policy, disk or boot logic.
@MainActor
protocol DeveloperSetupBackend {
  /// The selector's rows: this Mac's qualified default per channel, then
  /// Custom (Ryan 23:57).
  var stubOptions: [DeveloperStubOption] { get }
  func supports(_ mode: DeveloperBootMode) -> Bool
  /// Whether the stub's Startup Options name and size can be set.
  var setsStubLayout: Bool { get }
  /// Records the request for the next plan.
  func apply(_ request: DeveloperSetupRequest)
}

/// The playground and previews: every mode and field, nothing applied.
struct SimulatedDeveloperSetup: DeveloperSetupBackend {
  var stubOptions: [DeveloperStubOption] = [
    DeveloperStubOption(
      request: "13.5", note: PlainLanguage.developerStubQualifiedNote, isDefault: true),
    DeveloperStubOption(request: "27.2", note: "Edge", isDefault: false),
    .custom,
  ]
  func supports(_ mode: DeveloperBootMode) -> Bool { true }
  var setsStubLayout: Bool { true }
  func apply(_ request: DeveloperSetupRequest) {}
}

/// The live app: only what the backend does today, the macOS stub override
/// (`DeveloperMode.stubOverride`, the same request `--stub-version` makes)
/// before a regular install. Proxy-only and chainload stubs, the stub's name
/// and size and the `aura-proxy` marker wait for the backend.
struct LiveDeveloperSetup: DeveloperSetupBackend {
  var stubOptions: [DeveloperStubOption] {
    // Per-channel qualified defaults need the backend's channel list; today
    // the default is the policy's pick for this Mac.
    [
      DeveloperStubOption(request: PlainLanguage.developerStubDefault, note: "", isDefault: true),
      .custom,
    ]
  }
  func supports(_ mode: DeveloperBootMode) -> Bool { mode == .install }
  var setsStubLayout: Bool { false }
  func apply(_ request: DeveloperSetupRequest) {
    DeveloperMode.shared.stubOverride = request.requestedStub.map {
      // A version or a build: the engine resolves either, as for
      // `--stub-version`.
      StubOverrideChoice(version: $0, build: "")
    }
  }
}

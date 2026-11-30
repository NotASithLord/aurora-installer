import AuroraAppleInstallerTrustCore
import AuroraInstallerUXCore
import SwiftUI

/// Ready to install: the summary card (what, how much space, what macOS
/// keeps, each with Change where it can change) with the install options in
/// fixed rows under "Customise your install", and what happens next beside
/// it. Nothing on it expands or changes its size.
struct ReadyToInstallView<Acknowledgement: View>: View {
  let plan: PlanDisplay
  let target: DistributionDescriptor
  let selection: AuroraInstallationSelection
  let allocationBytes: UInt64
  /// Nil hides the Encryption row (a build or plan without the option).
  let encryption: Binding<Bool>?
  let encryptionEnabled: Bool
  /// Developer mode adds the fixed Startup security row: only its installs
  /// permit the host proxy. Not a choice here, so it has no toggle.
  var developerMode = false
  var onChangeSystem: (() -> Void)?
  var onChangeSpace: (() -> Void)?
  @ViewBuilder var acknowledgement: () -> Acknowledgement
  @Environment(\.installerFlavour) private var flavour

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: Space.l) {
        summary.frame(minWidth: 340)
        nextSteps.frame(minWidth: 300)
      }
      VStack(alignment: .leading, spacing: Space.l) {
        summary
        nextSteps
      }
    }
  }

  private var summary: some View {
    InstallerCard(padding: 0) {
      VStack(alignment: .leading, spacing: 0) {
        row(change: onChangeSystem) {
          HStack(spacing: Space.m) {
            TargetLogo(target: target, size: 30)
            VStack(alignment: .leading, spacing: Space.xxs) {
              Text(target.shortTitle).font(Font.body.weight(.semibold))
              if target.supportsDesktop, let desktop = selection.effectiveDesktop {
                Text("\(desktop.title) desktop").font(InstallerTheme.caption)
                  .foregroundStyle(flavour.palette.secondaryText.color)
              }
            }
          }
        }
        Divider()
        row(change: onChangeSpace) {
          labelled(
            "Space", value: "\(PlainLanguage.bytes(allocationBytes)) for \(target.shortTitle)")
        }
        Divider()
        row(change: nil) {
          labelled("macOS keeps", value: PlainLanguage.bytes(plan.macOSBytes(for: allocationBytes)))
        }
        Divider()
        if Self.showsStartupSecurity(developerMode: developerMode) {
          startupSecurity
          Divider()
        }
        VStack(alignment: .leading, spacing: Space.s) {
          SectionLabel(text: "Customise your install", accent: true)
          if let encryption {
            OptionToggleRow(
              title: "Encrypt \(target.shortTitle)",
              detail: encryption.wrappedValue ? "On" : "Off",
              isOn: encryption
            )
            .disabled(!encryptionEnabled)
          }
        }
        .padding(Space.l)
      }
    }
    .foregroundStyle(flavour.palette.text.color)
  }

  /// Whether the summary carries the Startup security row.
  static func showsStartupSecurity(developerMode: Bool) -> Bool { developerMode }

  /// Developer mode's startup policy, in the developer colour.
  private var startupSecurity: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
      Image(systemName: "hammer.fill").imageScale(.small)
        .foregroundStyle(flavour.palette.developer.color).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Space.xxs) {
        Text(PlainLanguage.developerStartupSecurityTitle).font(InstallerTheme.caption)
          .foregroundStyle(flavour.palette.secondaryText.color)
        Text(PlainLanguage.developerStartupSecurityValue).font(Font.body.weight(.semibold))
          .fixedSize(horizontal: false, vertical: true)
        Text(PlainLanguage.developerStartupSecurityCaption).font(InstallerTheme.caption)
          .foregroundStyle(flavour.palette.secondaryText.color)
      }
      Spacer(minLength: Space.m)
    }
    .padding(.horizontal, Space.l).padding(.vertical, Space.m)
    // Primary-colour text: orange text fails contrast in the light appearance.
    .background(flavour.palette.developer.color.opacity(0.08))
    .accessibilityElement(children: .combine)
  }

  private func row<Content: View>(
    change: (() -> Void)?, @ViewBuilder _ content: () -> Content
  ) -> some View {
    HStack {
      content()
      Spacer(minLength: Space.m)
      if let change {
        Button("Change", action: change).buttonStyle(InstallerLinkButtonStyle())
      }
    }
    .padding(.horizontal, Space.l).padding(.vertical, Space.m)
  }

  private func labelled(_ title: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: Space.xxs) {
      Text(title).font(InstallerTheme.caption)
        .foregroundStyle(flavour.palette.secondaryText.color)
      Text(value).font(Font.body.weight(.semibold)).monospacedDigit()
    }
    .accessibilityElement(children: .combine)
  }

  private var nextSteps: some View {
    InstallerCard {
      VStack(alignment: .leading, spacing: Space.m) {
        Text("What happens next").font(Font.callout.weight(.semibold))
        numbered(1, "We download and copy \(target.shortTitle). Keep your Mac plugged in.")
        numbered(2, "You restart once, holding the power button, to finish.")
        numbered(
          3, "\(target.shortTitle) starts. macOS is one click away in Startup Options.")
        Text("You’ll need your Mac login password once, to approve the startup change.")
          .font(InstallerTheme.caption)
          .foregroundStyle(flavour.palette.noticeText.color)
          .padding(Space.m)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
              .fill(flavour.palette.noticeSurface.color)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
              .strokeBorder(flavour.palette.noticeBorder.color)
          )
        acknowledgement()
      }
      .foregroundStyle(flavour.palette.text.color)
    }
  }

  private func numbered(_ number: Int, _ text: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.m) {
      Text("\(number)")
        .font(Font.caption.weight(.bold))
        .foregroundStyle(flavour.palette.accent.color)
        .frame(width: 22, height: 22)
        .background(Circle().fill(flavour.palette.raised.color))
      Text(text).font(InstallerTheme.detail)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

/// The Startup security statement as one line, for a flavour without Ready
/// to install: its Space screen shows it while Developer mode is on.
struct DeveloperStartupSecurityLine: View {
  @Environment(\.installerFlavour) private var flavour

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
      Image(systemName: "hammer.fill").imageScale(.small)
        .foregroundStyle(flavour.palette.developer.color).accessibilityHidden(true)
      Text(PlainLanguage.developerStartupSecurityLine).font(InstallerTheme.caption)
        .foregroundStyle(flavour.palette.text.color)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

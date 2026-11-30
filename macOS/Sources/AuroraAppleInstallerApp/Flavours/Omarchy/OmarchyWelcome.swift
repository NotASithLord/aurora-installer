import AuroraAppleInstallerTrustCore
import SwiftUI

/// The Omarchy flavour's first screen (mockup OmarchyWelcome), in place of
/// the chooser: the pixel wordmark, "On your Mac.", the pitch, two facts,
/// and a small terminal card. The page template around it draws the
/// masthead, the step bar, the credit footer and Install Omarchy.
struct OmarchyWelcome: View {
  let target: any InstallTarget
  @Environment(\.installerFlavour) private var flavour

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center, spacing: Space.xl) {
        copy.frame(maxWidth: .infinity, alignment: .leading)
        terminal.frame(width: 320)
      }
      copy.frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var copy: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      OmarchyWordmark()
        .frame(maxWidth: 360, alignment: .leading)
        .accessibilityLabel(target.displayName)
      Text("On your Mac.")
        .font(Font.largeTitle.weight(.bold))
        .foregroundStyle(flavour.palette.text.color)
        .accessibilityAddTraits(.isHeader)
        .padding(.top, Space.l)
      Text(Self.pitch(for: target))
        .font(InstallerTheme.body)
        .foregroundStyle(flavour.palette.secondaryText.color)
        .fixedSize(horizontal: false, vertical: true)
      VStack(alignment: .leading, spacing: Space.s) {
        fact("macOS stays as it is")
        fact("One restart to finish")
      }
      .padding(.top, Space.xs)
    }
  }

  /// The target's pitch, then where it lives.
  static func pitch(for target: any InstallTarget) -> String {
    [target.pitch, "It lives next to macOS, and you pick which one to start."]
      .compactMap { $0 }.joined(separator: " ")
  }

  private func fact(_ text: String) -> some View {
    HStack(spacing: Space.s) {
      Rectangle().fill(flavour.palette.accent.color).frame(width: 8, height: 8)
        .accessibilityHidden(true)
      Text(text).font(InstallerTheme.body).foregroundStyle(flavour.palette.text.color)
    }
  }

  /// "~ omarchy / arch · hyprland / theme: osaka jade / > ready when you are_",
  /// decoration only.
  private var terminal: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      Text("~ omarchy").foregroundStyle(flavour.palette.accent.color)
      Text("arch · hyprland").foregroundStyle(flavour.palette.secondaryText.color)
      Text("theme: osaka jade").foregroundStyle(flavour.palette.secondaryText.color)
      Text("> ready when you are_").foregroundStyle(flavour.palette.text.color)
        .padding(.top, Space.s)
      HStack(spacing: Space.xs) {
        Rectangle().fill(flavour.palette.accent.color)
        Rectangle().fill(flavour.palette.raised.color)
        Rectangle().fill(flavour.palette.raised.color)
      }
      .frame(width: 96, height: 8)
      .padding(.top, Space.l)
    }
    .font(.system(.callout, design: .monospaced))
    .padding(Space.l)
    .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
    .background(
      flavour.palette.surface.color, in: RoundedRectangle(cornerRadius: InstallerTheme.cardRadius)
    )
    .overlay {
      RoundedRectangle(cornerRadius: InstallerTheme.cardRadius)
        .strokeBorder(flavour.palette.border.color)
    }
    .accessibilityHidden(true)
  }
}

#Preview("Omarchy welcome") {
  OmarchyWelcome(target: DistributionDescriptor.omarchy)
    .padding(40)
    .frame(width: 840, height: 480)
    .environment(\.installerFlavour, .omarchy)
}

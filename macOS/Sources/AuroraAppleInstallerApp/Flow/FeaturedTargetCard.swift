import AuroraAppleInstallerTrustCore
import SwiftUI

/// The chooser's hero: the flavour's featured target, already selected. Its
/// logo, name and Recommended tag, its pitch, the flavour's note, and a
/// picture of its desktop at the right when the window is wide enough.
struct FeaturedTargetCard: View {
  let target: DistributionDescriptor
  var note: String?
  @Environment(\.installerFlavour) private var flavour

  var body: some View {
    InstallerCard(padding: 0, radius: 16) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 0) {
          text.padding(Space.xl + Space.xs).frame(minWidth: 340, maxWidth: .infinity)
          picture.frame(width: 360)
        }
        text.padding(Space.xl)
      }
    }
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(flavour.palette.accent.color.opacity(0.55), lineWidth: 1.5)
    )
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(target.shortTitle), recommended")
    .accessibilityAddTraits(.isSelected)
  }

  private var text: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      HStack(spacing: Space.m) {
        TargetLogo(target: target, size: 40)
        Text(target.shortTitle)
          .font(Font.title.weight(.bold))
          .foregroundStyle(flavour.palette.text.color)
        RecommendedTag()
      }
      if let pitch = target.pitch {
        Text(pitch)
          .font(InstallerTheme.body)
          .foregroundStyle(flavour.palette.secondaryText.color)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let note {
        Text(note)
          .font(InstallerTheme.caption)
          .foregroundStyle(flavour.palette.tertiaryText.color)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var picture: some View {
    if let desktop = target.desktops.first {
      DesktopPreview(desktop: desktop)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(Space.xl)
        .frame(maxHeight: .infinity)
        .background(
          LinearGradient(
            colors: flavour.palette.gradientColors.map { $0.opacity(0.18) },
            startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .accessibilityHidden(true)
    }
  }
}

/// "Recommended" in the accent colour.
struct RecommendedTag: View {
  @Environment(\.installerFlavour) private var flavour

  var body: some View {
    Text("RECOMMENDED")
      .font(Font.caption2.weight(.heavy))
      .tracking(0.6)
      .foregroundStyle(flavour.palette.onAccent.color)
      .padding(.horizontal, Space.s).padding(.vertical, 3)
      .background(
        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(flavour.palette.accent.color)
      )
      .accessibilityLabel("Recommended")
  }
}

/// A small capsule button: an "Also available" entry.
struct InstallerChipButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    InstallerChipBody(configuration: configuration)
  }
}

private struct InstallerChipBody: View {
  let configuration: ButtonStyleConfiguration
  @Environment(\.installerFlavour) private var flavour
  @State private var hovered = false

  var body: some View {
    configuration.label
      .font(InstallerTheme.caption)
      .foregroundStyle(flavour.palette.secondaryText.color)
      .padding(.horizontal, Space.s + Space.xxs).padding(.vertical, Space.xs)
      .background(
        Capsule().fill(hovered ? flavour.palette.raised.color : flavour.palette.surface.color)
      )
      .overlay(Capsule().strokeBorder(flavour.palette.strongBorder.color))
      .opacity(configuration.isPressed ? 0.7 : 1)
      .contentShape(Capsule())
      .contentShape(.focusEffect, Capsule())
      .onHover { hovered = $0 }
  }
}

#Preview("Featured card") {
  FeaturedTargetCard(target: .omarchy, note: "Our flagship, tuned for Apple silicon.")
    .padding(40)
    .frame(width: 900)
    .background(InstallerTheme.window)
}

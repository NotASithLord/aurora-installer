import AuroraAppleInstallerTrustCore
import SwiftUI

/// The Omarchy flavour's first screen (mockup OmarchyWelcome), in place of
/// the chooser: the pixel wordmark, "On your Mac.", the pitch, two facts,
/// and a small terminal card. The page template around it draws the
/// masthead, the step bar, the credit footer and Install Omarchy.
///
/// Two columns at every window size, as the mockup lays it out: the copy at
/// the left, the terminal card at the right. The column is at least 720
/// points wide, which leaves the copy about 390.
struct OmarchyWelcome: View {
  let target: any InstallTarget
  @Environment(\.installerFlavour) private var flavour
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  static let terminalWidth: CGFloat = 300
  static let terminalHeight: CGFloat = 220
  /// The wordmark's width in the mockup (405 by 95 for 81 by 19 cells).
  static let wordmarkWidth: CGFloat = 360

  var body: some View {
    HStack(alignment: .center, spacing: Space.xl) {
      copy.frame(maxWidth: .infinity, alignment: .leading)
      terminal.frame(width: Self.terminalWidth)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var copy: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      OmarchyWordmark()
        .frame(maxWidth: Self.wordmarkWidth, alignment: .leading)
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
      HStack(spacing: 0) {
        Text("> ready when you are").foregroundStyle(flavour.palette.text.color)
        BlinkingCursor(animated: !reduceMotion)
          .foregroundStyle(flavour.palette.accent.color)
      }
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
    .frame(maxWidth: .infinity, minHeight: Self.terminalHeight, alignment: .topLeading)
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

/// The terminal card's "_", blinking every 1.1 s as in the mockup; still
/// with Reduce Motion or in settled artwork (the screenshot harness).
private struct BlinkingCursor: View {
  var animated: Bool
  @Environment(\.installerArtworkSettled) private var settled

  static let period: TimeInterval = 1.1

  var body: some View {
    TimelineView(.animation(minimumInterval: Self.period / 2, paused: !animated || settled)) {
      context in
      let phase = context.date.timeIntervalSinceReferenceDate
        .truncatingRemainder(dividingBy: Self.period)
      Text("_").opacity(!animated || settled || phase < Self.period / 2 ? 1 : 0)
    }
  }
}

#Preview("Omarchy welcome") {
  OmarchyWelcome(target: DistributionDescriptor.omarchy)
    .padding(40)
    .frame(width: 840, height: 480)
    .environment(\.installerFlavour, .omarchy)
}

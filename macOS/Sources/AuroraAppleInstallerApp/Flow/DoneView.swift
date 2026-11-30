import AuroraAppleInstallerTrustCore
import SwiftUI

/// All done (mockups Done and OmarchyDone): the flavour's mark and the new
/// system's, one line on what happens next, two small facts about what
/// starts, and the page's buttons right under them. The success glow
/// swells once behind the marks; with Reduce Motion it is drawn still.
struct InstallerDoneView<Actions: View>: View {
  let headline: String
  let detail: String
  let targetName: String
  let restartMessage: String?
  let actions: Actions

  @Environment(\.installerFlavour) private var flavour
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var celebrated = false

  init(
    headline: String, detail: String, targetName: String, restartMessage: String?,
    @ViewBuilder actions: () -> Actions
  ) {
    self.headline = headline
    self.detail = detail
    self.targetName = targetName
    self.restartMessage = restartMessage
    self.actions = actions()
  }

  /// The new system's registry entry, for its logo.
  private var target: DistributionDescriptor? {
    DistributionRegistry.all.first { $0.shortTitle == targetName }
  }

  /// The glow's one swell: 600 ms, once.
  private static var celebrate: Double { 0.6 }

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: Space.xl)
      VStack(spacing: Space.l) {
        marks
        Text(headline)
          .font(Font.largeTitle.weight(.bold))
          .foregroundStyle(flavour.palette.text.color)
          .accessibilityAddTraits(.isHeader)
        Text(detail)
          .font(InstallerTheme.body)
          .foregroundStyle(flavour.palette.secondaryText.color)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: 520)
        HStack(spacing: Space.m) {
          fact(InstallerDoneCopy.startsByDefault, value: targetName, logo: true)
          fact(
            InstallerDoneCopy.alsoOnThisMac, value: InstallerDoneCopy.macOSUntouched, logo: false)
        }
        .frame(maxWidth: 528)
        .padding(.top, Space.xs)
        if let restartMessage {
          CautionCallout(text: restartMessage).multilineTextAlignment(.leading)
            .frame(maxWidth: 528)
        }
        HStack(spacing: Space.m) { actions }
          .padding(.top, Space.s)
      }
      .multilineTextAlignment(.center)
      .offset(y: celebrated || reduceMotion ? 0 : Space.m)
      .opacity(celebrated || reduceMotion ? 1 : 0)
      Spacer(minLength: Space.xl)
      if let mark = flavour.artwork.footerMark() {
        mark.padding(.bottom, Space.xl)
      }
    }
    .padding(.horizontal, InstallerPage<EmptyView, EmptyView, EmptyView>.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(alignment: .top) { InstallerBackdrop(strength: celebrated ? 1.4 : 1) }
    .background(flavour.palette.background.color)
    .onAppear {
      guard !reduceMotion else {
        celebrated = true
        return
      }
      withAnimation(.easeOut(duration: Self.celebrate)) { celebrated = true }
    }
  }

  /// The flavour's mark, a plus, and the new system's logo, over a glow.
  private var marks: some View {
    HStack(spacing: Space.l) {
      BrandImage(flavour.logo, in: flavour.logoSubdirectory)
        .frame(width: 56, height: 56)
      Image(systemName: "plus")
        .font(InstallerTheme.heading)
        .foregroundStyle(flavour.palette.tertiaryText.color)
      if let target {
        TargetLogo(target: target, size: 56)
      }
    }
    .background {
      Circle()
        .fill(
          RadialGradient(
            colors: flavour.palette.glow.map { $0.color.opacity(0.35) } + [.clear],
            center: .center, startRadius: 0, endRadius: 110)
        )
        .frame(width: 220, height: 220)
        .scaleEffect(celebrated || reduceMotion ? 1 : 0.6)
        .opacity(celebrated || reduceMotion ? 1 : 0)
        .accessibilityHidden(true)
    }
    .accessibilityHidden(true)
  }

  private func fact(_ title: String, value: String, logo: Bool) -> some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      Text(title)
        .font(InstallerTheme.caption)
        .foregroundStyle(flavour.palette.tertiaryText.color)
      HStack(spacing: Space.s) {
        if logo, let target {
          TargetLogo(target: target, size: 20)
        }
        Text(value)
          .font(InstallerTheme.label)
          .foregroundStyle(flavour.palette.text.color)
          .lineLimit(1)
      }
    }
    .multilineTextAlignment(.leading)
    .padding(Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: InstallerTheme.cardRadius, style: .continuous)
        .fill(flavour.palette.surface.color)
    )
    .overlay(
      RoundedRectangle(cornerRadius: InstallerTheme.cardRadius, style: .continuous)
        .strokeBorder(flavour.palette.border.color)
    )
    .accessibilityElement(children: .combine)
  }
}

#Preview("Done") {
  InstallerDoneView(
    headline: "You’re all set",
    detail:
      "Fedora Remix is installed. Your Mac will start it next. To switch, hold the power button at startup and pick a system.",
    targetName: "Fedora Remix", restartMessage: nil
  ) {
    Button("Start macOS Instead") {}.auroraSecondaryButton()
    Button("Restart into Fedora Remix") {}.auroraPrimaryButton()
  }
  .frame(width: 840, height: 680)
}

/// All done's own words (mockups Done and OmarchyDone). Outside the view:
/// a generic type can't hold static stored properties.
enum InstallerDoneCopy {
  static let startsByDefault = "Starts by default"
  static let alsoOnThisMac = "Also on this Mac"
  static let macOSUntouched = "macOS, untouched"
}

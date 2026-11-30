import AuroraAppleInstallerTrustCore
import SwiftUI

/// What every page's masthead shows.
struct InstallerPageHeader {
  var device: MacHeaderDisplay
  var channel: ReleaseChannel? = nil
  var existingInstallation = false
}

/// The one screen template: masthead, step bar, title, content, and a footer
/// with a note at the left and the page's buttons at the right (Back, then
/// the primary action).
///
/// Every part sits in one column, 40 points in from the window's edges and
/// at most `maxColumnWidth` wide, so the page reads the same from the
/// 800-point minimum to full screen. Nothing in the template changes size
/// when its content does: the content takes the room between the title and
/// the footer and scrolls only when the window is too short for it.
struct InstallerPage<Content: View, Note: View, Actions: View>: View {
  static var maxColumnWidth: CGFloat { 880 }
  static var margin: CGFloat { 40 }

  let header: InstallerPageHeader
  /// The step bar's step, or nil to leave the bar out.
  var step: InstallerFlowStep? = nil
  var title: String? = nil
  /// Centre the content between the title and the footer.
  var centersContent = false
  /// Let content taller than the window scroll.
  var scrolls = false
  @ViewBuilder var content: () -> Content
  @ViewBuilder var note: () -> Note
  @ViewBuilder var actions: () -> Actions

  @Environment(\.installerFlavour) private var flavour

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      InstallerMasthead(
        device: header.device, channel: header.channel,
        existingInstallation: header.existingInstallation
      )
      .padding(.top, Space.l + Space.xs)
      if let step {
        StepBar(step: step).padding(.top, Space.l + Space.xs)
      }
      if let title {
        Text(title)
          .font(Font.largeTitle.weight(.bold))
          .foregroundStyle(flavour.palette.text.color)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
          .padding(.top, Space.xl - 2)
      }
      contentArea(content)
      footer
    }
    .frame(maxWidth: Self.maxColumnWidth)
    .padding(.horizontal, Self.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background(alignment: .top) { InstallerBackdrop() }
    .background(flavour.palette.background.color)
  }

  @ViewBuilder private func contentArea(_ content: () -> Content) -> some View {
    if scrolls {
      ScrollView(.vertical) {
        content()
          .padding(.vertical, Space.l)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .scrollBounceBehavior(.basedOnSize)
      .scrollIndicators(.automatic)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      content()
        .padding(.top, Space.l + Space.xxs)
        .padding(.bottom, Space.m)
        .frame(
          maxWidth: .infinity, maxHeight: .infinity,
          alignment: centersContent ? .center : .topLeading)
    }
  }

  private var footer: some View {
    HStack(alignment: .center, spacing: Space.m) {
      VStack(alignment: .leading, spacing: Space.xs) {
        note()
          .font(InstallerTheme.caption)
          .foregroundStyle(flavour.palette.tertiaryText.color)
          .fixedSize(horizontal: false, vertical: true)
        if let mark = flavour.artwork.footerMark() { mark }
      }
      Spacer(minLength: Space.l)
      HStack(spacing: Space.m) { actions() }
    }
    .frame(minHeight: InstallerTheme.buttonHeight)
    .padding(.top, Space.m)
    .padding(.bottom, Space.xl + Space.xs)
  }
}

extension InstallerPage where Note == EmptyView {
  init(
    header: InstallerPageHeader, step: InstallerFlowStep? = nil, title: String? = nil,
    centersContent: Bool = false, scrolls: Bool = false,
    @ViewBuilder content: @escaping () -> Content,
    @ViewBuilder actions: @escaping () -> Actions
  ) {
    self.init(
      header: header, step: step, title: title, centersContent: centersContent,
      scrolls: scrolls, content: content, note: { EmptyView() }, actions: actions)
  }
}

#Preview("Page template") {
  InstallerPage(
    header: InstallerPageHeader(device: .simulation, channel: .testing), step: .space,
    title: "How much space for Fedora Remix?"
  ) {
    InstallerCard { Text("Content") }
  } note: {
    Text("A note")
  } actions: {
    Button("Back") {}.auroraSecondaryButton()
    Button("Continue") {}.auroraPrimaryButton()
  }
  .frame(width: 840, height: 680)
}

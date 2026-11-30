import SwiftUI

/// The Omarchy flavour's artwork for the shared screens: its mark in the
/// masthead, its welcome instead of the chooser, the ttfx logo animation over Installing, and the credit with
/// "Powered by Aurora" in every footer. `InstallerFlavour.omarchy` uses it
/// as `artwork: OmarchyArtwork()`.
struct OmarchyArtwork: FlavourArtwork {
  @MainActor func mastheadTitle(_ productName: String) -> AnyView? {
    AnyView(OmarchyProductMark())
  }

  @MainActor func welcome(target: any InstallTarget, onContinue: @escaping () -> Void)
    -> AnyView?
  {
    AnyView(OmarchyWelcome(target: target))
  }

  @MainActor func installing() -> AnyView {
    AnyView(OmarchyLogoAnimation().frame(maxWidth: 640))
  }

  @MainActor func footerMark() -> AnyView? {
    AnyView(OmarchyCredit())
  }

  @MainActor func aboutCard() -> AnyView? {
    AnyView(BuiltOnAuroraCard())
  }
}

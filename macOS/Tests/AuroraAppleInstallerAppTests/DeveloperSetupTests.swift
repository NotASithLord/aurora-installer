#if os(macOS)
  import AuroraAppleInstallerTrustCore
  import AuroraInstallerUXCore
  import XCTest
  @testable import AuroraAppleInstallerApp

  @MainActor
  final class DeveloperSetupTests: XCTestCase {
    private func request(
      _ stub: DeveloperStubOption, custom: String = "", mode: DeveloperBootMode = .proxyOnly
    ) -> DeveloperSetupRequest {
      DeveloperSetupRequest(
        stub: stub, customStub: custom, mode: mode, stubName: "Aurora Developer",
        stubSize: "2.5 GB")
    }

    func testTheSelectorShowsOnlyEachChannelsQualifiedDefaultAndCustom() {
      let options = SimulatedDeveloperSetup().stubOptions
      XCTAssertEqual(options.map(\.title), ["13.5 (Qualified Default)", "27.2 (Edge)", "Custom"])
      XCTAssertEqual(options.filter(\.isDefault).count, 1)
      XCTAssertEqual(LiveDeveloperSetup().stubOptions.last, DeveloperStubOption.custom)
    }

    func testTheDefaultStubAsksForNoOverrideAndCustomAsksForWhatWasTyped() {
      let options = SimulatedDeveloperSetup().stubOptions
      XCTAssertNil(request(options[0]).requestedStub)
      XCTAssertEqual(request(options[1]).requestedStub, "27.2")
      XCTAssertEqual(request(.custom, custom: " 24D60 ").requestedStub, "24D60")
      XCTAssertNil(request(.custom, custom: "  ").requestedStub)
    }

    func testTheCommandLineMatchesTheChoice() {
      let options = SimulatedDeveloperSetup().stubOptions
      XCTAssertEqual(request(options[0]).commandLine, "--proxy")
      XCTAssertEqual(
        request(options[1], mode: .chainload).commandLine, "--stub-version 27.2 --chainload")
      XCTAssertEqual(
        request(.custom, custom: "26.6", mode: .install).commandLine,
        "--stub-version 26.6 --install --proxy-marker")
    }

    func testOnlyInstallGoesOnToTheChooserAndHasASpaceStep() {
      XCTAssertEqual(DeveloperBootMode.allCases.filter(\.choosesDistribution), [.install])
      for mode in DeveloperBootMode.allCases {
        let hasSpace = mode.stepBar.contains { $0.steps.contains(.space) }
        XCTAssertEqual(hasSpace, mode == .install, mode.rawValue)
      }
    }

    func testTheLiveInstallerOffersOnlyWhatTheBackendDoesToday() {
      let live = LiveDeveloperSetup()
      XCTAssertEqual(DeveloperBootMode.allCases.filter { live.supports($0) }, [.install])
      XCTAssertFalse(live.setsStubLayout)
      let simulated = SimulatedDeveloperSetup()
      XCTAssertEqual(DeveloperBootMode.allCases.filter { simulated.supports($0) }.count, 3)
    }

    func testTheModesUseRyansNames() {
      XCTAssertEqual(
        DeveloperBootMode.allCases.map(\.title),
        ["Proxy only (Stage 1)", "Chainload (+ Stage 2)", "Install"])
      XCTAssertEqual(PlainLanguage.developerStubNameDefault, "Aurora Developer")
      XCTAssertEqual(AuraProxyMarker.fileName, "aura-proxy")
    }

    func testDeveloperModeUsesTheDeveloperColourInEveryFlavour() {
      for flavour in [InstallerFlavour.aurora, .omarchy] {
        let developer = flavour.inDeveloperMode.palette
        XCTAssertEqual(developer.accent, flavour.palette.developer)
        XCTAssertEqual(developer.primary, flavour.palette.developer)
        XCTAssertEqual(developer.link, flavour.palette.developer)
        XCTAssertNotEqual(flavour.palette.developer, flavour.palette.accent)
        XCTAssertTrue(flavour.allowsDeveloperMode)
      }
    }
  }

  final class InstallerEasterEggTests: XCTestCase {
    func testTheArchEggNeedsThreeQuickClicks() {
      var counter = RepeatTapCounter(
        needed: InstallerEasterEgg.archClicks, window: InstallerEasterEgg.archWindow)
      let start = Date(timeIntervalSinceReferenceDate: 0)
      XCTAssertFalse(counter.tap(at: start))
      XCTAssertFalse(counter.tap(at: start.addingTimeInterval(0.5)))
      XCTAssertTrue(counter.tap(at: start.addingTimeInterval(1)))
      // It starts again after firing.
      XCTAssertFalse(counter.tap(at: start.addingTimeInterval(1.2)))
    }

    func testSlowClicksNeverShowAnEgg() {
      var counter = RepeatTapCounter(
        needed: InstallerEasterEgg.canaryClicks, window: InstallerEasterEgg.canaryWindow)
      let start = Date(timeIntervalSinceReferenceDate: 0)
      for index in 0..<10 {
        XCTAssertFalse(counter.tap(at: start.addingTimeInterval(Double(index) * 2)))
      }
    }

    func testEggStringsFollowTheCopyRules() {
      for text in [PlainLanguage.easterEggArch, PlainLanguage.easterEggCanary] {
        XCTAssertFalse(text.contains("!"))
        XCTAssertFalse(text.isEmpty)
      }
      XCTAssertEqual(PlainLanguage.easterEggArch, "I use Arch, btw.")
    }

    func testAboutShowsTheHumanVersionFirstAndTheBuildSecond() {
      XCTAssertEqual(
        PlainLanguage.aboutVersion(short: "0.1", build: "2611301059"),
        "Version 0.1 · build 2611301059")
      XCTAssertEqual(PlainLanguage.aboutVersion(short: "0.1", build: "0.1"), "Version 0.1")
      XCTAssertEqual(PlainLanguage.aboutVersion(short: nil, build: "42"), "Build 42")
      XCTAssertEqual(
        PlainLanguage.aboutVersion(short: nil, build: nil), PlainLanguage.aboutVersionUnknown)
    }

    func testEveryFlavourLinksItsSourceAndLicences() {
      for flavour in [InstallerFlavour.aurora, .omarchy] {
        XCTAssertTrue(flavour.aboutLinks.contains { $0.title == "GitHub" }, flavour.productName)
        XCTAssertTrue(flavour.aboutLinks.contains { $0.title == "Licences" }, flavour.productName)
      }
    }
  }
#endif

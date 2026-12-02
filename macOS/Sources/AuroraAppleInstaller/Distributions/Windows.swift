extension DistributionDescriptor {
  /// Windows 11 for Apple silicon Macs (ARM64). Shows the monogram until
  /// Microsoft logo terms are recorded; no Linux desktop picker or LUKS
  /// encryption option is offered.
  public static let windows11 = DistributionDescriptor(
    distribution: .windows11, title: "Windows 11", shortTitle: "Windows 11",
    tileSubtitle: "ARM64", desktops: [.arm64],
    noticeMarkdown:
      "Windows 11 support is an independent Aurora project and is not provided, supported or "
      + "endorsed by Microsoft. Microsoft and Windows are trademarks of the Microsoft group "
      + "of companies.",
    capabilities: [], availability: .everyone, targetFamily: .windows,
    summary: "ARM64 desktop")
}

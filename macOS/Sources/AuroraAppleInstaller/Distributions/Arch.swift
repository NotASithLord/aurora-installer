extension DistributionDescriptor {
  /// Named as Asahi Alarm is, with the notice saying "based on".
  /// Logo is held pending written permission from Arch Linux ARM / Arch Linux
  /// (docs/outreach/20261202-arch-logo-permission.md).
  public static let arch = DistributionDescriptor(
    distribution: .arch, title: "Aurora Alarm", shortTitle: "Arch Linux ARM",
    desktops: [.kde, .gnome, .minimal],
    noticeMarkdown:
      "Aurora Alarm is based on Arch Linux ARM and is not provided or endorsed by the "
      + "Arch Linux or Arch Linux ARM projects.",
    legacyTitles: ["Aurora ALARM"],
    payloadLayouts: [
      .init("alarm-ext4-v1", filesystem: "ext4"), .init("alarm-btrfs-v1", filesystem: "btrfs"),
    ],
    availability: .everyone,
    summary: "Rolling, hands on", logo: "arch")
}

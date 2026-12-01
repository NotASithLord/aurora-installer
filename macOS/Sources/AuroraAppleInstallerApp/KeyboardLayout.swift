import AuroraAppleInstallerTrustCore
import Carbon.HIToolbox

/// macOS's current keyboard layout as its input source ID, for the installed
/// system's first boot (`keyboard=` in install.conf). Nil when macOS names
/// none, or one install.conf can't carry: the first boot then asks.
@MainActor
func currentKeyboardLayout() -> String? {
  guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
    let property = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
  else { return nil }
  let id = Unmanaged<CFString>.fromOpaque(property).takeUnretainedValue() as String
  return InstallConf.isValidKeyboard(id) ? id : nil
}

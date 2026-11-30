import Foundation

/// The app's bundled PNG resources.
@MainActor
enum InstallerResources {
  #if DEBUG
    /// Directories searched after the app bundle. A test process's main
    /// bundle is the test runner, so the screenshot tests point this at the
    /// source resource directories. Release builds have no such lookup.
    static var debugDirectories = [URL]()
  #endif

  static func png(_ name: String) -> URL? {
    if let url = Bundle.main.url(forResource: name, withExtension: "png") { return url }
    #if DEBUG
      for directory in debugDirectories {
        let url = directory.appendingPathComponent(name + ".png")
        if FileManager.default.fileExists(atPath: url.path) { return url }
      }
    #endif
    return nil
  }
}

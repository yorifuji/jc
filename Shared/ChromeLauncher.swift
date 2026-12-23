import AppKit

struct ChromeLauncher {
  static let defaultUserDataDirectory = URL.applicationSupportDirectory.appending(
    path: "Google/Chrome", directoryHint: .isDirectory)

  private let userDataDirectory: URL
  private let run: ([String]) throws -> Void

  init(
    userDataDirectory: URL = Self.defaultUserDataDirectory,
    run: @escaping ([String]) throws -> Void = Self.runChrome
  ) {
    self.userDataDirectory = userDataDirectory
    self.run = run
  }

  func open(_ url: URL, in profile: String) throws {
    try launch(url.absoluteString, in: profile)
  }

  func openNewTab(in profile: String) throws {
    // Use a blank page because chrome://newtab/ opens a separate window even when Chrome is running.
    try launch("about:blank", in: profile)
  }

  static func hasPreferences(for profile: String, in userDataDirectory: URL) -> Bool {
    let directory = userDataDirectory.appending(component: profile)
    guard (try? directory.resourceValues(forKeys: [.nameKey]).name) == profile else { return false }
    let preferences = directory.appending(path: "Preferences")
    return (try? preferences.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
  }

  private func launch(_ destination: String, in profile: String) throws {
    guard Self.hasPreferences(for: profile, in: userDataDirectory) else {
      throw LaunchError.missingProfile(profile)
    }

    try run([
      "--user-data-dir=\(userDataDirectory.path(percentEncoded: false))",
      "--profile-directory=\(profile)",
      destination,
    ])
  }

  private static func runChrome(_ arguments: [String]) throws {
    guard
      let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome"),
      let executable = Bundle(url: app)?.executableURL
    else {
      throw LaunchError.chromeNotFound
    }

    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    try process.run()
  }

  private enum LaunchError: LocalizedError {
    case chromeNotFound
    case missingProfile(String)

    var errorDescription: String? {
      switch self {
      case .chromeNotFound:
        String(localized: "Google Chrome not found. Check where Chrome is installed.")
      case .missingProfile(let profile):
        String(
          localized:
            "Chrome profile “\(profile)” not found. Check the Profile Path at chrome://version and your configuration file."
        )
      }
    }
  }
}

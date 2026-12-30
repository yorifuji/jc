import Foundation
import JunctionCore

struct ChromeProfile: Identifiable, Equatable, Sendable {
  let directory: String
  let name: String
  let accountName: String?
  var pictureURL: URL?

  var id: String { directory }

  var defaultPickerLabel: String { "\(name) - \(directory)" }

  // A duplicate name needs an account unique to that name, or the profile directory.
  private func distinguishingDetail(in profiles: [ChromeProfile]) -> String? {
    let others = profiles.filter { $0.id != id && $0.name == name }
    guard !others.isEmpty else { return nil }
    if let accountName, !others.contains(where: { $0.accountName == accountName }) {
      return accountName
    }
    return directory
  }

  func menuSubtitle(in profiles: [ChromeProfile]) -> String? {
    distinguishingDetail(in: profiles) ?? accountName
  }

  func historyMenuLabel(in profiles: [ChromeProfile]) -> String {
    guard let detail = distinguishingDetail(in: profiles) else { return name }
    return String(localized: "\(name) (\(detail))")
  }

  func rulePickerLabel(in profiles: [ChromeProfile]) -> String {
    let label = "\(directory) · \(name)"
    guard let detail = distinguishingDetail(in: profiles), detail != directory else { return label }
    return String(localized: "\(label) (\(detail))")
  }
}

struct ChromeProfileDetector: Sendable {
  let userDataDirectory: URL

  init(userDataDirectory: URL = ChromeLauncher.defaultUserDataDirectory) {
    self.userDataDirectory = userDataDirectory
  }

  func load() throws -> [ChromeProfile] {
    let stateURL = userDataDirectory.appending(path: "Local State")
    guard let data = try? Data(contentsOf: stateURL) else {
      throw ChromeProfileDetectionError.unavailable
    }
    guard let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let profile = state["profile"] as? [String: Any],
      let infoCache = profile["info_cache"] as? [String: Any]
    else {
      throw ChromeProfileDetectionError.invalidState
    }

    let orderedDirectories = profile["profiles_order"] as? [String] ?? []
    var seen = Set<String>()
    return (orderedDirectories + infoCache.keys.sorted()).compactMap { directory in
      guard seen.insert(directory).inserted, Configuration.isSafeProfile(directory),
        let values = infoCache[directory] as? [String: Any],
        values["is_omitted"] as? Bool != true,
        values["is_ephemeral"] as? Bool != true,
        let name = values["name"] as? String,
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        ChromeLauncher.hasPreferences(for: directory, in: userDataDirectory)
      else { return nil }

      let rawAccountName = values["gaia_name"] as? String
      let accountName = rawAccountName.flatMap {
        $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
      }
      var profile = ChromeProfile(directory: directory, name: name, accountName: accountName)
      if let filename = values["gaia_picture_file_name"] as? String,
        Configuration.isSafeProfile(filename)
      {
        profile.pictureURL = userDataDirectory.appending(component: directory)
          .appending(component: filename)
      }
      return profile
    }
  }
}

private enum ChromeProfileDetectionError: LocalizedError {
  case unavailable
  case invalidState

  var errorDescription: String? {
    switch self {
    case .unavailable:
      String(localized: "Couldn’t read Chrome profiles. Open Google Chrome at least once.")
    case .invalidState:
      String(localized: "Couldn’t recognize the Chrome profile data format.")
    }
  }
}

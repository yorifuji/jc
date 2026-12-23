import Foundation
import JunctionCore

struct ChromeProfile: Identifiable, Equatable, Sendable {
  let directory: String
  let name: String
  let accountName: String?
  var pictureURL: URL?

  var id: String { directory }

  var defaultPickerLabel: String { "\(name) - \(directory)" }

  private func sharesName(with other: ChromeProfile) -> Bool {
    other.id != id && other.name == name
  }

  func historyMenuLabel(in profiles: [ChromeProfile]) -> String {
    guard profiles.contains(where: sharesName) else { return name }
    if let accountName,
      !profiles.contains(where: { sharesName(with: $0) && $0.accountName == accountName })
    {
      return String(localized: "\(name) (\(accountName))")
    }
    return String(localized: "\(name) (\(directory))")
  }

  func rulePickerLabel(in profiles: [ChromeProfile]) -> String {
    let label = "\(directory) · \(name)"
    if let accountName, profiles.contains(where: sharesName) {
      return String(localized: "\(label) (\(accountName))")
    }
    return label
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
      guard seen.insert(directory).inserted, ConfigurationLoader.isSafeProfile(directory),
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
        ConfigurationLoader.isSafeProfile(filename)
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

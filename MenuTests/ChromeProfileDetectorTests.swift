import Foundation
import Testing

final class ChromeProfileDetectorTests {
  private let root = URL.temporaryDirectory.appending(component: UUID().uuidString)
  private var detector: ChromeProfileDetector { ChromeProfileDetector(userDataDirectory: root) }

  deinit { try? FileManager.default.removeItem(at: root) }

  @Test
  func followsChromeOrderAndUsesDirectoryAsIdentity() throws {
    let profiles = try loadProfiles(
      order: ["Profile 3", "Default", "Profile 3", "Unknown"],
      entries: [
        "Default": ["name": "Example", "gaia_name": "EXAMPLE PERSONAL"],
        "Profile 3": ["name": "Example", "gaia_name": "Example Work"],
      ])

    #expect(profiles.map(\.directory) == ["Profile 3", "Default"])
    #expect(profiles[0].id == "Profile 3")
    #expect(profiles[0].name == "Example")
    #expect(profiles[0].accountName == "Example Work")
    #expect(profiles[1].accountName == "EXAMPLE PERSONAL")
  }

  @Test
  func resolvesPicturesInsideEachProfileDirectory() throws {
    let entry = ["name": "Same name", "gaia_picture_file_name": "Google Profile Picture.png"]
    let profiles = try loadProfiles(entries: ["Default": entry, "Profile 3": entry])

    #expect(
      profiles.map(\.pictureURL) == [
        root.appending(path: "Default/Google Profile Picture.png"),
        root.appending(path: "Profile 3/Google Profile Picture.png"),
      ])
  }

  @Test(arguments: ["", "..", "../outside.png", "/tmp/photo.png", "https://example.com/photo.png"])
  func ignoresInvalidPictureNamesWithoutLosingProfile(filename: String) throws {
    let profiles = try loadProfiles(
      entries: ["Default": ["name": "Personal", "gaia_picture_file_name": filename]])

    #expect(profiles == [ChromeProfile(directory: "Default", name: "Personal", accountName: nil)])
  }

  @Test
  func sortsEntriesWhenOrderIsMissingAndAllowsMissingAccountName() throws {
    let profiles = try loadProfiles(
      entries: [
        "Profile 2": ["name": "Work"],
        "Default": ["name": "Personal"],
      ])

    #expect(profiles.map(\.directory) == ["Default", "Profile 2"])
    #expect(profiles[1].accountName == nil)
    #expect(profiles[1].pictureURL == nil)
  }

  @Test
  func profileRowsAndHistoryUseTheSameDetailForDuplicateNames() {
    let profiles = [
      ChromeProfile(directory: "Default", name: "Main", accountName: "Personal"),
      ChromeProfile(directory: "Profile 1", name: "Main", accountName: "Work"),
      ChromeProfile(directory: "Profile 2", name: "Main", accountName: "Work"),
      ChromeProfile(directory: "Profile 3", name: "Main", accountName: nil),
      ChromeProfile(directory: "Profile 4", name: "Development", accountName: "Developer account"),
    ]
    #expect(
      profiles.map { $0.menuSubtitle(in: profiles) } == [
        "Personal", "Profile 1", "Profile 2", "Profile 3", "Developer account",
      ])
    #expect(profiles[1].rulePickerLabel(in: profiles) == "Profile 1 · Main")
    #expect(
      profiles.map { $0.historyMenuLabel(in: profiles) } == [
        "Main (Personal)", "Main (Profile 1)", "Main (Profile 2)", "Main (Profile 3)",
        "Development",
      ])
  }

  @Test
  func defaultPickerShowsNameThenDirectoryEvenForDuplicateNames() {
    let profiles = [
      ChromeProfile(directory: "Default", name: "Main", accountName: "Personal account"),
      ChromeProfile(directory: "Profile 3", name: "Main", accountName: "Work account"),
    ]

    #expect(profiles.map(\.defaultPickerLabel) == ["Main - Default", "Main - Profile 3"])
  }

  @Test
  func rulePickerAddsAccountNameOnlyWhenProfileNamesAreDuplicated() {
    let profiles = [
      ChromeProfile(directory: "Profile 3", name: "Main", accountName: "Work account"),
      ChromeProfile(directory: "Default", name: "Main", accountName: nil),
      ChromeProfile(directory: "Profile 1", name: "Development", accountName: "Developer account"),
    ]

    #expect(profiles[0].rulePickerLabel(in: profiles) == "Profile 3 · Main (Work account)")
    #expect(profiles[1].rulePickerLabel(in: profiles) == "Default · Main")
    #expect(profiles[2].rulePickerLabel(in: profiles) == "Profile 1 · Development")
  }

  @Test
  func skipsUnsafeHiddenEphemeralAndInvalidProfiles() throws {
    try FileManager.default.createDirectory(
      at: root.appending(path: "folder/Preferences"), withIntermediateDirectories: true)
    let profiles = try loadProfiles(
      order: ["../outside", "hidden", "temporary", "missing", "valid"],
      entries: [
        "../outside": ["name": "Unsafe"],
        "hidden": ["name": "Hidden", "is_omitted": true],
        "temporary": ["name": "Temporary", "is_ephemeral": true],
        "missing": ["name": "Missing"],
        "WrongCase": ["name": "Wrong case"],
        "folder": ["name": "Invalid Preferences"],
        "valid": ["name": "Valid"],
      ],
      preferenceDirectories: ["hidden", "temporary", "wrongcase", "valid"])

    #expect(profiles.map(\.directory) == ["valid"])
  }

  @Test
  func retainsValidEntriesWhenAnEntryIsMalformed() throws {
    let profiles = try loadProfiles(
      order: ["invalid", "valid"],
      entries: [
        "invalid": "not a profile dictionary",
        "valid": ["name": "Valid"],
      ])

    #expect(profiles.map(\.name) == ["Valid"])
  }

  @Test
  func reportsMissingAndMalformedLocalState() throws {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    #expect(throws: (any Error).self) { try detector.load() }

    try Data("{".utf8).write(to: root.appending(path: "Local State"))
    #expect(throws: (any Error).self) { try detector.load() }
  }

  private func loadProfiles(
    order: [String]? = nil,
    entries: [String: Any],
    preferenceDirectories: [String]? = nil
  ) throws -> [ChromeProfile] {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    var profile: [String: Any] = ["info_cache": entries]
    if let order { profile["profiles_order"] = order }
    let state = try JSONSerialization.data(withJSONObject: ["profile": profile])
    try state.write(to: root.appending(path: "Local State"))

    for directory in preferenceDirectories
      ?? entries.keys.filter({
        !$0.contains("/") && $0 != "." && $0 != ".."
      })
    {
      let profileDirectory = root.appending(component: directory)
      try FileManager.default.createDirectory(
        at: profileDirectory, withIntermediateDirectories: true)
      try Data("{}".utf8).write(to: profileDirectory.appending(path: "Preferences"))
    }
    return try detector.load()
  }
}

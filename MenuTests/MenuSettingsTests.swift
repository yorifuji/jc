import Foundation
import JunctionCore
import Testing

struct MenuSettingsTests {
  @Test
  func missingFileWithBackupRequiresRecovery() throws {
    let file = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    let loader = ConfigurationLoader(fileURL: file)
    defer { try? FileManager.default.removeItem(at: loader.backupURL) }
    let backup = try JSONEncoder().encode(Configuration(defaultProfile: "Work", rules: []))
    try backup.write(to: loader.backupURL)
    let settings = MenuSettings.read(from: loader)
    guard case .invalid(let message) = settings else {
      Issue.record("The message did not explain how to restore the backup.")
      return
    }
    #expect(message.contains("Configuration File"))
    #expect(message.contains("Restore Previous Settings"))
    #expect(settings.defaultProfile == nil)
    #expect(!FileManager.default.fileExists(atPath: file.path()))
    #expect(try Data(contentsOf: loader.backupURL) == backup)
  }

  @Test
  func readsChangesWithoutCreatingOrRepairingSettings() throws {
    let file = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    let loader = ConfigurationLoader(fileURL: file)
    #expect(MenuSettings.read(from: loader) == .missing)
    #expect(!FileManager.default.fileExists(atPath: file.path()))

    let invalid = Data("{".utf8)
    try invalid.write(to: file)
    if case .invalid = MenuSettings.read(from: loader) {
      #expect(try Data(contentsOf: file) == invalid)
    } else {
      Issue.record("The corrupted configuration was not detected.")
    }

    let config = Configuration(
      defaultProfile: "Profile 3",
      rules: [RoutingRule(pattern: "example.com", profile: "Default")])
    try JSONEncoder().encode(config).write(to: file)
    #expect(MenuSettings.read(from: loader).defaultProfile == "Profile 3")
  }
}

import Foundation
import JunctionCore
import Testing

final class ConfigurationDocumentTests {
  private let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
  private var file: URL { directory.appending(component: "config.json") }
  private var loader: ConfigurationLoader { ConfigurationLoader(fileURL: file) }

  private var backup: ConfigurationLoader { ConfigurationLoader(fileURL: loader.backupURL) }

  init() throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: directory) }

  private let imported = Configuration(
    defaultProfile: "Profile 2",
    rules: [
      RoutingRule(pattern: "example.com/team/*", profile: "Profile 3"),
      RoutingRule(pattern: "example.com", profile: "Default"),
    ])

  @Test
  func firstLaunchCanSaveDefaultsWithoutPromptingToDiscardAnUntouchedDraft() throws {
    let nested = directory.appending(path: "Junction/config.json")
    let store = ConfigurationLoader(fileURL: nested)
    var document = try ConfigurationDocument(loader: store)
    let initial = Configuration(defaultProfile: "Default", rules: [])
    #expect(document.draft?.configuration == initial)
    #expect(!document.hasChanges)
    #expect(document.canSave)
    #expect(!document.canExport)
    #expect(!FileManager.default.fileExists(atPath: nested.deletingLastPathComponent().path))

    document.draft?.defaultProfile = "Work"
    #expect(document.hasChanges)
    document.draft?.defaultProfile = "Default"
    #expect(!document.hasChanges)
    try document.save()
    #expect(try store.readConfiguration() == initial)
    #expect(document.canExport)
    #expect(!document.canSave)
    #expect(!document.hasBackup)
  }

  @Test
  func savingUntouchedDefaultsAfterDispatcherStartsDoesNotCreateABackup() throws {
    var document = try ConfigurationDocument(loader: loader)
    _ = try loader.load()
    try document.save()
    #expect(try loader.readConfiguration() == .initial)
    #expect(!document.canSave)
    #expect(document.canExport)
    #expect(!FileManager.default.fileExists(atPath: backup.fileURL.path))
  }

  @Test
  func firstSaveProtectsExternalChangesEvenIfSettingsReturnedToDefaults() throws {
    var document = try ConfigurationDocument(loader: loader)
    document.draft?.defaultProfile = "Work"
    try loader.save(imported, replacing: .missing)
    try loader.save(.initial, replacing: .saved(imported))

    #expect(throws: (any Error).self) { try document.save() }
    #expect(document.draft?.defaultProfile == "Work")
    #expect(try loader.readConfiguration() == .initial)
    #expect(try backup.readConfiguration() == imported)
  }

  @Test
  func firstLaunchPreviewsEditsWithoutCreatingOrOverwritingSettings() throws {
    var document = try ConfigurationDocument(loader: loader)
    document.draft?.apply(imported.rules[0], to: nil)
    let draft = try #require(document.draft)
    #expect(document.hasChanges)
    let preview = RulesPreview(draft: draft, profiles: .success([]))
    #expect(preview.result(for: "https://example.com/team/app")?.directory == "Profile 3")
    #expect(try loader.loadIfPresent() == nil)

    try JSONEncoder().encode(imported).write(to: file)
    #expect(throws: (any Error).self) { try document.save() }
    #expect(document.draft?.configuration == draft.configuration)
    #expect(try loader.readConfiguration() == imported)
  }

  @Test
  func damagedSettingsWithoutBackupNeverGetAnInitialDraft() throws {
    try Data("{".utf8).write(to: file)
    let document = try ConfigurationDocument(loader: loader)
    #expect(document.draft == nil)
    #expect(!document.canSave)
    #expect(try Data(contentsOf: file) == Data("{".utf8))
  }

  @Test
  func importAndRestoreArePreviewedBeforeTheyAreSaved() throws {
    let initial = try loader.load()
    var document = try ConfigurationDocument(loader: loader)
    #expect(!document.hasBackup)
    #expect(document.canExport)
    document.draft?.apply(RoutingRule(pattern: "discard.test", profile: "Work"), to: nil)
    document.preview(imported, message: "Import")
    let draft = try #require(document.draft)
    #expect(document.hasChanges)
    #expect(document.saveStatus == "Import")
    #expect(draft.configuration == imported)
    let preview = RulesPreview(draft: draft, profiles: .success([]))
    #expect(preview.result(for: "https://example.com/team/project")?.directory == "Profile 3")
    #expect(preview.result(for: "https://example.net/")?.directory == "Profile 2")
    #expect(preview.defaultRow.isMissing)
    #expect(try loader.readConfiguration() == initial)

    let exported = ConfigurationLoader(fileURL: directory.appending(component: "export.json"))
    try loader.exportSaved(to: exported.fileURL)
    #expect(try exported.readConfiguration() == initial)
    try document.save()
    #expect(document.saveStatus == "Saved")
    #expect(document.hasBackup)
    #expect(!document.hasChanges)
    #expect(try loader.readConfiguration() == imported)

    document.preview(try backup.readConfiguration(), message: "Restore")
    #expect(document.saveStatus == "Restore")
    #expect(document.draft?.configuration == initial)
    #expect(try loader.readConfiguration() == imported)
    #expect(try backup.readConfiguration() == initial)
    try document.save()
    #expect(try loader.readConfiguration() == initial)
    #expect(try backup.readConfiguration() == imported)
  }

  @Test
  func previewMessageTracksEditsAndRevertingToTheSavedSettings() throws {
    let saved = try loader.load()
    var document = try ConfigurationDocument(loader: loader)
    document.preview(saved, message: "Import")
    #expect(document.saveStatus == "These settings match the saved configuration.")
    #expect(!document.hasChanges)
    document.draft?.defaultProfile = "Work"
    #expect(document.saveStatus == "Unsaved changes · Save to apply them to links")
    document.draft?.defaultProfile = saved.defaultProfile
    #expect(document.saveStatus == "These settings match the saved configuration.")
  }

  @Test(arguments: [nil, "{"] as [String?])
  func recoversMissingOrInvalidSettingsWithoutReplacingBackup(_ content: String?) throws {
    try JSONEncoder().encode(imported).write(to: backup.fileURL)
    if let content { try Data(content.utf8).write(to: loader.fileURL) }

    var document = try ConfigurationDocument(loader: loader)
    #expect(document.draft == nil)
    #expect(!document.canExport)
    #expect(document.hasBackup)
    document.preview(try backup.readConfiguration(), message: "Restore")
    #expect(document.hasChanges)
    #expect(!document.canExport)
    // A Dispatcher read during the recovery preview must allow the subsequent save.
    #expect(throws: (any Error).self) { try loader.load() }
    #expect((try? String(contentsOf: loader.fileURL, encoding: .utf8)) == content)
    try document.save()
    #expect(try backup.readConfiguration() == imported)
    #expect(try loader.readConfiguration() == imported)
    #expect(document.canExport)
    #expect(!document.hasChanges)
  }

  @Test
  func recoveryDoesNotOverwriteExternalChanges() throws {
    try Data("{".utf8).write(to: file)
    var document = try ConfigurationDocument(loader: loader)
    document.preview(imported, message: "Import")
    try Data("changed".utf8).write(to: file)
    #expect(throws: (any Error).self) { try document.save() }
    #expect(document.saveStatus == "Import")
    #expect(try String(contentsOf: file, encoding: .utf8) == "changed")
    #expect(document.draft?.configuration == imported)
    #expect(document.hasChanges)
  }

  @Test
  @MainActor
  func disabledRuleStaysDisabledThroughEditMoveAndSave() throws {
    let initial = try loader.load()
    var document = try ConfigurationDocument(loader: loader)
    document.preview(imported, message: "Import")
    let id = try #require(document.draft?.entries.first?.id)
    document.draft?[enabled: id] = false
    document.draft?.move(from: [0], to: 2)
    var draft = try #require(document.draft)
    let entry = try #require(draft.entries.last)
    let edit = RuleForm(draft, mode: .edit(entry))
    #expect(edit.profile == imported.rules[0].profile)
    edit.pattern = "example.org"
    edit.profile = "Work"
    edit.apply(to: &draft)
    document.draft = draft
    #expect(try loader.load() == initial)

    try document.save()
    let restored = try ConfigurationDocument(loader: loader)
    #expect(
      restored.draft?.configuration.rules == [
        imported.rules[1], RoutingRule(pattern: "example.org", profile: "Work", enabled: false),
      ])
    #expect(!restored.hasChanges)
    #expect(document.draft?.entries.last?.id == id)
  }

  @Test
  func savesOnlyOnRequestAndKeepsDraftOnConflict() throws {
    let original = try loader.load()
    var document = try ConfigurationDocument(loader: loader)
    document.draft?.apply(imported.rules[0], to: nil)
    #expect(document.hasChanges)
    #expect(try loader.load() == original)
    try document.save()
    #expect(!document.hasChanges)
    #expect(try loader.load() == document.draft?.configuration)

    document.draft?.defaultProfile = imported.defaultProfile
    #expect(document.hasChanges)
    document.draft?.defaultProfile = original.defaultProfile
    #expect(!document.hasChanges)
    document.draft?.defaultProfile = imported.defaultProfile
    try document.save()
    #expect(try loader.load() == document.draft?.configuration)
    #expect(!document.hasChanges)

    try JSONEncoder().encode(original).write(to: loader.fileURL)
    document.draft?.apply(imported.rules[1], to: nil)
    #expect(throws: (any Error).self) { try document.save() }
    #expect(document.hasChanges)
    #expect(document.draft?.configuration == imported)
    #expect(try loader.load() == original)
  }

  @Test
  func filenameUsesLocalCalendarDayAndASCII() throws {
    let date = try #require(ISO8601DateFormatter().date(from: "2026-12-31T16:00:00Z"))
    let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
    #expect(
      ConfigurationDocument.exportFilename(for: date, timeZone: .gmt)
        == "junction-config-20261231.json")
    #expect(
      ConfigurationDocument.exportFilename(for: date, timeZone: tokyo)
        == "junction-config-20270101.json")
  }
}

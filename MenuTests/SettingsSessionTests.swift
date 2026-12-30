import Foundation
import JunctionCore
import Testing

@MainActor
final class SettingsSessionTests {
  private let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
  private var loader: ConfigurationLoader {
    ConfigurationLoader(fileURL: directory.appending(component: "config.json"))
  }
  private var detector: ChromeProfileDetector {
    ChromeProfileDetector(userDataDirectory: directory)
  }

  deinit { try? FileManager.default.removeItem(at: directory) }

  @Test
  func firstLaunchSavesEditedRulesWithoutStartingDispatcher() async throws {
    let session = SettingsSession()
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    #expect(!session.hasChanges)
    let rule = RoutingRule(pattern: "example.com", profile: "Work")
    editor.document.draft?.apply(rule, to: nil)
    #expect(session.hasChanges)
    #expect(try loader.loadIfPresent() == nil)
    try editor.document.save()
    #expect(!session.hasChanges)
    #expect(
      try loader.readConfiguration() == Configuration(defaultProfile: "Default", rules: [rule]))
    #expect(!editor.document.hasBackup)
  }

  @Test(arguments: [false, true])
  func firstLaunchKeepsEditsWhenDispatcherCreatesDefaults(refreshBeforeSaving: Bool) async throws {
    let session = SettingsSession()
    await session.refreshEditor(loader: loader, detector: detector)
    let rule = RoutingRule(pattern: "example.com", profile: "Work")
    session.editor?.document.draft?.apply(rule, to: nil)
    #expect(session.hasChanges)

    // Dispatcher receives a link before Menu saves its first draft.
    #expect(try loader.load() == .initial)
    if refreshBeforeSaving {
      await session.refreshEditor(loader: loader, detector: detector)
    }

    let editor = try #require(session.editor)
    try editor.document.save()
    #expect(
      try loader.readConfiguration() == Configuration(defaultProfile: "Default", rules: [rule]))
    #expect(try ConfigurationLoader(fileURL: loader.backupURL).readConfiguration() == .initial)
    #expect(!session.hasChanges)
    #expect(!editor.document.canSave)
    #expect(editor.document.canExport)
  }

  private func createChromeProfile() throws {
    let profile = directory.appending(component: "Default")
    try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
    try Data().write(to: profile.appending(component: "Preferences"))
    try Data(#"{"profile":{"info_cache":{"Default":{"name":"Personal"}}}}"#.utf8)
      .write(to: directory.appending(component: "Local State"))
  }

  @Test
  func historyUsesSettingsAndProfilesCreatedWhileTheWindowWasOpen() async throws {
    let session = SettingsSession()
    await session.refreshEditor(loader: loader, detector: detector)
    let external = Configuration(defaultProfile: "Work", rules: [])
    try loader.save(external, replacing: .missing)
    try createChromeProfile()

    let url = try #require(URL(string: "https://example.com/team"))
    session.prepareRuleAddition(for: url)
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    #expect(editor.document.draft?.configuration == external)
    #expect(editor.form?.profile == "Work")
    #expect(editor.form?.pattern == "example.com/team/*")
    #expect(!session.hasChanges)
  }

  @Test
  func refreshKeepsTestURLAndProtectsEditsWhileUpdatingProfiles() async throws {
    let saved = try loader.load()
    let session = SettingsSession()
    await session.refreshEditor(loader: loader, detector: detector)
    session.editor?.testURL = "https://example.com"
    let external = Configuration(defaultProfile: "Work", rules: [])
    try loader.save(external, replacing: .saved(saved))
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    #expect(editor.document.draft?.configuration == external)
    #expect(editor.testURL == "https://example.com")

    let rule = RoutingRule(pattern: "example.com", profile: "Default")
    editor.document.draft?.apply(rule, to: nil)
    try createChromeProfile()
    try loader.save(saved, replacing: .saved(external))
    await session.refreshEditor(loader: loader, detector: detector)
    #expect(try session.editor?.profiles.get().map(\.name) == ["Personal"])
    #expect(session.editor?.document.draft?.configuration.rules == [rule])
    #expect(throws: (any Error).self) { try editor.document.save() }
  }

  @Test
  func historyStartsRuleAdditionBeforeOrAfterLoadingWithoutSaving() async throws {
    let saved = try loader.load()
    try createChromeProfile()

    let session = SettingsSession()
    let url = try #require(URL(string: "https://example.com/team/app?tab=1#readme"))
    session.tab = .information
    session.prepareRuleAddition(for: url)
    #expect(session.tab == .rules)
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    let first = try #require(editor.form)
    #expect(editor.testURL == url.absoluteString)
    #expect(
      first.mode == .fromURL(["example.com", "example.com/team/*", "example.com/team/app/*"]))
    #expect(!session.hasChanges)

    editor.form = nil
    editor.document.draft?.apply(RoutingRule(pattern: "example.com", profile: "Default"), to: nil)
    let id = try #require(editor.document.draft?.entries.first?.id)
    session.tab = .general
    session.prepareRuleAddition(for: url)
    #expect(session.tab == .rules)
    await session.refreshEditor(loader: loader, detector: detector)
    let next = try #require(editor.form)
    #expect(next.id != first.id)
    #expect(next.mode == first.mode)
    session.prepareRuleAddition(for: try #require(URL(string: "https://example.org")))
    #expect(editor.form?.id == next.id)
    #expect(editor.testURL == url.absoluteString)
    #expect(editor.document.draft?.entries.first?.id == id)
    #expect(session.hasChanges)
    #expect(try loader.readConfiguration() == saved)
  }

  @Test
  func failedReadCanRecoverWithoutReplayingHistory() async throws {
    try FileManager.default.createDirectory(at: loader.fileURL, withIntermediateDirectories: true)
    try createChromeProfile()
    let session = SettingsSession()
    session.prepareRuleAddition(for: try #require(URL(string: "https://example.org")))
    await session.refreshEditor(loader: loader, detector: detector)
    guard case .failed = session.state else {
      Issue.record("An unreadable configuration should report a load failure.")
      return
    }

    try FileManager.default.removeItem(at: loader.fileURL)
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    #expect(editor.testURL.isEmpty)
    #expect(editor.form == nil)
    #expect(editor.document.draft?.configuration == .initial)
  }

  @Test
  func closedOrUnavailableEditorDoesNotPresentAStaleHistoryRequest() async throws {
    _ = try loader.load()
    let session = SettingsSession()
    let url = try #require(URL(string: "https://example.org"))
    session.prepareRuleAddition(for: url)
    session.resetEditor()
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    #expect(editor.testURL.isEmpty)
    session.prepareRuleAddition(for: url)
    await session.refreshEditor(loader: loader, detector: detector)
    #expect(editor.testURL == url.absoluteString)
    #expect(editor.form == nil)
  }

  @Test
  func switchingTabsPreservesDraftOrderEnabledStateAndTestURL() async throws {
    let saved = try loader.load()
    let session = SettingsSession()
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    let first = RoutingRule(pattern: "example.com", profile: "Default")
    let second = RoutingRule(pattern: "example.com/team/*", profile: "Work")
    editor.document.draft?.apply(first, to: nil)
    editor.document.draft?.apply(second, to: nil)
    let ids = try #require(editor.document.draft?.entries.map(\.id))
    editor.document.draft?[enabled: ids[0]] = false
    editor.document.draft?.move(from: [1], to: 0)
    editor.testURL = "https://example.com/team/item"

    session.tab = .general
    #expect(session.hasChanges)
    session.tab = .information
    #expect(try loader.readConfiguration() == saved)
    session.tab = .rules
    await session.refreshEditor(loader: loader, detector: detector)
    #expect(session.editor === editor)
    let draft = try #require(editor.document.draft)
    #expect(draft.entries.map(\.id) == [ids[1], ids[0]])
    #expect(draft.entries.map(\.rule.enabled) == [true, false])
    #expect(editor.testURL == "https://example.com/team/item")
    #expect(
      URLRouter(configuration: draft.configuration).resolve(
        try #require(URL(string: editor.testURL))) == "Work")
    try editor.document.save()
    #expect(!session.hasChanges)
    #expect(try loader.readConfiguration() == draft.configuration)
  }

  @Test
  func closingOrReloadingDropsThePreviewAndReadsFreshSettings() async throws {
    let saved = try loader.load()
    let session = SettingsSession()
    await session.refreshEditor(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    editor.testURL = "https://example.org"
    #expect(!session.hasChanges)
    let imported = Configuration(defaultProfile: "Work", rules: [])
    editor.document.preview(imported, message: "Import")
    session.tab = .information
    let external = Configuration(defaultProfile: "Other", rules: [])
    try loader.save(external, replacing: .saved(saved))
    session.tab = .rules
    await session.refreshEditor(loader: loader, detector: detector)
    #expect(editor.document.draft?.configuration == imported)
    #expect(editor.document.saveStatus == "Import")
    #expect(throws: (any Error).self) { try editor.document.save() }

    session.resetEditor()
    #expect(!session.hasChanges)
    #expect(session.editor == nil)
    await session.refreshEditor(loader: loader, detector: detector)
    let refreshed = try #require(session.editor)
    #expect(refreshed !== editor)
    #expect(refreshed.testURL.isEmpty)
    #expect(refreshed.document.saveStatus == "Saved")
    #expect(refreshed.document.draft?.configuration == external)
    #expect(editor.document.draft?.configuration == imported)
  }
}

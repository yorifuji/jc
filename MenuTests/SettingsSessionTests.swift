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
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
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

  @Test
  func historyStartsRuleAdditionBeforeOrAfterLoadingWithoutSaving() async throws {
    let saved = try loader.load()
    let profile = directory.appending(component: "Default")
    try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
    try Data().write(to: profile.appending(component: "Preferences"))
    try Data(#"{"profile":{"info_cache":{"Default":{"name":"Personal"}}}}"#.utf8)
      .write(to: directory.appending(component: "Local State"))

    let session = SettingsSession()
    let url = try #require(URL(string: "https://example.com/team/app?tab=1#readme"))
    session.tab = .information
    session.prepareRuleAddition(for: url)
    #expect(session.tab == .rules)
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    let first = try #require(editor.form)
    #expect(editor.testURL == url.absoluteString)
    #expect(first.patterns == ["example.com", "example.com/team/*", "example.com/team/app/*"])
    #expect(!session.hasChanges)

    editor.form = nil
    editor.document.draft?.apply(RoutingRule(pattern: "example.com", profile: "Default"), to: nil)
    let id = try #require(editor.document.draft?.entries.first?.id)
    session.tab = .general
    session.prepareRuleAddition(for: url)
    #expect(session.tab == .rules)
    let next = try #require(editor.form)
    #expect(next.id != first.id)
    #expect(next.patterns == first.patterns)
    session.prepareRuleAddition(for: try #require(URL(string: "https://example.org")))
    #expect(editor.form?.id == next.id)
    #expect(editor.testURL == url.absoluteString)
    #expect(editor.document.draft?.entries.first?.id == id)
    #expect(session.hasChanges)
    #expect(try loader.readConfiguration() == saved)
  }

  @Test
  func closedOrUnavailableEditorDoesNotPresentAStaleHistoryRequest() async throws {
    _ = try loader.load()
    let session = SettingsSession()
    let url = try #require(URL(string: "https://example.org"))
    session.prepareRuleAddition(for: url)
    session.resetEditor()
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    #expect(editor.testURL.isEmpty)
    session.prepareRuleAddition(for: url)
    #expect(editor.testURL == url.absoluteString)
    #expect(editor.form == nil)
  }

  @Test
  func switchingTabsPreservesDraftOrderEnabledStateAndTestURL() async throws {
    let saved = try loader.load()
    let session = SettingsSession()
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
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
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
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
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
    let editor = try #require(session.editor)
    editor.testURL = "https://example.org"
    #expect(!session.hasChanges)
    let imported = Configuration(defaultProfile: "Work", rules: [])
    editor.document.preview(imported, message: "Import")
    session.tab = .information
    let external = Configuration(defaultProfile: "Other", rules: [])
    try loader.save(external, replacing: .saved(saved))
    session.tab = .rules
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
    #expect(editor.document.draft?.configuration == imported)
    #expect(editor.document.saveStatus == "Import")
    #expect(throws: (any Error).self) { try editor.document.save() }

    session.resetEditor()
    #expect(!session.hasChanges)
    #expect(session.editor == nil)
    await session.loadEditorIfNeeded(loader: loader, detector: detector)
    let refreshed = try #require(session.editor)
    #expect(refreshed !== editor)
    #expect(refreshed.testURL.isEmpty)
    #expect(refreshed.document.saveStatus == "Saved")
    #expect(refreshed.document.draft?.configuration == external)
    #expect(editor.document.draft?.configuration == imported)
  }
}

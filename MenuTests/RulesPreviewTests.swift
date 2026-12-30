import Foundation
import JunctionCore
import Testing

struct RulesPreviewTests {
  @Test
  func previewTracksTheMatchingEntryAcrossMovesAndEdits() {
    let rule = RoutingRule(pattern: "example.com", profile: "Work")
    var draft = ConfigurationDraft(Configuration(defaultProfile: "Default", rules: [rule, rule]))
    let original = draft.entries[0].id
    let url = "https://example.com"
    func match() -> RulesPreview.Row? {
      RulesPreview(draft: draft, profiles: .success([])).result(for: url)
    }
    #expect(match()?.entry?.id == original)
    draft.move(from: [1], to: 0)
    #expect(match()?.entry?.id == draft.entries[0].id)
    draft[enabled: draft.entries[0].id] = false
    draft.apply(RoutingRule(pattern: "example.com", profile: "Home"), to: original)
    #expect(match()?.entry?.id == original)
    #expect(match()?.priority == 2)
    #expect(match()?.directory == "Home")
  }

  @Test
  func previewsRulesDefaultAndMissingProfiles() {
    let config = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "example.com", profile: "Work"),
        RoutingRule(pattern: "example.com", profile: "Absent"),
      ])
    let profiles: [ChromeProfile] = [
      ChromeProfile(directory: "Work", name: "Same", accountName: nil),
      ChromeProfile(directory: "Default", name: "Same", accountName: nil),
    ]
    let preview = RulesPreview(draft: ConfigurationDraft(config), profiles: .success(profiles))
    #expect(preview.rows.map(\.priority) == [1, 2])
    #expect(preview.rows[0].name == "Same")
    #expect(preview.rows[1].isMissing)
    #expect(preview.defaultRow.priority == nil)
    #expect(preview.result(for: "  https://example.com/path\n") == preview.rows[0])
    #expect(preview.result(for: "https://elsewhere.test") == preview.defaultRow)
    #expect(preview.defaultRow.name == "Same")
    #expect(preview.defaultRow.directory == "Default")
  }

  @Test
  func updatesWarningsAndURLTestAsRulesAreEditedAndReordered() {
    let general = RoutingRule(pattern: "github.com", profile: "Default")
    let specific = RoutingRule(pattern: "github.com/example-org/*", profile: "Work")
    var draft = ConfigurationDraft(
      Configuration(defaultProfile: "Default", rules: [general, specific]))
    let url = "https://github.com/example-org/app"
    func preview() -> RulesPreview {
      RulesPreview(draft: draft, profiles: .success([]))
    }

    #expect(preview().rows.map(\.warning) == [nil, .shadowed(by: 0)])
    #expect(preview().defaultRow.warning == nil)
    #expect(preview().result(for: url)?.directory == "Default")
    draft.move(from: [1], to: 0)
    #expect(preview().rows.map(\.warning) == [nil, nil])
    #expect(preview().result(for: url)?.directory == "Work")
    draft.defaultProfile = "Personal"
    #expect(preview().result(for: "https://elsewhere.test")?.directory == "Personal")

    draft.apply(specific, to: nil)
    #expect(preview().rows.last?.warning == .duplicate(of: 0))
    draft.apply(general, to: draft.entries[0].id)
    #expect(preview().rows.map(\.warning) == [nil, .duplicate(of: 0), .shadowed(by: 0)])
    draft.remove(draft.entries[0].id)
    #expect(preview().rows.map(\.warning) == [nil, .shadowed(by: 0)])
  }

  @Test
  func togglesRecomputeWarningsAndURLResultsWithoutChangingPriority() {
    let initial = Configuration(
      defaultProfile: "Other",
      rules: [
        RoutingRule(pattern: "example.com", profile: "Default"),
        RoutingRule(pattern: "example.com/org/*", profile: "Profile 3"),
      ])
    var draft = ConfigurationDraft(initial)
    let ids = draft.entries.map(\.id)
    let url = "https://example.com/org/repo"
    func preview() -> RulesPreview {
      RulesPreview(draft: draft, profiles: .success([]))
    }

    #expect(preview().enabledCount == 2)
    #expect(preview().rows[1].warning == .shadowed(by: 0))
    draft[enabled: ids[0]] = false
    #expect(preview().enabledCount == 1)
    #expect(draft.entries.map(\.id) == ids)
    #expect(preview().rows.map(\.warning) == [nil, nil])
    #expect(preview().result(for: url)?.priority == 2)
    draft[enabled: ids[1]] = false
    #expect(preview().enabledCount == 0)
    #expect(preview().result(for: url) == preview().defaultRow)
    draft[enabled: ids[0]] = true
    #expect(preview().rows[1].warning == nil)
    draft[enabled: ids[1]] = true
    #expect(draft.configuration == initial)
    #expect(preview().rows[1].warning == .shadowed(by: 0))
  }

  @Test
  func preservesPriorityWhenRulesAndDefaultShareADirectory() {
    let config = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "example.com/org/*", profile: "Default"),
        RoutingRule(pattern: "example.com", profile: "Default"),
        RoutingRule(pattern: "*.example.org", profile: "Profile 3"),
      ])
    let preview = RulesPreview(draft: ConfigurationDraft(config), profiles: .success([]))
    #expect(preview.result(for: "https://example.com/org/repo")?.priority == 1)
    #expect(preview.result(for: "https://example.com/other")?.priority == 2)
    #expect(preview.result(for: "https://docs.example.org")?.pattern == "*.example.org")
    #expect(preview.result(for: "https://docs.example.org")?.isMissing == true)
    #expect(preview.result(for: "https://example.org") == preview.defaultRow)
    #expect(preview.defaultRow.isMissing)
  }

  @Test(arguments: [
    "https://example.com:90000/team",
    "", "  ", "example.com", "https:///path", "ftp://example.com", "file:///tmp/sample",
  ])
  func rejectsInvalidInputInsteadOfShowingDefault(_ input: String) {
    let preview = RulesPreview(
      draft: ConfigurationDraft(Configuration(defaultProfile: "Default", rules: [])),
      profiles: .success([]))
    #expect(preview.result(for: input) == nil)
  }

  @Test
  func profileDetectionFailureDoesNotMarkProfilesMissing() {
    struct Failure: LocalizedError { var errorDescription: String? { "Detection failed" } }
    let config = Configuration(defaultProfile: "Default", rules: [])
    let preview = RulesPreview(draft: ConfigurationDraft(config), profiles: .failure(Failure()))
    #expect(preview.profileError == "Detection failed")
    #expect(!preview.defaultRow.isMissing)
    #expect(preview.result(for: "https://example.com") == preview.defaultRow)
  }
}

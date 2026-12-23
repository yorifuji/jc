import Foundation
import JunctionCore
import Testing

struct RulesPreviewTests {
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
    #expect(preview.rows.map(\.row.priority) == [1, 2])
    #expect(preview.rows[0].row.name == "Same")
    #expect(preview.rows[1].row.isMissing)
    #expect(preview.defaultRow.priority == nil)
    #expect(preview.result(for: "  https://example.com/path\n") == preview.rows[0].row)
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

    #expect(preview().rows.map(\.row.warning) == [nil, .shadowed(by: 0)])
    #expect(preview().defaultRow.warning == nil)
    #expect(preview().result(for: url)?.directory == "Default")
    draft.move(from: [1], to: 0)
    #expect(preview().rows.map(\.row.warning) == [nil, nil])
    #expect(preview().result(for: url)?.directory == "Work")

    draft.apply(specific, to: nil)
    #expect(preview().rows.last?.row.warning == .duplicate(of: 0))
    draft.apply(general, to: draft.entries[0].id)
    #expect(preview().rows.map(\.row.warning) == [nil, .duplicate(of: 0), .shadowed(by: 0)])
    draft.remove(draft.entries[0].id)
    #expect(preview().rows.map(\.row.warning) == [nil, .shadowed(by: 0)])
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

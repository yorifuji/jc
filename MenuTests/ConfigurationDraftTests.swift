import JunctionCore
import Testing

struct ConfigurationDraftTests {
  private let first = RoutingRule(pattern: "example.com/org/*", profile: "Profile 3")
  private let second = RoutingRule(pattern: "example.com", profile: "Default")

  @Test
  func editsDuplicateRulesByIdentityAndTracksRevertedChanges() {
    let initial = Configuration(defaultProfile: "Default", rules: [first, first])
    var draft = ConfigurationDraft(initial)
    let ids = draft.entries.map(\.id)
    #expect(ids[0] != ids[1])

    draft.apply(second, to: ids[1])
    #expect(draft.entries.map(\.id) == ids)
    #expect(draft.configuration.rules == [first, second])

    draft.remove(ids[1])
    draft.apply(first, to: nil)
    #expect(draft.entries[0].id == ids[0])
    #expect(draft.entries[1].id != ids[1])
    #expect(draft.configuration == initial)
  }

  @Test
  func previewsReorderedRulesAndDefaultBeforeSaving() {
    let initial = Configuration(defaultProfile: "Default", rules: [first, second])
    var draft = ConfigurationDraft(initial)
    let ids = draft.entries.map(\.id)
    let url = "https://example.com/org/repo"
    func preview() -> RulesPreview {
      RulesPreview(draft: draft, profiles: .success([]))
    }

    #expect(preview().result(for: url)?.directory == "Profile 3")
    draft.move(from: [1], to: 0)
    #expect(draft.entries.map(\.id) == [ids[1], ids[0]])
    #expect(preview().rows.map(\.entry.id) == [ids[1], ids[0]])
    #expect(preview().result(for: url)?.directory == "Default")
    draft.move(from: [0], to: 2)
    #expect(draft.configuration == initial)
    draft.defaultProfile = "Profile 2"
    #expect(preview().result(for: "https://elsewhere.test")?.directory == "Profile 2")
  }

  @Test
  func toggleFollowsTheRuleAfterMovingAndIgnoresDeletedIDs() {
    var draft = ConfigurationDraft(
      Configuration(defaultProfile: "Default", rules: [first, second]))
    let id = draft.entries[0].id
    draft.move(from: [0], to: 2)
    draft[enabled: id] = false
    #expect(!draft[enabled: id])
    #expect(draft.entries[0].rule == second)
    draft.remove(id)
    draft[enabled: id] = true
    #expect(!draft[enabled: id])
    #expect(draft.configuration.rules == [second])
  }

  @Test
  func togglesRecomputeWarningsAndURLResultsWithoutChangingPriority() {
    let initial = Configuration(defaultProfile: "Other", rules: [second, first])
    var draft = ConfigurationDraft(initial)
    let ids = draft.entries.map(\.id)
    let url = "https://example.com/org/repo"
    func preview() -> RulesPreview {
      RulesPreview(draft: draft, profiles: .success([]))
    }

    #expect(preview().enabledCount == 2)
    #expect(preview().rows[1].row.warning == .shadowed(by: 0))
    draft[enabled: ids[0]] = false
    #expect(preview().enabledCount == 1)
    #expect(draft.entries.map(\.id) == ids)
    #expect(preview().rows.map(\.row.warning) == [nil, nil])
    #expect(preview().result(for: url)?.priority == 2)
    draft[enabled: ids[1]] = false
    #expect(preview().enabledCount == 0)
    #expect(preview().result(for: url) == preview().defaultRow)
    draft[enabled: ids[0]] = true
    #expect(preview().rows[1].row.warning == nil)
    draft[enabled: ids[1]] = true
    #expect(draft.configuration == initial)
    #expect(preview().rows[1].row.warning == .shadowed(by: 0))
  }
}

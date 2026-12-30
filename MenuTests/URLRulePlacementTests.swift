import Foundation
import JunctionCore
import Testing

struct URLRulePlacementTests {
  private let team = RoutingRule(pattern: "docs.example.com/Team/*", profile: "Work")

  @Test
  func invalidDraftPatternCannotShadowRouteOrMoveAnotherRule() throws {
    let incomplete = RoutingRule(pattern: "docs.example.com/Team", profile: "Other")
    let configuration = Configuration(defaultProfile: "Default", rules: [incomplete, team])
    let url = try #require(URL(string: "https://docs.example.com/Team/repo"))
    #expect(!incomplete.hasValidPattern)
    #expect(URLRouter(configuration: configuration).resolve(url) == "Work")
    #expect(configuration.ruleWarnings == [nil, nil])
    let draft = ConfigurationDraft(Configuration(defaultProfile: "Default", rules: [incomplete]))
    #expect(draft.placement(forURLRule: team) == .append)
  }

  @Test
  @MainActor
  func insertsBeforeTheFirstCoveringRuleAndOnlySavesOnRequest() throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let loader = ConfigurationLoader(fileURL: directory.appending(component: "config.json"))
    let original = try loader.load()
    let rules = [
      RoutingRule(pattern: "other.example.com", profile: "Other"),
      RoutingRule(pattern: "*.example.com", profile: "Default", enabled: false),
      RoutingRule(pattern: "*.example.com", profile: "Personal"),
      RoutingRule(pattern: "docs.example.com", profile: "Personal"),
    ]
    let initial = Configuration(defaultProfile: "Default", rules: rules)
    try loader.save(initial, replacing: .saved(original))
    var document = try ConfigurationDocument(loader: loader)
    let draft = try #require(document.draft)
    let ids = draft.entries.map(\.id)
    let input = "https://docs.example.com/Team/repo?tab=files#usage"
    let suggestions = try #require(URLRuleSuggestions(input: input))
    #expect(suggestions.patterns.contains(team.pattern))
    #expect(draft.placement(forURLRule: team) == .before(index: 2))

    let form = RuleForm(draft, mode: .fromURL(suggestions.patterns))
    #expect(form.pattern == "docs.example.com/Team/repo/*")
    #expect(form.profile == initial.defaultProfile)
    form.pattern = team.pattern
    form.profile = team.profile
    var updated = draft
    form.apply(to: &updated)
    document.draft = updated
    #expect(document.hasChanges)
    #expect(updated.entries.map(\.rule) == [rules[0], rules[1], team, rules[2], rules[3]])
    #expect(updated.entries.filter { $0.rule != team }.map(\.id) == ids)
    let preview = RulesPreview(draft: updated, profiles: .success([]))
    #expect(preview.result(for: input)?.priority == 3)
    #expect(preview.result(for: input)?.directory == "Work")
    #expect(preview.result(for: "https://docs.example.com/Other")?.directory == "Personal")
    #expect(try loader.load() == initial)
    try document.save()
    #expect(try loader.load() == updated.configuration)
    #expect(!document.hasChanges)
  }

  @Test(arguments: [true, false])
  func recognizesDuplicateEvenBelowABroaderRule(enabled: Bool) {
    let initial = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "*.example.com", profile: "Personal"),
        RoutingRule(pattern: "DOCS.EXAMPLE.COM./Team/*", profile: "Other", enabled: enabled),
      ])
    var draft = ConfigurationDraft(initial)
    #expect(draft.placement(forURLRule: team) == .duplicate(index: 1, enabled: enabled))
    draft.addFromURL(team)
    #expect(draft.configuration == initial)
  }

  @Test
  func treatsEquivalentDomainsAsDuplicatesAndKeepsPathsCaseSensitive() {
    let initial = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "EXAMPLE.COM./*", profile: "Other"),
        RoutingRule(pattern: "docs.example.com/team/*", profile: "Other"),
        RoutingRule(pattern: "*.example.com", profile: "Other", enabled: false),
      ])
    var draft = ConfigurationDraft(initial)
    let domain = RoutingRule(pattern: "example.com", profile: "Default")
    #expect(draft.placement(forURLRule: domain) == .duplicate(index: 0, enabled: true))
    #expect(draft.placement(forURLRule: team) == .append)
    draft.addFromURL(team)
    #expect(draft.entries.last?.rule == team)
  }

  @Test
  @MainActor
  func preservesNarrowerExceptionsAndManualAppendOrder() {
    let specific = RoutingRule(pattern: "docs.example.com/Team/repo/*", profile: "Other")
    let general = RoutingRule(pattern: "docs.example.com", profile: "Default")
    var draft = ConfigurationDraft(
      Configuration(defaultProfile: "Default", rules: [specific, general]))
    draft.addFromURL(team)
    #expect(draft.entries.map(\.rule) == [specific, team, general])
    let fromURL = RuleForm(draft, mode: .fromURL([team.pattern]))
    fromURL.apply(to: &draft)
    #expect(draft.entries.map(\.rule) == [specific, team, general])

    let manual = RuleForm(draft, mode: .add)
    #expect(manual.pattern.isEmpty)
    #expect(manual.profile == draft.defaultProfile)
    manual.pattern = "  " + team.pattern + "  "
    manual.profile = team.profile
    manual.apply(to: &draft)
    #expect(draft.entries.map(\.rule) == [specific, team, general, team])
  }
}

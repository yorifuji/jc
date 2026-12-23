import JunctionCore
import Testing

@Suite
struct RuleWarningTests {
  @Test
  func reportsFirstEarlierRuleThatCoversAllURLs() {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "*.example.com/team/*", profile: "One"),
        RoutingRule(pattern: "a.example.com/team/project/*", profile: "Two"),
        RoutingRule(pattern: "a.example.com/team/*", profile: "Three"),
        RoutingRule(pattern: "a.example.com/team/*", profile: "Four"),
      ])

    #expect(
      configuration.ruleWarnings == [
        nil,
        .shadowed(by: 0),
        .shadowed(by: 0),
        .shadowed(by: 0),
      ])
  }

  @Test
  func recognizesHostAndHostWildcardAsEquivalent() {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "EXAMPLE.com.", profile: "One"),
        RoutingRule(pattern: "example.com/*", profile: "Two"),
      ])

    #expect(configuration.ruleWarnings == [nil, .duplicate(of: 0)])
  }

  @Test
  func wildcardOnlyCoversSubdomainsAndLongerPathComponents() {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "*.café.résumé/team/*", profile: "One"),
        RoutingRule(pattern: "café.résumé/team/project/*", profile: "Two"),
        RoutingRule(pattern: "*.sub.café.résumé/team/project/*", profile: "Three"),
        RoutingRule(pattern: "*.sub.café.résumé/team-old/*", profile: "Four"),
      ])

    #expect(configuration.ruleWarnings == [nil, nil, .shadowed(by: 0), nil])
  }

  @Test
  func profileDoesNotAffectDuplicateWarningsAndPathCaseIsSignificant() {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "example.com/Team/*", profile: "One"),
        RoutingRule(pattern: "example.com/team/*", profile: "Two"),
        RoutingRule(pattern: "example.com/Team/*", profile: "Three"),
      ])

    #expect(configuration.ruleWarnings == [nil, nil, .duplicate(of: 0)])
  }

  @Test
  func exactHostDoesNotCoverWildcardAndInternationalizedHostsNormalizeEqually() {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "café.résumé", profile: "One"),
        RoutingRule(pattern: "*.café.résumé", profile: "Two"),
        RoutingRule(pattern: "café.résumé", profile: "Three"),
        RoutingRule(pattern: "xn--caf-dma.xn--rsum-bpad", profile: "Four"),
      ])

    #expect(configuration.ruleWarnings == [nil, nil, .duplicate(of: 0), .duplicate(of: 0)])
  }
}

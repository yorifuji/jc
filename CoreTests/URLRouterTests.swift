import Foundation
import JunctionCore
import Testing

struct URLRouterTests {
  private func makeRouter(_ rules: RoutingRule...) -> URLRouter {
    URLRouter(configuration: Configuration(defaultProfile: "Default", rules: rules))
  }

  @Test(arguments: [
    ("https://EXAMPLE.COM./path", "Work"),
    ("http://example.com:8080/a?b=1#c", "Work"),
    ("https://example.com@other.test/?q=example.com", "Default"),
    ("https://sub.example.com", "Default"),
  ])
  func exactHostIsCaseInsensitiveAndIgnoresTrailingDot(_ input: String, _ expected: String) throws {
    let router = makeRouter(RoutingRule(pattern: "example.com", profile: "Work"))
    #expect(router.resolve(try #require(URL(string: input))) == expected)
  }

  @Test(arguments: [
    "https://docs.café.résumé/",
    "https://docs.xn--caf-dma.xn--rsum-bpad/",
    "https://docs.caf%C3%A9.r%C3%A9sum%C3%A9/team",
  ])
  func matchesInternationalizedDomains(_ input: String) throws {
    let router = makeRouter(RoutingRule(pattern: "*.café.résumé", profile: "Profile 1"))
    #expect(router.resolve(try #require(URL(string: input))) == "Profile 1")
  }

  @Test(arguments: [
    ("https://a.example.com", "Work"),
    ("https://deep.a.example.com", "Work"),
    ("https://example.com", "Default"),
    ("https://.example.com", "Default"),
    ("https://notexample.com", "Default"),
  ])
  func wildcardMatchesSubdomainsAtAnyDepthButNotParent(_ input: String, _ expected: String) throws {
    let router = makeRouter(RoutingRule(pattern: "*.example.com", profile: "Work"))
    #expect(router.resolve(try #require(URL(string: input))) == expected)
  }

  @Test(arguments: [
    ("https://EXAMPLE.COM/team", "Default"),
    ("https://a.example.com/team/", "Work"),
    ("https://a.example.com/team/project/deep", "Work"),
    ("https://a.example.com/Team/project", "Default"),
    ("https://a.example.com/team-other", "Default"),
    ("https://other.test/team", "Default"),
    ("https://a.example.com/other?next=/team", "Default"),
    ("https://a.example.com/team%2Fproject", "Default"),
  ])
  func matchesPathPrefixesWithoutMatchingSimilarPathsOrEncodedSlashes(
    _ input: String, _ expected: String
  ) throws {
    let router = makeRouter(RoutingRule(pattern: "*.example.com/team/*", profile: "Work"))
    #expect(router.resolve(try #require(URL(string: input))) == expected)
  }

  @Test(arguments: [
    ("https://EXAMPLE.COM/team", "Team"),
    ("https://example.com/team/repo/pull/1?x=1#review", "Team"),
    ("https://example.com/te%61m/project", "Team"),
    ("https://example.com/team-old/repo", "Other"),
    ("https://example.com/team/%2E%2E/other", "Other"),
    ("https://example.com/team/../other", "Other"),
    ("https://example.com/another/team", "Other"),
    ("https://sub.example.com/team/repo", "Default"),
  ])
  func matchesOrganizationAndDescendantsBeforeHostRule(_ input: String, _ expected: String) throws {
    let router = makeRouter(
      RoutingRule(pattern: "example.com/team/*", profile: "Team"),
      RoutingRule(pattern: "example.com", profile: "Other"))
    #expect(router.resolve(try #require(URL(string: input))) == expected)
  }

  @Test(
    arguments: [
      ("https://a.example.com", "First"),
      ("https://a.example.com:0/", "First"),
      ("https://a.example.com:65535/", "First"),
      ("https://a.example.com:65536/", nil),
      ("https://a.example.com:99999999999999999999999/", nil),
      ("ftp://example.com", nil),
      ("mailto:user@example.com", nil),
      ("https:///path", nil),
    ] as [(String, String?)])
  func firstMatchingRuleWinsAndOnlyHTTPProtocolsAreRouted(_ input: String, _ expected: String?)
    throws
  {
    let router = makeRouter(
      RoutingRule(pattern: "*.example.com", profile: "First"),
      RoutingRule(pattern: "a.example.com", profile: "Second"))
    #expect(router.resolve(try #require(URL(string: input))) == expected)
  }

  @Test
  func decisionDistinguishesFirstMatchFromDefaultAndUnsupportedURL() throws {
    let rule = RoutingRule(pattern: "example.com", profile: "Work")
    let router = makeRouter(rule, rule)
    let match = router.decision(for: try #require(URL(string: "https://example.com")))
    let fallback = router.decision(for: try #require(URL(string: "https://other.test")))
    #expect(match?.profile == "Work")
    #expect(match?.ruleIndex == 0)
    #expect(fallback?.profile == "Default")
    #expect(fallback?.ruleIndex == nil)
    #expect(router.decision(for: try #require(URL(string: "ftp://example.com"))) == nil)
  }
}

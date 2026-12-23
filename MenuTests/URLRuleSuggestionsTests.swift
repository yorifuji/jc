import Foundation
import JunctionCore
import Testing

struct URLRuleSuggestionsTests {
  @Test(arguments: [
    (
      "https://github.com/example-org/app?tab=readme#usage",
      ["github.com", "github.com/example-org/*", "github.com/example-org/app/*"]
    ),
    (
      "  HTTP://user:pass@EXAMPLE.com.:8080/Team/?token=secret#note\n",
      ["example.com", "example.com/Team/*"]
    ),
    ("https://www.example.com", ["www.example.com"]),
    ("https://localhost:3000/", ["localhost"]),
    (
      "https://café.résumé/résumé",
      ["xn--caf-dma.xn--rsum-bpad", "xn--caf-dma.xn--rsum-bpad/résumé/*"]
    ),
    (
      "https://caf%C3%A9.r%C3%A9sum%C3%A9/team",
      ["xn--caf-dma.xn--rsum-bpad", "xn--caf-dma.xn--rsum-bpad/team/*"]
    ),
    (
      "https://caf%C3%A9.r%C3%A9sum%C3%A9/résumé",
      ["xn--caf-dma.xn--rsum-bpad", "xn--caf-dma.xn--rsum-bpad/résumé/*"]
    ),
    (
      "https://xn--caf-dma.xn--rsum-bpad/résumé",
      ["xn--caf-dma.xn--rsum-bpad", "xn--caf-dma.xn--rsum-bpad/résumé/*"]
    ),
    ("https://example.com/r%C3%A9sum%C3%A9", ["example.com", "example.com/résumé/*"]),
    (
      "https://example.com/a/../b/./c/%2E%2E/d",
      ["example.com", "example.com/b/*", "example.com/b/d/*"]
    ),
    ("https://example.com/x/a%2Fb/c", ["example.com", "example.com/x/*"]),
    ("https://example.com/x//c", ["example.com", "example.com/x/*"]),
    ("https://example.com/a%20b/c", ["example.com"]),
    ("https://example.com/x/%2A", ["example.com", "example.com/x/*"]),
    ("https://example.com/x/%00y", ["example.com", "example.com/x/*"]),
    ("https://example.com/x/%E2%80%8B/y", ["example.com", "example.com/x/*"]),
  ])
  func suggestsOnlyValidPatternsMatchingTheInput(_ input: String, _ expected: [String]) throws {
    let suggestions = try #require(URLRuleSuggestions(input: input))
    let patterns = suggestions.patterns
    #expect(patterns == expected)
    let url = try #require(URL(string: input.trimmingCharacters(in: .whitespacesAndNewlines)))
    for pattern in patterns {
      let rule = RoutingRule(pattern: pattern, profile: "Work")
      #expect(rule.hasValidPattern)
      let router = URLRouter(configuration: Configuration(defaultProfile: "Other", rules: [rule]))
      #expect(router.resolve(url) == "Work")
    }
  }

  @Test(arguments: [30, 31, 32, 2_000])
  func boundsDeepPathsAndKeepsTheMostSpecificValidChoice(_ depth: Int) throws {
    let host = "example.com"
    let path = String(repeating: "/a", count: depth)
    let input = "https://" + host + path + "/%2F/ignored"
    let patterns = try #require(URLRuleSuggestions(input: input)).patterns
    #expect(patterns.count == min(depth + 1, 32))
    #expect(patterns.first == host)
    #expect(patterns[1] == "example.com/a/*")
    #expect(patterns.last == host + path + "/*")
    #expect(Set(patterns).count == patterns.count)
  }

  @Test(arguments: [
    "", "  ", "example.com", "https:///path", "ftp://example.com", "file:///tmp/sample",
    "https://*.example.com/test", "https://[::1]/test", "https://bad_host.example",
    "https://example.com../", "https://example.com:90000/team",
  ])
  func rejectsUnsupportedInput(_ input: String) {
    #expect(URLRuleSuggestions(input: input) == nil)
  }
}

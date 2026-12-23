import Foundation
import JunctionCore

struct URLRuleSuggestions: Sendable {
  private let source: RoutingURL

  init?(input: String) {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URL(string: value), let target = RoutingURL(url) else { return nil }
    let host = target.host
    guard !host.hasSuffix("."), !host.contains("*"), !host.contains("/"),
      RoutingRule(pattern: host, profile: "").hasValidPattern
    else { return nil }
    source = target
  }

  // Wait until the add sheet opens to enumerate path levels while the user types.
  var patterns: [String] {
    // Split before decoding and resolve .. just as URLRouter does.
    // Stop before %2F or empty components because skipping them could match a different URL.
    let segments = source.pathSegments.prefix(while: RoutingRule.isValidPathSegment)
    // Bound the number of prefixes while keeping the host and the most specific choice.
    let maxPatterns = 32
    var result = [source.host]
    var prefix = source.host
    for segment in segments.prefix(maxPatterns - 2) {
      prefix += "/" + segment
      result.append(prefix + "/*")
    }
    if segments.count > maxPatterns - 2 {
      result.append(source.host + "/" + segments.joined(separator: "/") + "/*")
    }
    return result
  }
}

package enum RuleWarning: Equatable, Sendable {
  case duplicate(of: Int)
  case shadowed(by: Int)
}

extension Configuration {
  package var ruleWarnings: [RuleWarning?] {
    let scopes = rules.map { $0.enabled ? RuleScope($0) : nil }
    return scopes.indices.map { index in
      guard let current = scopes[index] else { return nil }
      guard let first = scopes[..<index].firstIndex(where: { $0?.covers(current) == true }) else {
        return nil
      }
      return scopes[first] == current ? .duplicate(of: first) : .shadowed(by: first)
    }
  }
}

package struct RuleScope: Equatable, Sendable {
  let domain: String
  let isWildcard: Bool
  let path: ArraySlice<String>

  package init(_ rule: RoutingRule) {
    domain = rule.domain
    isWildcard = rule.isWildcard
    path = rule.pathPattern.dropLast()
  }

  init(_ url: RoutingURL) {
    domain = url.host
    isWildcard = false
    path = url.pathSegments[...]
  }

  package func covers(_ other: Self) -> Bool {
    guard other.path.starts(with: path) else { return false }
    // Exact and wildcard patterns for the same domain have disjoint scopes.
    if domain == other.domain { return isWildcard == other.isWildcard }
    return isWildcard && other.domain.utf8.count > domain.utf8.count + 1
      && other.domain.hasSuffix("." + domain)
  }
}

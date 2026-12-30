import Foundation

package struct RuleScope: Equatable, Sendable {
  let domain: String
  let isWildcard: Bool
  let path: ArraySlice<String>

  init?(pattern: String) {
    let parts = pattern.components(separatedBy: "/")
    let host = parts[0]
    isWildcard = host.hasPrefix("*.")
    domain = Self.normalizedHost(isWildcard ? String(host.dropFirst(2)) : host)
    guard Self.isValidDomain(domain) else { return nil }
    let suffix = parts.dropFirst()
    guard suffix.isEmpty || suffix.last == "*" else { return nil }
    path = suffix.dropLast()
    guard path.allSatisfy(Self.isValidPathSegment) else { return nil }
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

  static func normalizedHost(_ host: String) -> String {
    // Normalize percent-encoded internationalized domains to the same ASCII form as rules.
    let ascii: String
    if host.utf8.allSatisfy({ $0 < 128 }) {
      ascii = host
    } else {
      var components = URLComponents()
      components.host = host
      ascii = components.url?.host() ?? ""
    }
    let value = ascii.lowercased()
    return value.hasSuffix(".") ? String(value.dropLast()) : value
  }

  package static func isValidPathSegment(_ segment: String) -> Bool {
    !segment.isEmpty && segment != "." && segment != ".."
      && !segment.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
      && !segment.contains(where: { "*?#%\\/".contains($0) || $0.isWhitespace })
  }

  package static func isValidDomain(_ host: String) -> Bool {
    guard !host.isEmpty, host.utf8.count <= 253 else { return false }
    return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
      guard !label.isEmpty, label.utf8.count <= 63,
        label.first != "-", label.last != "-"
      else { return false }
      return label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
  }
}

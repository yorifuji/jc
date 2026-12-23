import Foundation

public struct RoutingRule: Codable, Equatable, Sendable {
  public let pattern: String
  public let profile: String
  public let enabled: Bool

  public init(pattern: String, profile: String, enabled: Bool = true) {
    self.pattern = pattern
    self.profile = profile
    self.enabled = enabled
  }

  private enum CodingKeys: String, CodingKey {
    case pattern
    case profile
    case enabled
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.checkedContainer(keyedBy: CodingKeys.self)
    pattern = try container.decode(String.self, forKey: .pattern)
    profile = try container.decode(String.self, forKey: .profile)
    enabled =
      try container.contains(.enabled) ? container.decode(Bool.self, forKey: .enabled) : true
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(pattern, forKey: .pattern)
    try container.encode(profile, forKey: .profile)
    if !enabled {
      try container.encode(false, forKey: .enabled)
    }
  }

  var pathPattern: ArraySlice<String> {
    pattern.components(separatedBy: "/").dropFirst()
  }

  var isWildcard: Bool { pattern.hasPrefix("*.") }

  var domain: String {
    let host = pattern.prefix { $0 != "/" }
    return Self.normalizedHost(String(isWildcard ? host.dropFirst(2) : host))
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

  package var hasValidPattern: Bool {
    let path = pathPattern
    if !path.isEmpty {
      guard path.last == "*", path.dropLast().allSatisfy(Self.isValidPathSegment) else {
        return false
      }
    }
    let host = domain
    guard !host.isEmpty, host.utf8.count <= 253 else { return false }
    return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { label in
      guard !label.isEmpty, label.utf8.count <= 63,
        label.first != "-", label.last != "-"
      else { return false }
      return label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }
  }
}

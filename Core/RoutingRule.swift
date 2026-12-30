import Foundation

public struct RoutingRule: Codable, Equatable, Sendable {
  public let pattern: String
  public let profile: String
  public let enabled: Bool
  package let scope: RuleScope?

  package var hasValidPattern: Bool { scope != nil }

  public init(pattern: String, profile: String, enabled: Bool = true) {
    self.pattern = pattern
    self.profile = profile
    self.enabled = enabled
    scope = RuleScope(pattern: pattern)
  }

  private enum CodingKeys: String, CodingKey {
    case pattern
    case profile
    case enabled
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.checkedContainer(keyedBy: CodingKeys.self)
    self.init(
      pattern: try container.decode(String.self, forKey: .pattern),
      profile: try container.decode(String.self, forKey: .profile),
      enabled: try container.contains(.enabled)
        ? container.decode(Bool.self, forKey: .enabled) : true)
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(pattern, forKey: .pattern)
    try container.encode(profile, forKey: .profile)
    if !enabled {
      try container.encode(false, forKey: .enabled)
    }
  }
}

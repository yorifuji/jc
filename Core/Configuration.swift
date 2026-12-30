import Foundation

public struct Configuration: Codable, Equatable, Sendable {
  package static let initial = Configuration(defaultProfile: "Default", rules: [])

  public let defaultProfile: String
  public let rules: [RoutingRule]

  public init(defaultProfile: String, rules: [RoutingRule]) {
    self.defaultProfile = defaultProfile
    self.rules = rules
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.checkedContainer(keyedBy: CodingKeys.self)
    defaultProfile = try container.decode(String.self, forKey: .defaultProfile)
    rules = try container.decode([RoutingRule].self, forKey: .rules)
  }
}

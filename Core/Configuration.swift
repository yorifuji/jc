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
    try validate()
  }

  func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(self)
  }

  static func decode(_ data: Data) throws -> Configuration {
    do {
      return try JSONDecoder().decode(Configuration.self, from: data)
    } catch let error as ConfigurationFormatError {
      throw error
    } catch {
      throw ConfigurationFormatError.invalidJSON
    }
  }

  func validate() throws {
    guard Self.isSafeProfile(defaultProfile) else {
      throw ConfigurationFormatError.invalidProfile
    }
    for rule in rules {
      guard Self.isSafeProfile(rule.profile) else { throw ConfigurationFormatError.invalidProfile }
      guard rule.hasValidPattern else {
        throw ConfigurationFormatError.invalidPattern(rule.pattern)
      }
    }
  }

  package static func isSafeProfile(_ profile: String) -> Bool {
    guard !profile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      profile != ".", profile != ".."
    else { return false }
    return !profile.contains("/") && !profile.contains("\\")
      && profile.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
  }
}

private enum ConfigurationFormatError: LocalizedError {
  case invalidJSON
  case unknownKey(String, ruleIndex: Int?)
  case invalidProfile
  case invalidPattern(String)

  var errorDescription: String? {
    switch self {
    case .invalidJSON:
      String(localized: "The configuration file contains invalid JSON or has an unexpected format.")
    case .unknownKey(let key, let index):
      if let index {
        if key == "enable" {
          String(
            localized: "Rule \(index + 1) contains the unknown key “\(key)”. Use “enabled” instead."
          )
        } else {
          String(
            localized: "Rule \(index + 1) contains the unknown key “\(key)”. Check the key name.")
        }
      } else {
        String(
          localized: "The configuration contains the unknown key “\(key)”. Check the key name.")
      }
    case .invalidProfile: String(localized: "Check the profile directory name.")
    case .invalidPattern(let pattern):
      String(localized: "“\(pattern)” is not a valid domain pattern.")
    }
  }
}

private struct JSONKey: CodingKey {
  let stringValue: String
  var intValue: Int? { nil }

  init(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { return nil }
}

extension Decoder {
  func checkedContainer<Key: CodingKey>(
    keyedBy type: Key.Type
  ) throws -> KeyedDecodingContainer<Key> {
    // Decoding normally ignores keys that cannot be converted to CodingKeys.
    let keys = try container(keyedBy: JSONKey.self).allKeys
    if let unknown = keys.first(where: { Key(stringValue: $0.stringValue) == nil }) {
      throw ConfigurationFormatError.unknownKey(
        unknown.stringValue, ruleIndex: codingPath.last?.intValue)
    }
    return try container(keyedBy: type)
  }
}

import Foundation

public struct ConfigurationLoader: Sendable {
  public let fileURL: URL

  public static let standard = ConfigurationLoader(
    fileURL: URL.applicationSupportDirectory.appending(
      path: "\(AppIdentity.dispatcherName)/config.json"))

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  package var backupURL: URL { fileURL.appendingPathExtension("bak") }

  public func load() throws -> Configuration {
    try loadIfPresent() ?? createInitialConfiguration()
  }

  package func loadIfPresent() throws -> Configuration? {
    if let data = try readDataIfPresent() {
      return try Self.decodeAndValidate(data)
    }
    // Keep incoming links from using the initial configuration during recovery.
    if try backupExists() { throw ConfigurationError.recoveryRequired }
    return nil
  }

  private func readDataIfPresent() throws -> Data? {
    do {
      return try Data(contentsOf: fileURL)
    } catch CocoaError.fileReadNoSuchFile {
      return nil
    } catch {
      throw ConfigurationError.readFailed
    }
  }

  package func readConfiguration() throws -> Configuration {
    guard let configuration = try loadIfPresent() else {
      throw ConfigurationError.configurationMissing
    }
    return configuration
  }

  package func exportSaved(to destination: URL) throws {
    let target = destination.standardizedFileURL.resolvingSymlinksInPath()
    guard
      ![fileURL, backupURL].contains(where: {
        $0.standardizedFileURL.resolvingSymlinksInPath() == target
      })
    else {
      throw ConfigurationError.protectedDestination
    }
    let configuration = try readConfiguration()
    do {
      try Self.encode(configuration).write(to: destination, options: .atomic)
    } catch {
      throw ConfigurationError.exportFailed
    }
  }

  package enum FileState: Equatable, Sendable {
    case saved(Configuration)
    case missing
    case invalid(Data, String)
  }

  package func stateForEditing() throws -> FileState {
    guard let data = try readDataIfPresent() else { return .missing }
    do {
      return .saved(try Self.decodeAndValidate(data))
    } catch {
      // Detect external changes even when recovering a damaged configuration.
      return .invalid(data, error.localizedDescription)
    }
  }

  package func save(_ configuration: Configuration, replacing original: FileState) throws {
    try Self.validate(configuration)
    let unchanged: Bool
    if case .invalid(let data, _) = original {
      // Compare only the original bytes during recovery. Unknown keys can be reported in any order.
      unchanged = try readDataIfPresent() == data
    } else {
      unchanged = try stateForEditing() == original
    }
    guard unchanged else { throw ConfigurationError.configurationChanged }
    guard original != .saved(configuration) else { return }

    do {
      let data = try Self.encode(configuration)
      switch original {
      case .saved:
        try replaceWithBackup(data)
      case .missing:
        try FileManager.default.createDirectory(
          at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .withoutOverwriting)
      case .invalid:
        // Keep the good backup used for recovery instead of replacing it with corrupt data.
        try data.write(to: fileURL, options: .atomic)
      }
    } catch let error as ConfigurationError {
      throw error
    } catch {
      throw ConfigurationError.saveFailed
    }
  }

  private func backupExists() throws -> Bool {
    do {
      let attributes = try FileManager.default.attributesOfItem(
        atPath: backupURL.path(percentEncoded: false))
      guard attributes[.type] as? FileAttributeType == .typeRegular else {
        throw ConfigurationError.backupFailed
      }
      return true
    } catch CocoaError.fileReadNoSuchFile {
      // There is no backup yet on the first save.
      return false
    }
  }

  private func replaceWithBackup(_ data: Data) throws {
    let manager = FileManager.default
    let directory = fileURL.deletingLastPathComponent()
    let temporary = directory.appending(component: ".\(UUID().uuidString).tmp")
    _ = try backupExists()
    try data.write(to: temporary, options: .withoutOverwriting)
    defer { try? manager.removeItem(at: temporary) }
    _ = try manager.replaceItemAt(
      fileURL, withItemAt: temporary, backupItemName: backupURL.lastPathComponent,
      options: .withoutDeletingBackupItem)
  }

  private static func encode(_ configuration: Configuration) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(configuration)
  }

  private static func decodeAndValidate(_ data: Data) throws -> Configuration {
    let configuration: Configuration
    do {
      configuration = try JSONDecoder().decode(Configuration.self, from: data)
    } catch let error as ConfigurationError {
      throw error
    } catch {
      throw ConfigurationError.invalidJSON
    }
    try validate(configuration)
    return configuration
  }

  private static func validate(_ configuration: Configuration) throws {
    guard isSafeProfile(configuration.defaultProfile) else {
      throw ConfigurationError.invalidProfile
    }
    for rule in configuration.rules {
      guard isSafeProfile(rule.profile) else { throw ConfigurationError.invalidProfile }
      guard rule.hasValidPattern else { throw ConfigurationError.invalidPattern(rule.pattern) }
    }
  }

  private func createInitialConfiguration() throws -> Configuration {
    let initial = Configuration(defaultProfile: "Default", rules: [])
    do {
      try FileManager.default.createDirectory(
        at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Self.encode(initial).write(to: fileURL, options: .withoutOverwriting)
    } catch {
      throw ConfigurationError.createFailed
    }
    return initial
  }

  package static func isSafeProfile(_ profile: String) -> Bool {
    guard !profile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      profile != ".", profile != ".."
    else { return false }
    return !profile.contains("/") && !profile.contains("\\")
      && profile.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
  }
}

private enum ConfigurationError: LocalizedError {
  case readFailed
  case configurationMissing
  case recoveryRequired
  case exportFailed
  case protectedDestination
  case backupFailed
  case createFailed
  case invalidJSON
  case unknownKey(String, ruleIndex: Int?)
  case invalidProfile
  case invalidPattern(String)
  case configurationChanged
  case saveFailed

  var errorDescription: String? {
    switch self {
    case .readFailed: String(localized: "Couldn’t read the configuration file.")
    case .configurationMissing: String(localized: "Configuration file not found.")
    case .recoveryRequired:
      String(
        localized:
          "The configuration file is missing. In \(AppIdentity.menuName), open Settings → Rules → Configuration File and choose Restore Previous Settings. Save your changes and open the link again."
      )
    case .backupFailed:
      String(localized: "Check config.json.bak. The backup path must point to a regular file.")
    case .protectedDestination:
      String(localized: "Choose a location other than the active configuration file or its backup.")
    case .exportFailed: String(localized: "Couldn’t export the settings.")
    case .createFailed: String(localized: "Couldn’t create the configuration file.")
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
    case .configurationChanged:
      String(
        localized: "The settings were changed or deleted outside Junction. Reload before editing.")
    case .saveFailed: String(localized: "Couldn’t save the configuration file.")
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
      throw ConfigurationError.unknownKey(unknown.stringValue, ruleIndex: codingPath.last?.intValue)
    }
    return try container(keyedBy: type)
  }
}

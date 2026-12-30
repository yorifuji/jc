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
      return try Configuration.decode(data)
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
      try configuration.encoded().write(to: destination, options: .atomic)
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
      return .saved(try Configuration.decode(data))
    } catch {
      // Detect external changes even when recovering a damaged configuration.
      return .invalid(data, error.localizedDescription)
    }
  }

  package func save(_ configuration: Configuration, replacing original: FileState) throws {
    try configuration.validate()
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
      let data = try configuration.encoded()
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

  package func backupExists() throws -> Bool {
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

  private func createInitialConfiguration() throws -> Configuration {
    let initial = Configuration.initial
    do {
      try FileManager.default.createDirectory(
        at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try initial.encoded().write(to: fileURL, options: .withoutOverwriting)
    } catch {
      throw ConfigurationError.createFailed
    }
    return initial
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
    case .configurationChanged:
      String(
        localized: "The settings were changed or deleted outside Junction. Reload before editing.")
    case .saveFailed: String(localized: "Couldn’t save the configuration file.")
    }
  }
}

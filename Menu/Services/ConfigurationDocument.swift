import Foundation
import JunctionCore

struct ConfigurationDocument: Sendable {
  let loader: ConfigurationLoader
  private var preview: (configuration: Configuration, message: String)?
  private(set) var file: ConfigurationLoader.FileState
  var draft: ConfigurationDraft?
  private(set) var hasBackup: Bool

  init(loader: ConfigurationLoader = .standard) throws {
    self.loader = loader
    file = try loader.stateForEditing()
    if case .saved(let configuration) = file {
      draft = ConfigurationDraft(configuration)
    }
    hasBackup = Self.hasBackup(at: loader.backupURL)
  }

  private static func hasBackup(at url: URL) -> Bool {
    (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
  }

  var hasChanges: Bool { draft.map { .saved($0.configuration) != file } ?? false }

  var canExport: Bool {
    if case .saved = file { return true }
    return false
  }

  var saveStatus: String {
    if let preview, preview.configuration == draft?.configuration {
      return preview.message
    }
    return hasChanges
      ? String(localized: "Unsaved changes · Save to apply them to links")
      : String(localized: "Saved")
  }

  mutating func preview(_ configuration: Configuration, message: String) {
    draft = ConfigurationDraft(configuration)
    preview = (
      configuration,
      hasChanges ? message : String(localized: "These settings match the saved configuration.")
    )
  }

  mutating func save() throws {
    guard let updated = draft?.configuration else { return }
    try loader.save(updated, replacing: file)
    file = .saved(updated)
    preview = nil
    hasBackup = Self.hasBackup(at: loader.backupURL)
  }
}

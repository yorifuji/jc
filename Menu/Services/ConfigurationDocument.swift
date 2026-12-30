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
    if file == .missing {
      hasBackup = try loader.backupExists()
      if !hasBackup { draft = ConfigurationDraft(.initial) }
    } else {
      hasBackup = (try? loader.backupExists()) == true
      if case .saved(let configuration) = file {
        draft = ConfigurationDraft(configuration)
      }
    }
  }

  // The initial draft can be saved as-is, but opening it alone needs no discard prompt.
  private var isInitialDraft: Bool {
    file == .missing && preview == nil && draft?.configuration == .initial
  }

  var canSave: Bool { draft.map { .saved($0.configuration) != file } ?? false }
  var hasChanges: Bool { !isInitialDraft && canSave }

  var canExport: Bool {
    if case .saved = file { return true }
    return false
  }

  var saveStatus: String {
    if isInitialDraft { return String(localized: "Save to create the configuration file.") }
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
      canSave ? message : String(localized: "These settings match the saved configuration.")
    )
  }

  mutating func save() throws {
    guard let updated = draft?.configuration else { return }
    // Dispatcher can create the same defaults while Menu edits its first draft.
    // A backup indicates recovery or a separate edit, so keep the original conflict check.
    var original = file
    if file == .missing, !hasBackup, try loader.stateForEditing() == .saved(.initial),
      try !loader.backupExists()
    {
      original = .saved(.initial)
    }
    try loader.save(updated, replacing: original)
    file = .saved(updated)
    preview = nil
    hasBackup = (try? loader.backupExists()) == true
  }

  static func exportFilename(for date: Date = .now, timeZone: TimeZone = .current) -> String {
    let format = Date.VerbatimFormatStyle(
      format: "\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)",
      locale: Locale(identifier: "en_US_POSIX"), timeZone: timeZone,
      calendar: Calendar(identifier: .gregorian))
    return "junction-config-\(date.formatted(format)).json"
  }
}

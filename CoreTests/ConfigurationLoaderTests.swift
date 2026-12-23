import Foundation
import JunctionCore
import Testing

final class ConfigurationLoaderTests {
  private let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
  private var file: URL { directory.appending(component: "config.json") }
  private var loader: ConfigurationLoader { ConfigurationLoader(fileURL: file) }

  init() throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(at: directory) }

  @Test
  func loadsExistingSettingsWithoutRewritingThem() throws {
    let json = """
      {
        "defaultProfile": "Default",
        "rules": [{ "pattern": "github.com/example-org/*", "profile": "Profile 3" }]
      }
      """
    try Data(json.utf8).write(to: file)
    let router = URLRouter(configuration: try loader.load())

    #expect(router.resolve(URL(string: "https://github.com/example-org/repo")!) == "Profile 3")
    #expect(router.resolve(URL(string: "https://github.com/another-org/repo")!) == "Default")
    #expect(try String(contentsOf: file, encoding: .utf8) == json)
  }

  @Test
  func createsReadableDefaultFileAndReadsChangesOnEveryLoad() throws {
    let file = directory.appendingPathComponent("nested/config.json")
    let store = ConfigurationLoader(fileURL: file)

    #expect(try store.load() == Configuration(defaultProfile: "Default", rules: []))
    let created = try String(contentsOf: file, encoding: .utf8)
    #expect(created.contains("\n"))

    let changed = Configuration(
      defaultProfile: "Personal",
      rules: [
        RoutingRule(pattern: "example.com", profile: "Work"),
        RoutingRule(pattern: "*.example.net/team/*", profile: "Team"),
      ])
    try JSONEncoder().encode(changed).write(to: file)
    #expect(try store.load() == changed)
    let router = URLRouter(configuration: try store.load())
    #expect(router.resolve(URL(string: "https://docs.example.net/team/project")!) == "Team")
  }

  @Test
  func loadIfPresentDoesNotCreateMissingConfiguration() throws {
    let nested = directory.appending(path: "missing/config.json")
    #expect(try ConfigurationLoader(fileURL: nested).loadIfPresent() == nil)
    #expect(!FileManager.default.fileExists(atPath: nested.deletingLastPathComponent().path()))
  }

  @Test
  func savesValidatedConfigurationAtomicallyAndPreservesRuleOrder() throws {
    let original = try loader.load()
    let updated = Configuration(
      defaultProfile: "Personal",
      rules: [
        RoutingRule(pattern: "example.com", profile: "First"),
        RoutingRule(pattern: "*.example.net/team/*", profile: "Second"),
      ])

    try loader.save(updated, replacing: .saved(original))

    #expect(try loader.loadIfPresent() == updated)
    #expect(try String(contentsOf: file, encoding: .utf8).contains("*.example.net/team/*"))
  }

  @Test(arguments: [
    Configuration(
      defaultProfile: "Default", rules: [RoutingRule(pattern: "bad pattern", profile: "Work")]),
    Configuration(defaultProfile: "../Default", rules: []),
    Configuration(
      defaultProfile: "Default", rules: [RoutingRule(pattern: "example.com", profile: "..")]),
  ])
  func rejectsInvalidSaveWithoutChangingOriginalFile(_ invalid: Configuration) throws {
    let original = Configuration(defaultProfile: "Default", rules: [])
    let originalData = try JSONEncoder().encode(original)
    try originalData.write(to: file)

    #expect(throws: (any Error).self) {
      try loader.save(invalid, replacing: .saved(original))
    }
    #expect(try Data(contentsOf: file) == originalData)
  }

  @Test(arguments: [nil, "{", #"{"defaultProfile":"Work","rules":[]}"#] as [String?])
  func refusesToOverwriteExternallyChangedOrDeletedConfiguration(_ content: String?) throws {
    let original = Configuration(defaultProfile: "Default", rules: [])
    try JSONEncoder().encode(original).write(to: file)
    if let content {
      try Data(content.utf8).write(to: file)
    } else {
      try FileManager.default.removeItem(at: file)
    }

    #expect(throws: (any Error).self) {
      try loader.save(
        Configuration(defaultProfile: "Changed", rules: []), replacing: .saved(original))
    }
    if let content {
      #expect(try String(contentsOf: file, encoding: .utf8) == content)
    } else {
      #expect(!FileManager.default.fileExists(atPath: file.path()))
    }
  }

  @Test(arguments: ["{", #"{"defaultProfile":"../escape","rules":[]}"#])
  func rejectsInvalidConfigurationWithoutOverwritingIt(_ text: String) throws {
    let invalid = Data(text.utf8)
    try invalid.write(to: file)

    #expect(throws: (any Error).self) { try loader.load() }
    #expect(try Data(contentsOf: file) == invalid)
  }

  @Test(arguments: [
    "foo..example.com", "-bad.example.com", "bad-.example.com", "foo.*.example.com",
    "https://example.com", "example.com/path", "example.com/team", "example.com/team/",
    "example.com/team//*", "example.com/t*am/*", "example.com/*/child/*",
    "example.com/team?owner=true/*", "example.com/team#top/*", "example.com/foo%2Fbar/*",
    "example.com/team/../other/*", "example.com/team/./*", "example.com/team\\project/*",
    "example.com/a\u{0}b/*", "example.com/a\u{200B}b/*",
    "*", "*.", ".example.com",
  ])
  func rejectsMalformedHostPatterns(_ pattern: String) throws {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [RoutingRule(pattern: pattern, profile: "Work")]
    )
    try JSONEncoder().encode(configuration).write(to: file)

    #expect(throws: (any Error).self) { try loader.load() }
  }

  @Test(arguments: ["", "   ", "\t\n", ".", "..", "../Default", "Profile 1/Default"])
  func rejectsInvalidProfileNames(_ profile: String) throws {
    let configuration = Configuration(defaultProfile: profile, rules: [])
    try JSONEncoder().encode(configuration).write(to: file)

    #expect(throws: (any Error).self) { try loader.load() }
  }

  @Test
  func readsWithoutCreatingAndExportsSavedConfiguration() throws {

    #expect(throws: (any Error).self) { try loader.readConfiguration() }
    #expect(!FileManager.default.fileExists(atPath: file.path()))

    let configuration = Configuration(defaultProfile: "Work", rules: [])
    try JSONEncoder().encode(configuration).write(to: file)
    let exported = directory.appending(component: "export.json")
    try loader.exportSaved(to: exported)
    #expect(
      try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: exported))
        == configuration)
  }

  @Test(arguments: [#"{"defaultProfile":"Work","rules":[]}"#, "{"])
  func missingSettingsWithBackupNeverCreateDefaults(_ content: String) throws {
    try Data(content.utf8).write(to: loader.backupURL)

    do {
      _ = try loader.load()
      Issue.record("The initial configuration was created despite an existing backup.")
    } catch {
      #expect(error.localizedDescription.contains("Restore Previous Settings"))
    }
    #expect(try loader.stateForEditing() == .missing)
    #expect(try Data(contentsOf: loader.backupURL) == Data(content.utf8))
  }

  @Test
  func rotatesOneGenerationOnlyWhenConfigurationChanges() throws {
    let initial = Configuration(defaultProfile: "Default", rules: [])
    let first = Configuration(defaultProfile: "First", rules: [])
    let second = Configuration(defaultProfile: "Second", rules: [])
    try JSONEncoder().encode(initial).write(to: file)

    try loader.save(first, replacing: .saved(initial))
    let firstOnDisk = try Data(contentsOf: file)
    #expect(
      try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: loader.backupURL))
        == initial)
    try loader.save(first, replacing: .saved(first))
    #expect(try Data(contentsOf: file) == firstOnDisk)
    #expect(try ConfigurationLoader(fileURL: loader.backupURL).readConfiguration() == initial)

    try loader.save(second, replacing: .saved(first))
    #expect(
      try JSONDecoder().decode(Configuration.self, from: Data(contentsOf: loader.backupURL))
        == first)
    #expect(try loader.readConfiguration() == second)
    #expect(
      try FileManager.default.contentsOfDirectory(atPath: directory.path()).sorted() == [
        "config.json", "config.json.bak",
      ])
  }

  @Test
  func refusesExportToConfigurationOrBackupIncludingSymlink() throws {
    try JSONEncoder().encode(Configuration(defaultProfile: "Default", rules: [])).write(to: file)
    #expect(throws: (any Error).self) { try loader.exportSaved(to: file) }
    #expect(throws: (any Error).self) { try loader.exportSaved(to: loader.backupURL) }
    let alias = directory.appending(component: "alias.json")
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: file)
    #expect(throws: (any Error).self) { try loader.exportSaved(to: alias) }
    #expect(try loader.readConfiguration() == Configuration(defaultProfile: "Default", rules: []))
  }

  @Test
  func invalidInputAndConflictsLeaveBothGenerationsIntact() throws {
    let first = try loader.load()
    let second = Configuration(defaultProfile: "Work", rules: [])
    try loader.save(second, replacing: .saved(first))
    let invalid = Configuration(defaultProfile: "../Unsafe", rules: [])
    #expect(throws: (any Error).self) { try loader.save(invalid, replacing: .saved(second)) }
    #expect(throws: (any Error).self) { try loader.save(first, replacing: .saved(first)) }
    #expect(try loader.readConfiguration() == second)
    #expect(try ConfigurationLoader(fileURL: loader.backupURL).readConfiguration() == first)
  }

  @Test
  func recoveryIgnoresDiagnosticChangesForIdenticalBytes() throws {
    let data = Data(#"{"defaultProfile":"Default","rules":[],"memo":1,"note":2}"#.utf8)
    try data.write(to: file)
    // The first reported key can vary between reads when several keys are unknown.
    let original = ConfigurationLoader.FileState.invalid(
      data, "A different message from the initial read")
    let restored = Configuration(defaultProfile: "Work", rules: [])

    try loader.save(restored, replacing: original)

    #expect(try loader.readConfiguration() == restored)
  }

  @Test
  func recoveryRejectsChangedBytesWithSameDiagnostic() throws {
    try Data("{".utf8).write(to: file)
    let original = try loader.stateForEditing()
    let changed = Data("{{".utf8)
    try changed.write(to: file)

    #expect(throws: (any Error).self) {
      try loader.save(Configuration(defaultProfile: "Work", rules: []), replacing: original)
    }
    #expect(try Data(contentsOf: file) == changed)
  }

  @Test
  func failedBackupPreventsSave() throws {
    let original = try loader.load()
    try FileManager.default.createDirectory(
      at: loader.backupURL, withIntermediateDirectories: false)
    #expect(throws: (any Error).self) {
      try loader.save(Configuration(defaultProfile: "Work", rules: []), replacing: .saved(original))
    }
    #expect(try loader.readConfiguration() == original)
    #expect(try loader.backupURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true)
  }

  @Test(arguments: [
    "{",
    #"{"defaultProfile":"Default","rules":[{"pattern":"https://example.com","profile":"Work"}]}"#,
    #"{"defaultProfile":"../Work","rules":[]}"#,
    #"{"defaultProfile":"Default","rules":[],"memo":"text"}"#,
    #"{"defaultProfile":"Default","rules":[{"pattern":"a.test","profile":"Work","enabled":false,"note":null}]}"#,
  ])
  func invalidFilesCannotBeImportedOrExported(_ content: String) throws {
    try Data(content.utf8).write(to: loader.fileURL)
    let destination = directory.appending(component: "export.json")
    try Data("keep".utf8).write(to: destination)
    #expect(throws: (any Error).self) { try loader.readConfiguration() }
    #expect(throws: (any Error).self) { try loader.exportSaved(to: destination) }
    #expect(try String(contentsOf: destination, encoding: .utf8) == "keep")
  }
}

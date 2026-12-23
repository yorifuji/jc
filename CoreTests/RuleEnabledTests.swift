import Foundation
import JunctionCore
import Testing

@Suite
struct RuleEnabledTests {
  @Test
  func enabledDefaultsToTrueAndEncodingOmitsEnabledKey() throws {
    let oldJSON = #"{"pattern":"example.com","profile":"Work"}"#
    let legacy = try JSONDecoder().decode(RoutingRule.self, from: Data(oldJSON.utf8))
    let explicit = RoutingRule(pattern: "example.com", profile: "Work", enabled: true)

    #expect(legacy.enabled)
    #expect(explicit.enabled)
    #expect(legacy == explicit)
    let encoded =
      try JSONSerialization.jsonObject(with: JSONEncoder().encode(explicit)) as? [String: Any]
    #expect(encoded?.keys.sorted() == ["pattern", "profile"])
    let explicitTrue = #"{"pattern":"example.com","profile":"Work","enabled":true}"#
    #expect(try JSONDecoder().decode(RoutingRule.self, from: Data(explicitTrue.utf8)).enabled)
  }

  @Test
  func disabledEncodingWritesFalseAndDecodes() throws {
    let rule = RoutingRule(pattern: "example.com", profile: "Work", enabled: false)
    let data = try JSONEncoder().encode(rule)
    let decoded = try JSONDecoder().decode(RoutingRule.self, from: data)

    let encoded = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    #expect(encoded?["enabled"] as? Bool == false)
    #expect(decoded == rule)
  }

  @Test(arguments: ["null", "1", "\"true\"", "[]", "{}"])
  func rejectsInvalidEnabledValues(_ value: String) {
    let json = """
      {"pattern":"example.com","profile":"Work","enabled":\(value)}
      """

    #expect(throws: (any Error).self) {
      try JSONDecoder().decode(RoutingRule.self, from: Data(json.utf8))
    }
  }

  @Test
  func disabledFirstRuleIsSkippedAndAllDisabledUsesDefault() {
    let router = URLRouter(
      configuration: Configuration(
        defaultProfile: "Default",
        rules: [
          RoutingRule(pattern: "example.com", profile: "Disabled", enabled: false),
          RoutingRule(pattern: "example.com", profile: "Enabled"),
        ]))

    #expect(router.decision(for: URL(string: "https://example.com")!)?.profile == "Enabled")
    #expect(router.decision(for: URL(string: "https://example.com")!)?.ruleIndex == 1)

    let allDisabled = URLRouter(
      configuration: Configuration(
        defaultProfile: "Default",
        rules: [RoutingRule(pattern: "example.com", profile: "Disabled", enabled: false)]))
    #expect(allDisabled.decision(for: URL(string: "https://example.com")!)?.profile == "Default")
    #expect(allDisabled.decision(for: URL(string: "https://example.com")!)?.ruleIndex == nil)
  }

  @Test
  func disabledRulesDoNotReceiveOrCauseWarningsAndIndicesStayOriginal() {
    let configuration = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "example.com", profile: "Off", enabled: false),
        RoutingRule(pattern: "example.com", profile: "First"),
        RoutingRule(pattern: "example.com", profile: "Off", enabled: false),
        RoutingRule(pattern: "example.com", profile: "Later"),
      ])

    #expect(configuration.ruleWarnings == [nil, nil, nil, .duplicate(of: 1)])
  }

  @Test
  func saveReloadExportAndBackupPreserveDisabledRules() throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let loader = ConfigurationLoader(fileURL: directory.appending(component: "config.json"))
    let original = try loader.load()
    let updated = Configuration(
      defaultProfile: "Default",
      rules: [
        RoutingRule(pattern: "example.com", profile: "Off", enabled: false),
        RoutingRule(pattern: "example.net", profile: "On"),
      ])
    try loader.save(updated, replacing: .saved(original))
    let next = Configuration(defaultProfile: "Personal", rules: updated.rules)
    try loader.save(next, replacing: .saved(updated))

    #expect(try loader.load() == next)
    #expect(try ConfigurationLoader(fileURL: loader.backupURL).readConfiguration() == updated)
    let exported = ConfigurationLoader(fileURL: directory.appending(component: "export.json"))
    try loader.exportSaved(to: exported.fileURL)
    #expect(try exported.readConfiguration() == next)
  }

  @Test(arguments: [
    RoutingRule(pattern: "invalid/path", profile: "Work", enabled: false),
    RoutingRule(pattern: "example.com", profile: "../Unsafe", enabled: false),
  ])
  func disabledRulesStillRequireValidPatternsAndProfiles(_ rule: RoutingRule) throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let loader = ConfigurationLoader(fileURL: directory.appending(component: "config.json"))
    #expect(throws: (any Error).self) {
      try loader.save(
        Configuration(defaultProfile: "Default", rules: [rule]), replacing: .missing)
    }
  }
}

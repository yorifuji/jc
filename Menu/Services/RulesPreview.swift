import Foundation
import JunctionCore

struct RulesPreview: Sendable {
  struct Row: Identifiable, Equatable, Sendable {
    let entry: ConfigurationDraft.Entry?
    let priority: Int?
    let directory: String
    let name: String?
    let isMissing: Bool
    let warning: RuleWarning?

    var id: ConfigurationDraft.Entry.ID? { entry?.id }
    var pattern: String? { entry?.rule.pattern }
  }

  let rows: [Row]
  let enabledCount: Int
  let defaultRow: Row
  let profileError: String?
  private let router: URLRouter

  init(draft: ConfigurationDraft, profiles: Result<[ChromeProfile], any Error>) {
    let configuration = draft.configuration
    router = URLRouter(configuration: configuration)
    let nameByDirectory: [String: String]?
    switch profiles {
    case .success(let items):
      nameByDirectory = Dictionary(
        items.map { ($0.directory, $0.name) }, uniquingKeysWith: { first, _ in first })
      profileError = nil
    case .failure(let error):
      nameByDirectory = nil
      profileError = error.localizedDescription
    }
    let warnings = configuration.ruleWarnings
    func makeRow(at index: Int?) -> Row {
      let entry = index.map { draft.entries[$0] }
      let directory = entry?.rule.profile ?? configuration.defaultProfile
      let name = nameByDirectory?[directory]
      return Row(
        entry: entry, priority: index.map { $0 + 1 }, directory: directory, name: name,
        isMissing: nameByDirectory != nil && name == nil, warning: index.flatMap { warnings[$0] })
    }
    enabledCount = configuration.rules.count(where: \.enabled)
    rows = draft.entries.indices.map { makeRow(at: $0) }
    defaultRow = makeRow(at: nil)
  }

  func result(for input: String) -> Row? {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URL(string: value),
      let decision = router.decision(for: url)
    else { return nil }
    if let index = decision.ruleIndex { return rows[index] }
    return defaultRow
  }
}

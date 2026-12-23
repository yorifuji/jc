import Foundation
import JunctionCore

struct RulesPreview: Sendable {
  struct Row: Equatable, Sendable {
    let priority: Int?
    let pattern: String?
    let directory: String
    let name: String?
    let isMissing: Bool
    let warning: RuleWarning?
  }

  let rows: [(entry: ConfigurationDraft.Entry, row: Row)]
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
    func makeRow(
      priority: Int?, pattern: String?, directory: String, warning: RuleWarning? = nil
    ) -> Row {
      let name = nameByDirectory?[directory]
      return Row(
        priority: priority, pattern: pattern, directory: directory, name: name,
        isMissing: nameByDirectory != nil && name == nil, warning: warning)
    }
    enabledCount = configuration.rules.count(where: \.enabled)
    let warnings = configuration.ruleWarnings
    rows = draft.entries.enumerated().map { index, entry in
      let row = makeRow(
        priority: index + 1, pattern: entry.rule.pattern, directory: entry.rule.profile,
        warning: warnings[index])
      return (entry, row)
    }
    defaultRow = makeRow(priority: nil, pattern: nil, directory: configuration.defaultProfile)
  }

  func result(for input: String) -> Row? {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URL(string: value),
      let decision = router.decision(for: url)
    else { return nil }
    if let index = decision.ruleIndex { return rows[index].row }
    return defaultRow
  }
}

package enum RuleWarning: Equatable, Sendable {
  case duplicate(of: Int)
  case shadowed(by: Int)
}

extension Configuration {
  package var ruleWarnings: [RuleWarning?] {
    let scopes = rules.map { $0.enabled ? $0.scope : nil }
    return scopes.indices.map { index in
      guard let current = scopes[index] else { return nil }
      guard let first = scopes[..<index].firstIndex(where: { $0?.covers(current) == true }) else {
        return nil
      }
      return scopes[first] == current ? .duplicate(of: first) : .shadowed(by: first)
    }
  }
}

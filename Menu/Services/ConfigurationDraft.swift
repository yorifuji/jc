import Foundation
import JunctionCore
import SwiftUI

struct ConfigurationDraft {
  struct Entry: Identifiable, Equatable {
    let id = UUID()
    var rule: RoutingRule
  }

  private(set) var entries: [Entry]
  var defaultProfile: String

  init(_ configuration: Configuration) {
    entries = configuration.rules.map { Entry(rule: $0) }
    defaultProfile = configuration.defaultProfile
  }

  var configuration: Configuration {
    Configuration(defaultProfile: defaultProfile, rules: entries.map(\.rule))
  }

  mutating func apply(_ rule: RoutingRule, to id: Entry.ID?) {
    if let id {
      guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
      entries[index].rule = RoutingRule(
        pattern: rule.pattern, profile: rule.profile, enabled: entries[index].rule.enabled)
    } else {
      entries.append(Entry(rule: rule))
    }
  }

  enum URLRulePlacement: Equatable {
    case append
    case before(index: Int)
    case duplicate(index: Int, enabled: Bool)

    var isDuplicate: Bool {
      if case .duplicate = self { return true }
      return false
    }
  }

  func placement(forURLRule rule: RoutingRule) -> URLRulePlacement {
    guard let candidate = rule.scope else { return .append }
    var placement = URLRulePlacement.append
    for (index, entry) in entries.enumerated() {
      let existing = entry.rule
      // Check disabled rules for duplicates too. Only enabled rules affect insertion order.
      guard let scope = existing.scope else { continue }
      if scope == candidate {
        return .duplicate(index: index, enabled: existing.enabled)
      }
      if existing.enabled && placement == .append && scope.covers(candidate) {
        placement = .before(index: index)
      }
    }
    return placement
  }

  mutating func addFromURL(_ rule: RoutingRule) {
    switch placement(forURLRule: rule) {
    case .append:
      apply(rule, to: nil)
    case .before(let index):
      entries.insert(Entry(rule: rule), at: index)
    case .duplicate:
      return
    }
  }

  // Read the latest value for this ID even before SwiftUI redraws the row.
  subscript(enabled id: Entry.ID) -> Bool {
    get { entries.first { $0.id == id }?.rule.enabled ?? false }
    set {
      guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
      let rule = entries[index].rule
      entries[index].rule = RoutingRule(
        pattern: rule.pattern, profile: rule.profile, enabled: newValue)
    }
  }

  mutating func remove(_ id: Entry.ID) {
    entries.removeAll { $0.id == id }
  }

  mutating func move(from offsets: IndexSet, to destination: Int) {
    entries.move(fromOffsets: offsets, toOffset: destination)
  }
}

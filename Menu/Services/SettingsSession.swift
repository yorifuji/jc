import Foundation
import JunctionCore
import Observation

@MainActor
@Observable
final class SettingsSession {
  enum Tab: Hashable {
    case rules, general, information
  }

  var tab: Tab = .rules
  private(set) var editor: RulesEditorState?
  private(set) var loadError: String?
  private var pendingRuleURL: URL?

  var hasChanges: Bool { editor?.document.hasChanges == true }

  func prepareRuleAddition(for url: URL) {
    tab = .rules
    if let editor {
      editor.prepareRuleAddition(for: url)
    } else if loadError == nil {
      pendingRuleURL = url
    }
  }

  func loadEditorIfNeeded(
    loader: ConfigurationLoader = .standard,
    detector: ChromeProfileDetector = ChromeProfileDetector()
  ) async {
    guard editor == nil, loadError == nil else { return }
    do {
      let (document, profiles) = try await Self.read(loader: loader, detector: detector)
      guard !Task.isCancelled else { return }
      editor = RulesEditorState(document: document, profiles: profiles)
      if let pendingRuleURL {
        editor?.prepareRuleAddition(for: pendingRuleURL)
        self.pendingRuleURL = nil
      }
    } catch {
      if !Task.isCancelled { loadError = error.localizedDescription }
    }
  }

  // Preserve edits across tabs. Discard them only on close or reload.
  func resetEditor() {
    editor = nil
    loadError = nil
    pendingRuleURL = nil
  }

  private nonisolated static func read(
    loader: ConfigurationLoader, detector: ChromeProfileDetector
  ) async throws -> (ConfigurationDocument, Result<[ChromeProfile], any Error>) {
    (try ConfigurationDocument(loader: loader), Result { try detector.load() })
  }
}

// Keep the previous view’s document alive while reloading.
@MainActor
@Observable
final class RulesEditorState {
  var document: ConfigurationDocument
  let profiles: Result<[ChromeProfile], any Error>
  var testURL = ""
  var form: RuleForm?

  init(document: ConfigurationDocument, profiles: Result<[ChromeProfile], any Error>) {
    self.document = document
    self.profiles = profiles
  }

  func prepareRuleAddition(for url: URL) {
    guard form == nil else { return }
    testURL = url.absoluteString
    guard let draft = document.draft, case .success(let items) = profiles, !items.isEmpty,
      let suggestions = URLRuleSuggestions(input: testURL)
    else { return }
    form = RuleForm(draft, patterns: suggestions.patterns)
  }
}

@MainActor
@Observable
final class RuleForm: Identifiable {
  let entryID: ConfigurationDraft.Entry.ID?
  let patterns: [String]
  var pattern: String
  var profile: String

  init(
    _ draft: ConfigurationDraft, editing entry: ConfigurationDraft.Entry? = nil,
    patterns: [String] = []
  ) {
    entryID = entry?.id
    self.patterns = patterns
    pattern = entry?.rule.pattern ?? patterns.last ?? ""
    profile = entry?.rule.profile ?? draft.defaultProfile
  }

  var rule: RoutingRule {
    RoutingRule(pattern: pattern.trimmingCharacters(in: .whitespacesAndNewlines), profile: profile)
  }

  func apply(to draft: inout ConfigurationDraft) {
    if patterns.isEmpty {
      draft.apply(rule, to: entryID)
    } else {
      draft.addFromURL(rule)
    }
  }
}

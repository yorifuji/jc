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
  private(set) var refreshID = 0
  private var pendingRuleURL: URL?

  var hasChanges: Bool { editor?.document.hasChanges == true }

  func prepareRuleAddition(for url: URL) {
    guard editor?.form == nil else { return }
    tab = .rules
    pendingRuleURL = url
    requestRefresh()
  }

  func requestRefresh() {
    refreshID += 1
  }

  func refreshEditor(
    loader: ConfigurationLoader = .standard,
    detector: ChromeProfileDetector = ChromeProfileDetector()
  ) async {
    guard editor?.form == nil else { return }
    let file = editor?.document.file
    let (result, profiles) = await Self.read(loader: loader, detector: detector)
    guard !Task.isCancelled, editor?.form == nil else { return }
    // Keep the original save baseline for unsaved edits and any save made during the read.
    if let editor, hasChanges || editor.document.file != file {
      editor.profiles = profiles
    } else {
      switch result {
      case .success(let document):
        loadError = nil
        if let editor, editor.document.file == document.file,
          editor.document.hasBackup == document.hasBackup
        {
          editor.profiles = profiles
        } else {
          let updated = RulesEditorState(document: document, profiles: profiles)
          updated.testURL = editor?.testURL ?? ""
          editor = updated
        }
      case .failure(let error):
        editor = nil
        loadError = error.localizedDescription
      }
    }
    if let pendingRuleURL {
      editor?.prepareRuleAddition(for: pendingRuleURL)
      self.pendingRuleURL = nil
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
  ) async -> (Result<ConfigurationDocument, any Error>, Result<[ChromeProfile], any Error>) {
    (Result { try ConfigurationDocument(loader: loader) }, Result { try detector.load() })
  }
}

// Keep the previous view’s document alive while reloading.
@MainActor
@Observable
final class RulesEditorState {
  var document: ConfigurationDocument
  var profiles: Result<[ChromeProfile], any Error>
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

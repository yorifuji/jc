import Foundation
import JunctionCore
import Observation

@MainActor
@Observable
final class SettingsSession {
  enum Tab: Hashable {
    case rules, general, information
  }

  enum EditorState {
    case loading
    case ready(RulesEditorState)
    case failed(String)
  }

  var tab: Tab = .rules
  private(set) var state: EditorState = .loading
  private(set) var refreshID = 0
  private var pendingRuleURL: URL?

  var editor: RulesEditorState? {
    guard case .ready(let editor) = state else { return nil }
    return editor
  }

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
    let request = refreshID
    let original = editor?.document.file
    let (result, profiles) = await Self.read(loader: loader, detector: detector)
    guard !Task.isCancelled, request == refreshID, editor?.form == nil else { return }

    if let editor, editor.shouldKeepDraft(for: try? result.get(), original: original) {
      editor.profiles = profiles
    } else {
      switch result {
      case .success(let document):
        let updated = RulesEditorState(document: document, profiles: profiles)
        updated.testURL = editor?.testURL ?? ""
        state = .ready(updated)
      case .failure(let error):
        state = .failed(error.localizedDescription)
      }
    }

    if let pendingRuleURL {
      editor?.prepareRuleAddition(for: pendingRuleURL)
      self.pendingRuleURL = nil
    }
  }

  // Preserve edits across tabs. Discard them only on close or reload.
  func resetEditor() {
    state = .loading
    pendingRuleURL = nil
    requestRefresh()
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

  // Retain row identities on an unchanged refresh and preserve the save baseline during edits.
  func shouldKeepDraft(
    for incoming: ConfigurationDocument?, original: ConfigurationLoader.FileState?
  ) -> Bool {
    document.hasChanges || document.file != original
      || (document.file == incoming?.file && document.hasBackup == incoming?.hasBackup)
  }

  func prepareRuleAddition(for url: URL) {
    guard form == nil else { return }
    testURL = url.absoluteString
    guard let draft = document.draft, case .success(let items) = profiles, !items.isEmpty,
      let suggestions = URLRuleSuggestions(input: testURL)
    else { return }
    form = RuleForm(draft, mode: .fromURL(suggestions.patterns))
  }
}

@MainActor
@Observable
final class RuleForm: Identifiable {
  enum Mode: Equatable {
    case add
    case edit(ConfigurationDraft.Entry)
    case fromURL([String])
  }

  let mode: Mode
  var pattern: String
  var profile: String

  init(_ draft: ConfigurationDraft, mode: Mode) {
    self.mode = mode
    switch mode {
    case .add:
      pattern = ""
      profile = draft.defaultProfile
    case .edit(let entry):
      pattern = entry.rule.pattern
      profile = entry.rule.profile
    case .fromURL(let patterns):
      pattern = patterns.last ?? ""
      profile = draft.defaultProfile
    }
  }

  var isFromURL: Bool {
    if case .fromURL = mode { return true }
    return false
  }

  var rule: RoutingRule {
    RoutingRule(pattern: pattern.trimmingCharacters(in: .whitespacesAndNewlines), profile: profile)
  }

  func apply(to draft: inout ConfigurationDraft) {
    switch mode {
    case .add: draft.apply(rule, to: nil)
    case .edit(let entry): draft.apply(rule, to: entry.id)
    case .fromURL: draft.addFromURL(rule)
    }
  }
}

import AppKit
import JunctionCore
import SwiftUI

struct RulesView: View {
  let window: NSWindow
  let session: SettingsSession
  @State private var reloadID = 0

  var body: some View {
    Group {
      if let editor = session.editor {
        ConfigurationDocumentView(window: window, editor: editor, reload: reload)
      } else if let message = session.loadError {
        ContentUnavailableView {
          Label("Couldn’t Load Settings", systemImage: "exclamationmark.triangle")
        } description: {
          Text(message)
        } actions: {
          Button("Show Configuration File in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([ConfigurationLoader.standard.fileURL])
          }
          Button("Reload", action: reload).keyboardShortcut("r")
        }
      } else {
        ProgressView()
      }
    }
    .task(id: reloadID) { await session.loadEditorIfNeeded() }
  }

  private func reload() {
    guard SettingsWindow.confirmDiscard(in: window) else { return }
    session.resetEditor()
    reloadID += 1
  }
}

private struct ConfigurationDocumentView: View {
  let window: NSWindow
  @Bindable var editor: RulesEditorState
  let reload: () -> Void

  var body: some View {
    let files = ConfigurationMenu(window: window, document: $editor.document, reload: reload)
    if let draft = Binding($editor.document.draft) {
      RulesEditor(
        editor: editor, draft: draft,
        preview: RulesPreview(draft: draft.wrappedValue, profiles: editor.profiles), files: files)
    } else {
      VStack {
        HStack {
          Spacer()
          files
        }
        if case .invalid(_, let message) = editor.document.file {
          let help =
            editor.document.hasBackup
            ? String(localized: "Import or restore your settings from Configuration File.")
            : String(localized: "Import your settings from Configuration File.")
          ContentUnavailableView(
            "Couldn’t Load Settings", systemImage: "exclamationmark.triangle",
            description: Text("\(message)\n\(help)"))
        } else {
          ContentUnavailableView(
            "Configuration File Missing", systemImage: "doc",
            description: Text(
              editor.document.hasBackup
                ? String(
                  localized:
                    "Choose Restore Previous Settings from Configuration File, then click Save.")
                : String(
                  localized:
                    "Open \(AppIdentity.dispatcherName).app once or import settings from Configuration File."
                )))
        }
      }
    }
  }
}

private struct RulesEditor: View {
  @Bindable var editor: RulesEditorState
  @Binding var draft: ConfigurationDraft
  let preview: RulesPreview
  let files: ConfigurationMenu

  var body: some View {
    let profiles = (try? editor.profiles.get()) ?? []
    let match = preview.result(for: editor.testURL)
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 10) {
        Text("\(preview.enabledCount) of \(preview.rows.count) enabled")
          .fontWeight(.medium).monospacedDigit()
        Text("First match wins · Drag to reorder")
          .font(.callout).foregroundStyle(.secondary)
        Spacer(minLength: 0)
        Button("Add Rule", systemImage: "plus") { editor.form = RuleForm(draft) }
          .disabled(profiles.isEmpty)
          .keyboardShortcut("n")
        files
      }
      RuleList(draft: $draft, preview: preview, profiles: profiles, match: match) { entry in
        editor.form = RuleForm(draft, editing: entry)
      }
      URLTest(input: $editor.testURL, match: match, canAdd: !profiles.isEmpty) {
        editor.form = RuleForm(draft, patterns: $0)
      }
      SaveControls(document: $editor.document)
    }
    .sheet(item: $editor.form) { form in
      RuleEditorSheet(form: form, draft: $draft, profiles: profiles, currentResult: match)
    }
  }
}

private struct SaveControls: View {
  @Binding var document: ConfigurationDocument
  @State private var saveError: String?

  var body: some View {
    HStack(spacing: 12) {
      Spacer()
      Text(document.saveStatus).foregroundStyle(.secondary)
      Button("Save") {
        do {
          try document.save()
        } catch {
          saveError = error.localizedDescription
        }
      }
      .buttonStyle(.borderedProminent)
      .keyboardShortcut("s")
      .disabled(!document.hasChanges)
    }
    .alert(
      "Couldn’t Save Settings",
      isPresented: Binding(
        get: { saveError != nil }, set: { if !$0 { saveError = nil } }
      )
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(saveError ?? "")
    }
  }
}

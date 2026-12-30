import AppKit
import JunctionCore
import SwiftUI
import UniformTypeIdentifiers

struct ConfigurationMenu: View {
  let window: NSWindow
  @Binding var document: ConfigurationDocument
  let reload: () -> Void
  @State private var errorMessage: String?

  var body: some View {
    Menu("Configuration File") {
      Button("Import…", systemImage: "square.and.arrow.down") {
        Task { await chooseConfiguration() }
      }
      Button("Export…", systemImage: "square.and.arrow.up") {
        Task { await exportSaved() }
      }
      .disabled(!document.canExport)
      Divider()
      Button("Restore Previous Settings", systemImage: "clock.arrow.circlepath") {
        loadPreview(
          from: document.loader.backupURL, message: String(localized: "Previous settings (unsaved)")
        )
      }
      .disabled(!document.hasBackup)
      Divider()
      Button("Show Configuration File in Finder", systemImage: "folder") {
        NSWorkspace.shared.activateFileViewerSelecting([document.loader.fileURL])
      }
      .disabled(document.file == .missing)
    }
    .fixedSize()
    .help("Import, export, or restore settings")
    .alert(
      "Couldn’t Complete the File Operation",
      isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(errorMessage ?? "")
    }
    Button("Reload", systemImage: "arrow.clockwise", action: reload)
      .labelStyle(.iconOnly)
      .help("Reload settings and profiles (⌘R)")
      .keyboardShortcut("r")
  }

  private func chooseConfiguration() async {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json]
    panel.message = String(
      localized:
        "Load all settings for review. Your current settings stay in effect until you click Save.")
    panel.prompt = String(localized: "Import")
    guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
    loadPreview(from: url, message: String(localized: "Imported settings (unsaved)"))
  }

  private func loadPreview(from url: URL, message: String) {
    do {
      let configuration = try ConfigurationLoader(fileURL: url).readConfiguration()
      guard SettingsWindow.confirmDiscard(in: window) else { return }
      document.preview(configuration, message: message)
    } catch {
      errorMessage = error.localizedDescription
    }
  }

  private func exportSaved() async {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.json]
    panel.message = String(localized: "Export the saved settings. This excludes unsaved changes.")
    panel.nameFieldStringValue = ConfigurationDocument.exportFilename()
    panel.prompt = String(localized: "Export")
    guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
    do {
      try document.loader.exportSaved(to: url)
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}

import AppKit
import SwiftUI

struct SettingsView: View {
  let window: NSWindow
  @Bindable var session: SettingsSession

  var body: some View {
    VStack(spacing: 0) {
      Picker("Settings", selection: $session.tab) {
        Text("Rules").tag(SettingsSession.Tab.rules)
        Text("General").tag(SettingsSession.Tab.general)
        Text("Information").tag(SettingsSession.Tab.information)
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .controlSize(.large)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 12)
      .overlay(alignment: .trailing) {
        if session.tab != .rules && session.hasChanges {
          Text("Unsaved rule changes")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.trailing, 20)
        }
      }

      Divider()
      Group {
        switch session.tab {
        case .rules:
          RulesView(window: window, session: session)
        case .general:
          ScrollView { GeneralSettingsView() }
        case .information:
          ScrollView { AboutView() }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding(20)
    }
    .onChange(of: session.hasChanges, initial: true) { _, edited in
      window.isDocumentEdited = edited
    }
  }
}

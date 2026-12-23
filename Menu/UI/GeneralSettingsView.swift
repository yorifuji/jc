import AppKit
import JunctionCore
import ServiceManagement
import SwiftUI

struct GeneralSettingsView: View {
  @State private var login = LoginItemSettings()
  @State private var browser = DefaultBrowserSettings()

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      LoginItemSection(settings: login)
      Divider()
      HistorySettingsSection()
      Divider()
      DefaultBrowserSection(settings: browser)
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.background, in: RoundedRectangle(cornerRadius: 10))
    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }
    .onAppear { refresh() }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    {
      _ in refresh()
    }
  }

  private func refresh() {
    // Refresh on return to pick up login item and browser changes made in System Settings.
    login.refresh()
    browser.refresh()
  }
}

private struct LoginItemSection: View {
  @Bindable var settings: LoginItemSettings

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(isOn: $settings.isEnabled) {
        Text("Open \(AppIdentity.menuName) at login").font(.headline)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .toggleStyle(.switch)
      .accessibilityLabel("Open \(AppIdentity.menuName) at login")
      .disabled(!settings.canChange)
      switch settings.status {
      case .requiresApproval:
        Label(
          "Allow \(AppIdentity.menuName) under Login Items in System Settings.",
          systemImage: "exclamationmark.triangle.fill"
        )
        .foregroundStyle(.orange)
      case .notRegistered, .enabled, .notFound:
        Text("Changes take effect immediately. Junction still routes links when this is off.")
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      @unknown default:
        Label("Couldn’t check the login item status.", systemImage: "exclamationmark.triangle.fill")
      }
      if let message = settings.errorMessage {
        Label(message, systemImage: "exclamationmark.triangle.fill")
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
      Button("Open System Settings", systemImage: "arrow.up.forward.square") {
        SMAppService.openSystemSettingsLoginItems()
      }
      .buttonStyle(.link)
    }
  }
}

private struct HistorySettingsSection: View {
  private enum ClearState { case idle, confirming, clearing, cleared, failed }

  @AppStorage(#keyPath(UserDefaults.recordsHistory)) private var recordsHistory = true
  @State private var state = ClearState.idle

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(isOn: $recordsHistory) {
        Text("Record History").font(.headline)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .toggleStyle(.switch)
      .accessibilityLabel("Record History")
      .onChange(of: recordsHistory) { state = .idle }
      Text("Keeps the last 20 full URLs in memory. Turning this off clears history.")
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
      HStack {
        if state == .confirming {
          Text("Clear all history?")
          Button("Cancel", role: .cancel) { state = .idle }
          Button("Clear", role: .destructive, action: clearHistory)
        } else {
          Button("Clear History…", systemImage: "trash") { state = .confirming }
            .disabled(!recordsHistory || state == .clearing)
          if state == .cleared {
            Text("History cleared.").foregroundStyle(.secondary)
          } else if state == .failed {
            Text("Couldn’t clear history.").foregroundStyle(.red)
          }
        }
      }
    }
  }

  private func clearHistory() {
    state = .clearing
    Task {
      do {
        _ = try await URLHistoryClient.request(.clearHistory)
        state = .cleared
      } catch {
        state = .failed
      }
    }
  }
}

private struct DefaultBrowserSection: View {
  let settings: DefaultBrowserSettings

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 20) {
        Text("Default Browser").font(.headline)
        Spacer()
        Label {
          Text(settings.statusText)
        } icon: {
          Image(systemName: settings.isDefault ? "checkmark.circle.fill" : "minus.circle")
            .foregroundStyle(settings.isDefault ? Color.green : Color.secondary)
        }
        .accessibilityElement(children: .combine)
      }
      HStack {
        if let url = URL(
          string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension?Applications")
        {
          Link(destination: url) {
            Label("Open System Settings", systemImage: "arrow.up.forward.square")
          }
        }
        Spacer()
        if !settings.isDefault {
          Button("Set \(AppIdentity.dispatcherName) as Default…") {
            Task { await settings.makeDefault() }
          }
          .disabled(settings.isChanging)
        }
      }
      if let message = settings.errorMessage {
        Label(message, systemImage: "exclamationmark.triangle")
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

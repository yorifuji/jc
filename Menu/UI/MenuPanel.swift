import JunctionCore
import SwiftUI

struct MenuPanel: View {
  let openSettings: (URL?) -> Void
  let quitJunction: () -> Void
  @State private var snapshot: MenuSnapshot?
  @State private var reloadID = 0

  var body: some View {
    VStack(spacing: 0) {
      MenuHeader(reloadID: $reloadID) { openSettings(nil) }
      Divider()
      if let snapshot {
        ProfilesView(snapshot: snapshot, addRule: openSettings)
          .id(reloadID)
      } else {
        ProgressView("Loading…").controlSize(.small).padding(24)
      }
      Divider()
      MenuFooter(quit: quitJunction)
    }
    .frame(width: 440)
    .task(id: reloadID) {
      let result = await MenuSnapshot.load()
      if !Task.isCancelled { snapshot = result }
    }
    // Reload on the next opening even when Chrome reuses the image filename.
    .onDisappear { snapshot = nil }
  }
}

private struct MenuHeader: View {
  @Binding var reloadID: Int
  let openSettings: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "arrow.triangle.branch")
        .font(.system(size: 19, weight: .semibold))
        .foregroundStyle(.white)
        .frame(width: 34, height: 34)
        .background(.blue.gradient, in: RoundedRectangle(cornerRadius: 9))
        .accessibilityHidden(true)
      Text(AppIdentity.dispatcherName).font(.system(size: 16, weight: .semibold))
      Spacer()
      Button("Reload", systemImage: "arrow.clockwise") { reloadID += 1 }
        .keyboardShortcut("r")
        .help("Reload settings, profiles, and history (⌘R)")
      Button("Settings", systemImage: "slider.horizontal.3") {
        dismiss()
        openSettings()
      }
      .keyboardShortcut(",")
      .help("Settings (⌘,)")
    }
    .buttonStyle(.borderless)
    .labelStyle(.iconOnly)
    .font(.system(size: 15))
    .padding(14)
  }
}

private struct MenuFooter: View {
  let quit: () -> Void

  var body: some View {
    Button("Quit \(AppIdentity.dispatcherName)", action: quit)
      .keyboardShortcut("q")
      .help(
        "Quits both apps and clears history. The next link starts \(AppIdentity.dispatcherDisplayName) again."
      )
      .font(.callout)
      .buttonStyle(.borderless)
      .frame(maxWidth: .infinity, alignment: .trailing)
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
  }
}

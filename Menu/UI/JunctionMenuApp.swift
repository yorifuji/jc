import JunctionCore
import SwiftUI

@main
struct JunctionMenuApp: App {
  @NSApplicationDelegateAdaptor(SettingsWindow.self) private var settingsWindow

  var body: some Scene {
    MenuBarExtra {
      MenuPanel(openSettings: settingsWindow.show, quitJunction: settingsWindow.quitJunction)
    } label: {
      Image(systemName: "arrow.triangle.branch")
        .accessibilityLabel(AppIdentity.menuName)
        .help(AppIdentity.menuName)
    }
    .menuBarExtraStyle(.window)
  }
}

import AppKit
import JunctionCore
import SwiftUI

// Show the same window on the current desktop, even just after a menu-only launch.
@MainActor
final class SettingsWindow: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private var window: NSWindow?
  private let session = SettingsSession()
  private var quitDispatcher = false

  func show(addRuleFor url: URL? = nil) {
    if let url, window?.attachedSheet == nil {
      session.prepareRuleAddition(for: url)
    }
    if window == nil {
      let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 760, height: 574),
        styleMask: [.titled, .closable, .resizable, .miniaturizable],
        backing: .buffered, defer: false)
      window.title = String(localized: "\(AppIdentity.menuName) Settings")
      window.isReleasedWhenClosed = false
      window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
      window.contentMinSize = NSSize(width: 660, height: 494)
      window.delegate = self
      window.contentView = NSHostingView(rootView: SettingsView(window: window, session: session))
      window.center()
      self.window = window
    }
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func windowDidBecomeKey(_ notification: Notification) {
    if window?.attachedSheet == nil { session.requestRefresh() }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    Self.confirmDiscard(in: sender)
  }

  func windowWillClose(_ notification: Notification) {
    window?.contentView = nil
    window = nil
    session.resetEditor()
  }

  func quitJunction() {
    // Installer and system quit requests manage each app separately.
    quitDispatcher = true
    NSApp.terminate(nil)
    quitDispatcher = false
  }

  func applicationWillTerminate(_ notification: Notification) {
    guard quitDispatcher else { return }
    for app in DispatcherStatus.runningSiblings { app.terminate() }
  }

  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard let window else { return .terminateNow }
    if window.attachedSheet != nil {
      show()
      return .terminateCancel
    }
    return Self.confirmDiscard(in: window) ? .terminateNow : .terminateCancel
  }

  static func confirmDiscard(in window: NSWindow) -> Bool {
    guard window.isDocumentEdited else { return true }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
    let alert = NSAlert()
    alert.messageText = String(localized: "Discard unsaved changes?")
    alert.informativeText = String(localized: "Choose Cancel to keep editing your rules.")
    alert.addButton(withTitle: String(localized: "Cancel"))
    alert.addButton(withTitle: String(localized: "Discard Changes")).hasDestructiveAction = true
    return alert.runModal() == .alertSecondButtonReturn
  }
}

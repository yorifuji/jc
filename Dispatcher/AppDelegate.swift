import AppKit
import JunctionCore
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let loader = ConfigurationLoader.standard
  private let chrome = ChromeLauncher()
  private var history = URLHistoryServer()

  func application(_ application: NSApplication, open urls: [URL]) {
    history?.record(urls)
    do {
      if let message = dispatchLinks(urls, using: try loader.load(), open: chrome.open) {
        showError(message)
      }
    } catch {
      showError(error.localizedDescription)
    }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    #if DEBUG
      let arguments = CommandLine.arguments.dropFirst()
      if arguments.first == "--sample-history" {
        history?.record(arguments.dropFirst().compactMap { URL(string: $0) })
      }
    #endif
    guard notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool == true else {
      return
    }
    prepareConfiguration()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    prepareConfiguration()
    return false
  }

  func applicationWillTerminate(_ notification: Notification) {
    history = nil
  }

  private func prepareConfiguration() {
    do {
      _ = try loader.load()
    } catch {
      showError(error.localizedDescription)
    }
  }

  private func showError(_ message: String) {
    let alert = NSAlert()
    alert.messageText = AppIdentity.dispatcherName
    alert.informativeText = message
    alert.alertStyle = .warning
    alert.addButton(withTitle: String(localized: "Close"))
    alert.addButton(withTitle: String(localized: "Show Configuration File in Finder"))
    NSApp.activate()
    if alert.runModal() == .alertSecondButtonReturn {
      NSWorkspace.shared.activateFileViewerSelecting([loader.fileURL])
    }
  }
}

// Open the remaining links before showing a single alert with each distinct error.
func dispatchLinks(
  _ urls: [URL], using configuration: Configuration, open: (URL, String) throws -> Void
) -> String? {
  let router = URLRouter(configuration: configuration)
  var failures: [String] = []
  for url in urls {
    let destination = isWebDocument(url) ? configuration.defaultProfile : router.resolve(url)
    guard let profile = destination else { continue }
    do {
      try open(url, profile)
    } catch {
      failures.append(error.localizedDescription)
    }
  }
  guard failures.count > 1 else { return failures.first }
  let details = Set(failures).sorted().joined(separator: "\n")
  return String(localized: "Couldn’t open \(failures.count) links.\n\(details)")
}

// Local HTML documents opened through the default browser have no domain.
private func isWebDocument(_ url: URL) -> Bool {
  guard url.isFileURL, (url.host() ?? "").isEmpty,
    let type = UTType(filenameExtension: url.pathExtension)
  else { return false }
  return type == .html || type.identifier == "public.xhtml"
}

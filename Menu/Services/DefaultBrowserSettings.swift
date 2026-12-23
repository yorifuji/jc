import AppKit
import JunctionCore
import Observation

@MainActor
@Observable
final class DefaultBrowserSettings {
  private(set) var handlesHTTP = false
  private(set) var handlesHTTPS = false
  private(set) var isChanging = false
  private(set) var errorMessage: String?

  var isDefault: Bool { handlesHTTP && handlesHTTPS }

  var statusText: String {
    switch (handlesHTTP, handlesHTTPS) {
    case (true, true): String(localized: "Set")
    case (false, false): String(localized: "Not set")
    case (true, false): String(localized: "HTTPS not set")
    case (false, true): String(localized: "HTTP not set")
    }
  }

  func refresh(isHandler: @MainActor (String) -> Bool = handles) {
    handlesHTTP = isHandler("http")
    handlesHTTPS = isHandler("https")
    if isDefault { errorMessage = nil }
  }

  func makeDefault(
    beside menu: URL = Bundle.main.bundleURL,
    isHandler: @MainActor (String) -> Bool = handles,
    request: @MainActor (URL, String) async throws -> Void = {
      try await NSWorkspace.shared.setDefaultApplication(at: $0, toOpenURLsWithScheme: $1)
    }
  ) async {
    guard !isChanging else { return }
    isChanging = true
    errorMessage = nil
    defer {
      refresh(isHandler: isHandler)
      isChanging = false
    }

    let name = "\(AppIdentity.dispatcherName).app"
    let url = menu.deletingLastPathComponent().appending(path: name)
    guard Bundle(url: url)?.bundleIdentifier == AppIdentity.dispatcherBundleID else {
      errorMessage = String(
        localized: "Place \(name) in the same folder as \(AppIdentity.menuName).app.")
      return
    }

    do {
      // Approving HTTP can also change HTTPS. Stop after cancellation.
      for scheme in ["http", "https"] where !isHandler(scheme) {
        try await request(url, scheme)
        guard isHandler(scheme) else { return }
      }
    } catch {
      let failure = error as NSError
      if failure.domain == NSCocoaErrorDomain && failure.code == NSUserCancelledError { return }
      // macOS may wrap the user's choice to keep the current browser in a file read error.
      let cause = failure.userInfo[NSUnderlyingErrorKey] as? NSError ?? failure
      if cause.domain == NSOSStatusErrorDomain && cause.code == Int(userCanceledErr) { return }
      errorMessage = String(
        localized:
          "Couldn’t change the default browser. Check Default web browser in System Settings.")
    }
  }

  private static func handles(_ scheme: String) -> Bool {
    guard let url = URL(string: "\(scheme)://example.com/"),
      let handler = NSWorkspace.shared.urlForApplication(toOpen: url)
    else { return false }
    return Bundle(url: handler)?.bundleIdentifier == AppIdentity.dispatcherBundleID
  }
}

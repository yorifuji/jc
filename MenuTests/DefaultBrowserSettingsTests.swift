import Foundation
import JunctionCore
import Testing

@MainActor
final class DefaultBrowserSettingsTests {
  let settings = DefaultBrowserSettings()
  let folder = URL.temporaryDirectory.appending(component: UUID().uuidString)

  deinit { try? FileManager.default.removeItem(at: folder) }

  @Test(arguments: [
    ([], "Not set"), (["http"], "HTTPS not set"),
    (["https"], "HTTP not set"), (["http", "https"], "Set"),
  ])
  func requestsOnlyMissingSchemes(_ initial: [String], _ status: String) async throws {
    let menu = try makeMenuURL()
    var handled = initial
    var requested: [String] = []
    settings.refresh { handled.contains($0) }
    #expect(settings.statusText == status)
    #expect(settings.isDefault == (initial.count == 2))
    await settings.makeDefault(
      beside: menu, isHandler: { handled.contains($0) },
      request: { url, scheme in
        #expect(settings.isChanging)
        #expect(url.lastPathComponent == "\(AppIdentity.dispatcherName).app")
        #expect(url.deletingLastPathComponent() == menu.deletingLastPathComponent())
        requested.append(scheme)
        handled.append(scheme)
      })
    #expect(requested == ["http", "https"].filter { !initial.contains($0) })
    #expect(settings.isDefault)
    #expect(!settings.isChanging)
    #expect(settings.errorMessage == nil)
  }

  enum Outcome: CaseIterable { case both, cancelled, cancelledInSystemDialog, unchanged, failed }

  @Test(arguments: Outcome.allCases)
  func stopsAfterFirstRequest(_ result: Outcome) async throws {
    let menu = try makeMenuURL()
    var handled = false
    var requested: [String] = []
    await settings.makeDefault(
      beside: menu, isHandler: { _ in handled },
      request: { _, scheme in
        requested.append(scheme)
        switch result {
        case .both: handled = true
        case .cancelled: throw CocoaError(.userCancelled)
        case .cancelledInSystemDialog:
          let cause = NSError(domain: NSOSStatusErrorDomain, code: Int(userCanceledErr))
          throw CocoaError(.fileReadUnknown, userInfo: [NSUnderlyingErrorKey: cause])
        case .failed: throw CocoaError(.fileReadUnknown)
        case .unchanged: break
        }
      })
    #expect(requested == ["http"])
    #expect(settings.isDefault == (result == .both))
    #expect((settings.errorMessage != nil) == (result == .failed))
    #expect(!settings.isChanging)
  }

  @Test
  func refreshesAfterPartialChangeAndReturnFromSystemSettings() async throws {
    let menu = try makeMenuURL()
    var handlesHTTP = false
    await settings.makeDefault(
      beside: menu, isHandler: { $0 == "http" && handlesHTTP },
      request: { _, scheme in
        if scheme == "https" { throw CocoaError(.fileReadUnknown) }
        handlesHTTP = true
      })
    #expect(settings.handlesHTTP && !settings.handlesHTTPS)
    #expect(!settings.isDefault)
    #expect(settings.errorMessage != nil)
    settings.refresh { _ in true }
    #expect(settings.isDefault)
    #expect(settings.errorMessage == nil)
  }

  @Test
  func rejectsWrongDispatcher() async throws {
    let menu = try makeMenuURL(bundleID: "example.other")
    await settings.makeDefault(
      beside: menu, isHandler: { _ in false },
      request: { _, _ in
        Issue.record("Selected a different app.")
      })
    #expect(settings.errorMessage?.contains("\(AppIdentity.dispatcherName).app") == true)
  }

  private func makeMenuURL(bundleID: String = AppIdentity.dispatcherBundleID) throws -> URL {
    let contents = folder.appending(path: "\(AppIdentity.dispatcherName).app/Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    let plist = try PropertyListEncoder().encode(["CFBundleIdentifier": bundleID])
    try plist.write(to: contents.appending(path: "Info.plist"))
    return folder.appending(path: "\(AppIdentity.menuName).app")
  }
}

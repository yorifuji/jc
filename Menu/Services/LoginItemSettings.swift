import Observation
import ServiceManagement

@MainActor
protocol LoginItemService {
  var status: SMAppService.Status { get }
  func register() throws
  func unregister() throws
}

extension SMAppService: LoginItemService {}

@MainActor
@Observable
final class LoginItemSettings {
  private let service: any LoginItemService

  private(set) var status: SMAppService.Status
  private(set) var errorMessage: String?

  var canChange: Bool {
    switch status {
    // Allow registration when macOS reports .notFound before the first attempt.
    case .enabled, .notRegistered, .notFound: true
    case .requiresApproval: false
    @unknown default: false
    }
  }

  var isEnabled: Bool {
    get { status == .enabled }
    set { setEnabled(newValue) }
  }

  init(service: any LoginItemService = SMAppService.mainApp) {
    self.service = service
    self.status = service.status
  }

  func refresh() {
    errorMessage = nil
    status = service.status
  }

  private func setEnabled(_ enabled: Bool) {
    refresh()
    guard canChange, isEnabled != enabled else { return }

    do {
      if enabled {
        try service.register()
      } else {
        try service.unregister()
      }
    } catch {
      errorMessage =
        enabled
        ? String(localized: "Couldn’t enable the login item. \(error.localizedDescription)")
        : String(localized: "Couldn’t disable the login item. \(error.localizedDescription)")
    }

    status = service.status
    if status == .requiresApproval || isEnabled == enabled {
      errorMessage = nil
    } else if errorMessage == nil {
      errorMessage = String(
        localized: "Couldn’t confirm the change. Check Login Items in System Settings.")
    }
  }
}

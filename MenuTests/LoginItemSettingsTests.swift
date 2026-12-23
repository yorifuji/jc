import Foundation
import ServiceManagement
import Testing

@MainActor
struct LoginItemSettingsTests {
  private let service = FakeLoginItemService()

  @Test
  func enablesAndDisablesLoginItem() {
    let settings = LoginItemSettings(service: service)

    settings.isEnabled = true
    #expect(settings.status == .enabled)
    #expect(settings.isEnabled)
    #expect(service.calls == [.register])

    settings.isEnabled = false
    #expect(settings.status == .notRegistered)
    #expect(!settings.isEnabled)
    #expect(service.calls == [.register, .unregister])
  }

  @Test
  func readsAtInitializationAndRefreshWithoutChangingSystemState() {
    let settings = LoginItemSettings(service: service)
    #expect(settings.status == .notRegistered)
    #expect(service.calls.isEmpty)

    service.status = .enabled
    settings.refresh()
    #expect(settings.status == .enabled)
    #expect(service.calls.isEmpty)
  }

  @Test
  func doesNotRegisterAgainWhileApprovalIsPending() {
    service.status = .requiresApproval
    let settings = LoginItemSettings(service: service)

    settings.isEnabled = true

    #expect(settings.status == .requiresApproval)
    #expect(!settings.canChange)
    #expect(!settings.isEnabled)
    #expect(settings.errorMessage == nil)
    #expect(service.calls.isEmpty)
  }

  @Test
  func reportsRegistrationFailureAndRefreshesStatus() {
    service.error = CocoaError(.fileWriteUnknown)
    let settings = LoginItemSettings(service: service)

    settings.isEnabled = true

    #expect(settings.status == .notRegistered)
    #expect(settings.errorMessage?.contains("Couldn’t enable the login item") == true)
    #expect(service.calls == [.register])
  }

  @Test
  func reportsUnregistrationFailureAndRefreshesStatus() {
    service.status = .enabled
    service.error = CocoaError(.fileWriteUnknown)
    let settings = LoginItemSettings(service: service)

    settings.isEnabled = false

    #expect(settings.status == .enabled)
    #expect(settings.errorMessage?.contains("Couldn’t disable the login item") == true)
    #expect(service.calls == [.unregister])
  }

  @Test
  func firstRegistrationCanStartFromNotFound() {
    service.status = .notFound
    let settings = LoginItemSettings(service: service)
    #expect(!settings.isEnabled)
    #expect(settings.canChange)
    #expect(service.calls.isEmpty)
    settings.isEnabled = true
    #expect(settings.isEnabled)
    #expect(service.calls == [.register])
  }

  @Test
  func registrationCanRequireSystemApproval() {
    service.statusAfterRegistration = .requiresApproval
    let settings = LoginItemSettings(service: service)
    settings.isEnabled = true
    #expect(settings.status == .requiresApproval)
    #expect(!settings.isEnabled)
    #expect(!settings.canChange)
    #expect(settings.errorMessage == nil)

    service.status = .enabled
    settings.refresh()
    #expect(settings.isEnabled)
    #expect(settings.canChange)
    #expect(service.calls == [.register])
  }

  @Test
  func checksExternalChangesBeforeRegisteringOrRemoving() {
    let settings = LoginItemSettings(service: service)
    service.status = .enabled
    settings.isEnabled = true
    #expect(settings.isEnabled)
    #expect(service.calls.isEmpty)

    service.status = .notRegistered
    settings.isEnabled = false
    #expect(!settings.isEnabled)
    #expect(service.calls.isEmpty)
  }

  @Test
  func displaysErrorIfRegistrationDoesNotTakeEffect() {
    service.status = .notFound
    service.statusAfterRegistration = .notFound
    let settings = LoginItemSettings(service: service)
    settings.isEnabled = true
    #expect(!settings.isEnabled)
    #expect(settings.errorMessage != nil)

    service.status = .enabled
    settings.refresh()
    #expect(settings.isEnabled)
    #expect(settings.errorMessage == nil)
  }
}

@MainActor
private final class FakeLoginItemService: LoginItemService {
  enum Operation { case register, unregister }

  var status: SMAppService.Status = .notRegistered
  var statusAfterRegistration: SMAppService.Status = .enabled
  var error: Error?
  private(set) var calls: [Operation] = []

  func register() throws {
    calls.append(.register)
    if let error { throw error }
    status = statusAfterRegistration
  }

  func unregister() throws {
    calls.append(.unregister)
    if let error { throw error }
    status = .notRegistered
  }
}

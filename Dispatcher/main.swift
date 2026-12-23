import AppKit

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate

// NSApplication holds its delegate weakly. Retain it while waiting for events.
withExtendedLifetime(delegate) {
  application.run()
}

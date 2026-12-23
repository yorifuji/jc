import Foundation
import JunctionCore
import SwiftUI

enum MenuSettings: Equatable, Sendable {
  case available(defaultProfile: String)
  case missing
  case invalid(String)

  static func read(from loader: ConfigurationLoader = .standard) -> Self {
    do {
      // Opening the menu alone must leave a missing configuration untouched.
      guard let configuration = try loader.loadIfPresent() else { return .missing }
      return .available(defaultProfile: configuration.defaultProfile)
    } catch {
      return .invalid(error.localizedDescription)
    }
  }

  var defaultProfile: String? {
    if case .available(let directory) = self { return directory }
    return nil
  }
}

struct MenuSnapshot: Sendable {
  let settings: MenuSettings
  let profiles: Result<[ChromeProfile], any Error>
  let icons: [ChromeProfile.ID: Image]

  static func load() async -> Self {
    let profiles = Result { try ChromeProfileDetector().load() }
    var icons: [ChromeProfile.ID: Image] = [:]
    // Keep the original image size from changing the height of standard menu rows.
    for profile in (try? profiles.get()) ?? [] {
      guard let url = profile.pictureURL, let picture = NSImage(contentsOf: url) else { continue }
      let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
        NSBezierPath(ovalIn: rect).addClip()
        picture.draw(in: rect)
        return true
      }
      icons[profile.id] = Image(nsImage: icon)
    }
    return Self(settings: MenuSettings.read(), profiles: profiles, icons: icons)
  }
}

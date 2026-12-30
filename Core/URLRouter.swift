import Foundation

public struct URLRouter: Sendable {
  private let configuration: Configuration

  public init(configuration: Configuration) {
    self.configuration = configuration
  }

  public func resolve(_ url: URL) -> String? {
    decision(for: url)?.profile
  }

  package func decision(for url: URL) -> (profile: String, ruleIndex: Int?)? {
    guard let target = RoutingURL(url) else { return nil }
    let scope = RuleScope(target)
    if let ruleIndex = configuration.rules.firstIndex(where: {
      $0.enabled && $0.scope?.covers(scope) == true
    }) {
      return (configuration.rules[ruleIndex].profile, ruleIndex)
    }
    return (configuration.defaultProfile, nil)
  }
}

package struct RoutingURL: Sendable {
  private let url: URL
  package let host: String

  package init?(_ url: URL) {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: true),
      let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
      let rawHost = url.host(percentEncoded: false), !rawHost.isEmpty
    else { return nil }
    // A port can be present even when its digits overflow Int.
    if components.rangeOfPort != nil {
      guard let port = components.port, (0...65_535).contains(port) else { return nil }
    }
    self.url = url
    host = RuleScope.normalizedHost(rawHost)
  }

  package var pathSegments: [String] {
    // Split before decoding so %2F stays inside its path component.
    let segments = url.path(percentEncoded: true).components(separatedBy: "/").dropFirst()
    var result: [String] = []
    for segment in segments {
      let value = segment.removingPercentEncoding ?? segment
      switch value {
      case ".": continue
      case "..": _ = result.popLast()
      default: result.append(value)
      }
    }
    return result
  }
}

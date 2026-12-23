import AppKit

func stop(_ reason: String) -> Never {
  FileHandle.standardError.write(Data((reason + "\n").utf8))
  exit(1)
}

let usage = """
  xcrun swift ax.swift /path/to/App.app
  xcrun swift ax.swift /path/to/App.app PID windows
  xcrun swift ax.swift /path/to/App.app PID [--status] tree
  xcrun swift ax.swift /path/to/App.app PID [--status] read|press ROLE id=ID|label=LABEL|only
  xcrun swift ax.swift /path/to/App.app PID [--status] set|expect ROLE id=ID|label=LABEL|only VALUE
  xcrun swift ax.swift /path/to/App.app PID expect AXStaticText any VALUE
  """
var args = CommandLine.arguments.dropFirst()
guard let path = args.popFirst() else { stop(usage) }
let bundle = URL(fileURLWithPath: path).resolvingSymlinksInPath()
guard bundle.pathExtension == "app", let identifier = Bundle(url: bundle)?.bundleIdentifier else {
  stop("The specified .app was not found.")
}
let instances = NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter {
  $0.bundleURL?.resolvingSymlinksInPath().path == bundle.path && !$0.isTerminated
}
if args.isEmpty {
  guard !instances.isEmpty else { stop("The app at the specified path is not running.") }
  for item in instances { print(item.processIdentifier, bundle.path) }
  exit(0)
}
guard let pid = pid_t(args.removeFirst()), pid > 0,
  let target = instances.first(where: { $0.processIdentifier == pid })
else {
  stop("The specified PID does not match the app at this path.")
}
let status = args.first == "--status"
if status { args.removeFirst() }
guard let command = args.popFirst() else { stop(usage) }
if command == "windows" && !status && args.isEmpty {
  let list =
    CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
    as? [[String: Any]] ?? []
  for window in list where window[kCGWindowOwnerPID as String] as? pid_t == pid {
    if let id = window[kCGWindowNumber as String] as? Int,
      let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
      let width = bounds["Width"], let height = bounds["Height"]
    {
      print(id, "\(Int(width))×\(Int(height))")
    }
  }
  exit(0)
}

guard AXIsProcessTrusted() else {
  stop("Check Accessibility permissions for the app running this verification.")
}
let app = AXUIElementCreateApplication(pid)
AXUIElementSetMessagingTimeout(app, 1)

func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
  var value: CFTypeRef?
  let error = AXUIElementCopyAttributeValue(element, name as CFString, &value)
  switch error {
  case .success: return value
  case .attributeUnsupported, .noValue: return nil
  // Some menu bar items return failure when an optional attribute is unavailable.
  case .failure where ["AXIdentifier", "AXTitle", "AXDescription", "AXSubrole"].contains(name):
    return nil
  default: stop("\(name) failed to read (\(error.rawValue)). Inspect the current screen.")
  }
}

func text(_ element: AXUIElement, _ name: String) -> String {
  attr(element, name) as? String ?? ""
}

func inspect(_ visit: (AXUIElement, String, Int) -> Void) {
  guard !target.isTerminated else { stop("The target app has quit.") }
  var remaining = 600
  func walk(_ node: AXUIElement, depth: Int) {
    guard remaining > 0 && depth < 40 else {
      stop("Reached the search limit. Narrow the window or target scope.")
    }
    remaining -= 1
    guard text(node, "AXSubrole") != "AXSecureTextField" else { return }
    visit(node, text(node, "AXRole"), depth)
    for child in attr(node, "AXChildren") as? [AXUIElement] ?? [] {
      walk(child, depth: depth + 1)
    }
  }
  if status {
    guard let bar = attr(app, "AXExtrasMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID() else {
      stop("Could not read menu bar items.")
    }
    walk(bar as! AXUIElement, depth: 0)
  } else {
    let windows = attr(app, "AXWindows") as? [AXUIElement] ?? []
    // AXFocusedWindow may be available from the same process even when AXWindows is empty.
    if windows.isEmpty, let value = attr(app, "AXFocusedWindow"),
      CFGetTypeID(value) == AXUIElementGetTypeID()
    {
      let focused = value as! AXUIElement
      var owner: pid_t = 0
      if AXUIElementGetPid(focused, &owner) == .success, owner == pid {
        walk(focused, depth: 0)
      }
    } else {
      for window in windows { walk(window, depth: 0) }
    }
  }
}

if command == "tree" && args.isEmpty {
  // Read input and result text only by selecting the necessary element.
  var empty = true
  inspect { node, role, depth in
    empty = false
    let names = ["AXIdentifier", "AXTitle", "AXDescription"].compactMap { key -> String? in
      let string = text(node, key)
      return string.isEmpty ? nil : "\(key)=\(String(string.prefix(90)).debugDescription)"
    }
    print(String(repeating: "  ", count: depth) + ([role] + names).joined(separator: " "))
  }
  if empty {
    stop(
      "No target UI was found. Check whether the app is running, the panel is open, and whether --status is needed."
    )
  }
  exit(0)
}
guard let role = args.popFirst(), let selector = args.popFirst(),
  (command == "expect" && role == "AXStaticText" && selector == "any") || selector == "only"
    || (selector.hasPrefix("id=") && selector.count > 3)
    || (selector.hasPrefix("label=") && selector.count > 6),
  (["read", "press"].contains(command) && args.isEmpty)
    || (["set", "expect"].contains(command) && args.count == 1)
else { stop(usage) }

func findOne() -> AXUIElement? {
  var found: AXUIElement?
  inspect { node, actual, _ in
    guard actual == role else { return }
    if selector == "any" {
      if readValue(node) == args.first { found = node }
      return
    }
    guard
      selector == "only" || selector == "id=" + text(node, "AXIdentifier")
        || selector == "label=" + text(node, "AXTitle")
        || selector == "label=" + text(node, "AXDescription")
    else { return }
    guard found == nil else { stop("Multiple elements matched. Specify a unique identifier.") }
    found = node
  }
  return found
}

func readValue(_ element: AXUIElement) -> String? {
  guard let value = attr(element, "AXValue") else { return nil }
  return (value as? String) ?? (value as? NSNumber)?.stringValue
}

// Enter text or click once. During updates, repeat reads only.
if command == "expect", let expected = args.first {
  let deadline = ProcessInfo.processInfo.systemUptime + 4
  repeat {
    if let node = findOne(), readValue(node) == expected {
      print("Matched")
      exit(0)
    }
    Thread.sleep(forTimeInterval: 0.15)
  } while ProcessInfo.processInfo.systemUptime < deadline
  stop(
    "The expected value was not found before the timeout. Inspect the actual value with tree and read."
  )
}
guard let node = findOne() else { stop("No matching element was found.") }
if command == "read" {
  guard let value = readValue(node) else { stop("Could not read a string or numeric AXValue.") }
  print(value)
  exit(0)
}
var owner: pid_t = 0
guard AXUIElementGetPid(node, &owner) == .success, owner == pid, !target.isTerminated,
  attr(node, "AXEnabled") as? Bool != false
else { stop("The target changed or cannot be operated.") }
let result: AXError
if command == "press" {
  result = AXUIElementPerformAction(node, kAXPressAction as CFString)
} else if command == "set", ["AXTextField", "AXTextArea"].contains(role), let input = args.first {
  result = AXUIElementSetAttributeValue(node, kAXValueAttribute as CFString, input as CFString)
} else {
  stop("Use set with a text input field.")
}
guard result == .success else {
  stop(
    "Could not confirm the operation (\(result.rawValue)). Re-read the screen before trying again.")
}

import AppKit

struct InstallError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

@discardableResult
func run(_ tool: String, _ arguments: [String]) throws -> String {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: tool)
  process.arguments = arguments
  let pipe = Pipe()
  process.standardOutput = pipe
  try process.run()
  let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    throw InstallError("\(tool) failed to run.\n\(output)")
  }
  return output
}

let workspace = NSWorkspace.shared
let files = FileManager.default
let applications = URL.homeDirectory.appending(path: "Applications", directoryHint: .isDirectory)
let targets = ["Junction Debug.app", "Junction Menu Debug.app"].map {
  applications.appending(component: $0)
}
let config = URL.applicationSupportDirectory.appending(path: "Junction Debug/config.json")

@MainActor
func browsers() -> [URL?] {
  ["http", "https"].map { workspace.urlForApplication(toOpen: URL(string: "\($0)://example.org")!) }
}

@MainActor
func running(_ target: URL) -> NSRunningApplication? {
  workspace.runningApplications.first {
    $0.bundleURL?.resolvingSymlinksInPath().path == target.path && !$0.isTerminated
  }
}

@MainActor
func launch(_ target: URL) async throws -> NSRunningApplication {
  let options = NSWorkspace.OpenConfiguration()
  options.activates = false
  return try await workspace.openApplication(at: target, configuration: options)
}

@MainActor
func install(sources: URL) async throws {
  let dispatcher = Bundle(url: sources.appending(component: targets[0].lastPathComponent))
  guard
    let version = dispatcher?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
    let build = dispatcher?.object(forInfoDictionaryKey: "CFBundleVersion") as? String
  else { throw InstallError("Could not read the Debug build version.") }
  try files.createDirectory(at: applications, withIntermediateDirectories: true)
  guard applications.resolvingSymlinksInPath().path == applications.path else {
    throw InstallError("Expected an Applications directory inside your home folder.")
  }
  for target in targets {
    let source = sources.appending(component: target.lastPathComponent)
    guard let bundle = Bundle(url: source), let id = bundle.bundleIdentifier,
      bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == version,
      bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String == build
    else { throw InstallError("Missing or mismatched Debug build at \(source.path).") }
    try run("/usr/bin/codesign", ["--verify", "--strict", source.path])
    if files.fileExists(atPath: target.path),
      target.resolvingSymlinksInPath().path != target.path
        || Bundle(url: target)?.bundleIdentifier != id
    {
      throw InstallError("Refusing to replace an unrelated item at \(target.path).")
    }
    if let other = NSRunningApplication.runningApplications(withBundleIdentifier: id)
      .first(where: { $0.bundleURL?.resolvingSymlinksInPath().path != target.path })
    {
      throw InstallError("Quit \(other.bundleURL?.path ?? id) before installing the local build.")
    }
  }
  let previousBrowsers = browsers()
  let previousConfig =
    files.fileExists(atPath: config.path) ? try Data(contentsOf: config) : nil
  let backup = try files.url(
    for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: applications, create: true)
  var stopped: [URL] = []
  var replaced: [URL] = []
  do {
    // Do not stop the Dispatcher if the Menu cannot quit because of unsaved edits or an open sheet.
    for target in targets.reversed() {
      guard let app = running(target) else { continue }
      print("Quitting \(target.lastPathComponent) (PID \(app.processIdentifier)).")
      guard app.terminate() else {
        throw InstallError("Couldn’t request that \(target.path) quit.")
      }
      for _ in 0..<200 {
        if app.isTerminated { break }
        try await Task.sleep(for: .milliseconds(100))
      }
      guard app.isTerminated else {
        throw InstallError("\(target.lastPathComponent) did not quit. Check for unsaved edits.")
      }
      stopped.append(target)
    }

    for target in targets {
      let name = target.lastPathComponent
      if files.fileExists(atPath: target.path) {
        try files.moveItem(at: target, to: backup.appending(component: name))
      }
      replaced.append(target)
      let source = sources.appending(component: name)
      try files.copyItem(at: source, to: target)
      try run("/usr/bin/codesign", ["--verify", "--strict", target.path])
      let binary = "Contents/MacOS/\(target.deletingPathExtension().lastPathComponent)"
      guard
        files.contentsEqual(
          atPath: source.appending(path: binary).path, andPath: target.appending(path: binary).path)
      else { throw InstallError("\(target.path) does not match this build.") }
    }
  } catch {
    // If the update is cancelled or fails, restore the old pair and relaunch only apps we stopped.
    for target in replaced.reversed() {
      let old = backup.appending(component: target.lastPathComponent)
      if files.fileExists(atPath: target.path) { try files.removeItem(at: target) }
      if files.fileExists(atPath: old.path) { try files.moveItem(at: old, to: target) }
    }
    try? files.removeItem(at: backup)
    for target in stopped.reversed() where running(target) == nil {
      _ = try? await launch(target)
    }
    throw error
  }
  try files.removeItem(at: backup)

  for target in targets {
    let app = try await launch(target)
    let pid = String(app.processIdentifier)
    let info = try run(
      "/usr/bin/lsappinfo",
      [
        "info", "-only", "pid", "-only", "CFBundleShortVersionString", "-only", "CFBundleVersion",
        pid,
      ]
    ).components(separatedBy: "\n")
    guard app.bundleURL?.resolvingSymlinksInPath().path == target.path, !app.isTerminated,
      info.contains("\"pid\"=\(pid)"),
      info.contains("\"CFBundleShortVersionString\"=\"\(version)\""),
      info.contains("\"CFBundleVersion\"=\"\(build)\"")
    else {
      throw InstallError(
        "\(target.path) could not be verified at the expected location and version.")
    }
    print("\(target.path)  \(version) (\(build))  PID \(pid)")
  }
  guard previousBrowsers == browsers() else {
    throw InstallError("The default browser changed during installation.")
  }
  if let previousConfig, try Data(contentsOf: config) != previousConfig {
    throw InstallError("The configuration file changed during installation.")
  }
  print("Both apps are updated. The default browser and configuration file are unchanged.")
}

guard CommandLine.arguments.count == 2 else {
  print("Run make install from the repository root.")
  exit(1)
}

do {
  try await install(sources: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
  FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
  exit(1)
}

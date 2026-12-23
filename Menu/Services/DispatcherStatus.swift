import AppKit
import JunctionCore

struct AppVersion: Equatable, Sendable {
  let version: String
  let build: String

  var displayName: String { "\(version) (\(build))" }
}

struct DispatcherInstance: Identifiable, Equatable, Sendable {
  let pid: Int32
  let bundleURL: URL?
  let version: AppVersion?

  var id: Int32 { pid }
}

enum DispatcherStatus {
  static let bundleID = AppIdentity.dispatcherBundleID

  // History and Quit target the local copy even if other builds are running.
  static var runningSiblings: [NSRunningApplication] {
    let expected = HistoryIPC.siblingURL(AppIdentity.dispatcherName)
    return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter {
      $0.bundleURL?.resolvingSymlinksInPath().path == expected.path
    }
  }

  // Only run an external process to read versions when the Information tab opens.
  @MainActor
  static func loadInstances() async -> [DispatcherInstance] {
    let applications = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    return await withTaskGroup(of: DispatcherInstance.self) { group in
      for app in applications {
        let pid = app.processIdentifier
        let path = app.bundleURL
        group.addTask {
          DispatcherInstance(pid: pid, bundleURL: path, version: readVersion(for: pid))
        }
      }
      var result: [DispatcherInstance] = []
      for await instance in group {
        result.append(instance)
      }
      return result.sorted { $0.pid < $1.pid }
    }
  }

  // Read the running version because the Info.plist on disk may belong to a newer installation.
  private static func readVersion(for pid: Int32) -> AppVersion? {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(filePath: "/usr/bin/lsappinfo")
    process.arguments = [
      "info", "-only", "CFBundleShortVersionString", "-only", "CFBundleVersion", "-only", "pid",
      String(pid),
    ]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do {
      try process.run()
      // Keep the menu responsive even if lsappinfo stalls.
      let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
      DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: timeout)
      defer { timeout.cancel() }
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      guard process.terminationStatus == 0 else { return nil }
      return parseVersionOutput(String(decoding: data, as: UTF8.self), expectedPID: pid)
    } catch {
      return nil
    }
  }

  static func parseVersionOutput(_ output: String, expectedPID: Int32) -> AppVersion? {
    var values: [String: String] = [:]
    for line in output.split(whereSeparator: \.isNewline) {
      let parts = line.split(separator: "=", maxSplits: 1).map {
        $0.trimmingCharacters(in: .whitespaces)
      }
      guard parts.count == 2, values.updateValue(parts[1], forKey: parts[0]) == nil else {
        return nil
      }
    }
    func field(_ name: String) -> String? {
      guard let value = values["\"\(name)\""], value.count > 2,
        value.first == "\"", value.last == "\""
      else { return nil }
      return String(value.dropFirst().dropLast())
    }
    guard values["\"pid\""] == String(expectedPID),
      let version = field("CFBundleShortVersionString"),
      let build = field("CFBundleVersion")
    else { return nil }
    return AppVersion(version: version, build: build)
  }
}

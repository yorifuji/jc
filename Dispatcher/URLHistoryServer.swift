import Foundation
import JunctionCore
import os

final class URLHistoryServer {
  private let history = OSAllocatedUnfairLock(initialState: URLHistory())
  private let listener: DispatchSourceRead
  private let settings = UserDefaults(suiteName: AppIdentity.menuBundleID)
  private let observation: NSKeyValueObservation?

  init?() {
    let path = HistoryIPC.path(for: getpid())
    // A previous process with this PID may have left its socket behind after a crash.
    if (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType)
      == .typeSocket
    {
      unlink(path)
    }
    guard let fd = try? HistoryIPC.open(pid: getpid(), operation: Darwin.bind) else { return nil }
    guard chmod(path, 0o600) == 0, fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
      fcntl(fd, F_SETFL, O_NONBLOCK) == 0, listen(fd, 4) == 0
    else {
      close(fd)
      unlink(path)
      return nil
    }
    listener = DispatchSource.makeReadSource(
      fileDescriptor: fd, queue: DispatchQueue(label: "Junction.History"))
    listener.setCancelHandler { close(fd) }
    listener.setEventHandler { [history] in
      let client = accept(fd, nil, nil)
      guard client >= 0 else { return }
      defer { close(client) }
      // Keep accepting URLs while checking signatures, communicating, and encoding results.
      var byte: UInt8 = 0
      guard fcntl(client, F_SETFL, 0) == 0,
        (try? HistoryIPC.prepare(client, peer: AppIdentity.menuName)) != nil,
        read(client, &byte, 1) == 1, let command = HistoryCommand(rawValue: byte)
      else { return }
      let snapshot = history.withLock { buffer in
        if command == .clearHistory { buffer.clear() }
        return buffer.entries
      }
      let file = FileHandle(fileDescriptor: client, closeOnDealloc: false)
      try? file.write(contentsOf: JSONEncoder().encode(snapshot))
    }
    // Discard existing history as soon as Menu turns off recording.
    observation = settings?.observe(\.recordsHistory, options: [.initial]) {
      [history] settings, _ in
      let enabled = settings.recordsHistory
      history.withLock { $0.isEnabled = enabled }
    }
    listener.resume()
  }

  func record(_ urls: [URL]) {
    history.withLock { $0.record(urls) }
  }

  deinit {
    listener.cancel()
    unlink(HistoryIPC.path(for: getpid()))
  }
}

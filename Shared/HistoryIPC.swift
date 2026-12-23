import Foundation
import JunctionCore
import Security

extension UserDefaults {
  @objc dynamic var recordsHistory: Bool {
    object(forKey: #keyPath(UserDefaults.recordsHistory)) as? Bool ?? true
  }
}

struct URLHistoryEntry: Codable, Equatable, Identifiable, Sendable {
  let id: UUID
  let url: URL
  let receivedAt: Date
}

// Each connection receives a one-byte command and returns a JSON history array before closing.
enum HistoryCommand: UInt8, Sendable {
  case getHistory = 1
  case clearHistory = 2
}

enum HistoryIPC {
  enum Failure: Error { case unavailable }

  // Give each Dispatcher process its own socket, including multiple copies of the same build.
  static func path(for pid: pid_t) -> String {
    URL.temporaryDirectory.appending(component: "jc-history-\(pid).sock").path(
      percentEncoded: false)
  }

  static func open(
    pid: pid_t, operation: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32
  ) throws -> Int32 {
    var address = sockaddr_un()
    let path = path(for: pid)
    guard path.utf8.count < MemoryLayout.size(ofValue: address.sun_path) else {
      throw Failure.unavailable
    }
    let size = socklen_t(MemoryLayout<sockaddr_un>.size)
    address.sun_family = sa_family_t(AF_UNIX)
    address.sun_len = UInt8(size)
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
    let fd = socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else { throw Failure.unavailable }
    let result = withUnsafePointer(to: &address) { pointer in
      pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { operation(fd, $0, size) }
    }
    guard result == 0 else {
      close(fd)
      throw Failure.unavailable
    }
    return fd
  }

  static func prepare(_ fd: Int32, peer: String) throws {
    var one: Int32 = 1
    var limit = timeval(tv_sec: 1, tv_usec: 0)
    let size = socklen_t(MemoryLayout<timeval>.size)
    guard fcntl(fd, F_SETFD, FD_CLOEXEC) == 0,
      setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size)) == 0,
      setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, size) == 0,
      setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, size) == 0,
      isTrusted(fd, peer: peer)
    else { throw Failure.unavailable }
  }

  // A PID or app name alone cannot identify the peer. Use the kernel audit token
  // to verify the matching app and user in both directions.
  private static func isTrusted(_ fd: Int32, peer: String) -> Bool {
    var uid = uid_t()
    var gid = gid_t()
    var token = audit_token_t()
    var size = socklen_t(MemoryLayout<audit_token_t>.size)
    guard getpeereid(fd, &uid, &gid) == 0, uid == geteuid(),
      getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0,
      size == MemoryLayout<audit_token_t>.size
    else { return false }
    let attributes =
      [kSecGuestAttributeAudit: Data(bytes: &token, count: Int(size))] as CFDictionary
    var guest: SecCode?
    var signed: SecStaticCode?
    var path: CFURL?
    let sibling = siblingURL(peer)
    guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &guest) == errSecSuccess, let guest,
      SecCodeCopyStaticCode(guest, [], &signed) == errSecSuccess, let signed,
      SecCodeCopyPath(signed, [], &path) == errSecSuccess, let path,
      (path as URL).resolvingSymlinksInPath().path == sibling.path,
      let requirement = requirement(for: sibling, peer: peer)
    else { return false }
    return SecCodeCheckValidity(guest, [], requirement) == errSecSuccess
  }

  static func siblingURL(_ name: String) -> URL {
    Bundle.main.bundleURL.deletingLastPathComponent()
      .appending(component: "\(name).app").resolvingSymlinksInPath()
  }

  private static func requirement(for sibling: URL, peer: String) -> SecRequirement? {
    var ownCode: SecStaticCode?
    var info: CFDictionary?
    let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
    guard
      SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &ownCode) == errSecSuccess,
      let ownCode, SecCodeCopySigningInformation(ownCode, flags, &info) == errSecSuccess,
      let info = info as? [String: Any]
    else { return nil }

    var requirement: SecRequirement?
    let id =
      peer == AppIdentity.menuName ? AppIdentity.menuBundleID : AppIdentity.dispatcherBundleID
    if let team = info[kSecCodeInfoTeamIdentifier as String] as? String {
      let rule =
        "anchor apple generic and identifier \"\(id)\" and certificate leaf[subject.OU] = \"\(team)\""
      SecRequirementCreateWithString(rule as CFString, [], &requirement)
    } else {
      // For ad hoc builds, accept only the code hash of the app in the same directory.
      var expected: SecStaticCode?
      guard Bundle(url: sibling)?.bundleIdentifier == id,
        SecStaticCodeCreateWithPath(sibling as CFURL, [], &expected) == errSecSuccess, let expected
      else { return nil }
      SecCodeCopyDesignatedRequirement(expected, [], &requirement)
    }
    return requirement
  }
}

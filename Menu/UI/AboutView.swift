import AppKit
import JunctionCore
import SwiftUI

struct AboutView: View {
  @State private var instances: [DispatcherInstance]?

  private var appVersion: String {
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    return "\(version ?? "—") (\(build ?? "—"))"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 14) {
        Image(nsImage: NSApp.applicationIconImage)
          .resizable()
          .frame(width: 56, height: 56)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(AppIdentity.dispatcherName).font(.title2.bold())
          Text("Route links to the right profile.").foregroundStyle(.secondary)
        }
      }

      Group {
        AppDetails(
          name: AppIdentity.menuName, version: appVersion,
          pid: ProcessInfo.processInfo.processIdentifier,
          bundleURL: Bundle.main.bundleURL)
        if let instances {
          if instances.isEmpty {
            LabeledContent(
              AppIdentity.dispatcherDisplayName, value: String(localized: "Not running"))
          }
          ForEach(instances) { instance in
            AppDetails(
              name: AppIdentity.dispatcherDisplayName,
              version: instance.version?.displayName ?? String(localized: "Unknown"),
              pid: instance.pid, bundleURL: instance.bundleURL)
          }
        } else {
          ProgressView("Loading details for \(AppIdentity.dispatcherDisplayName)…").controlSize(
            .small)
        }
      }
      .padding(16)
      .background(.background, in: RoundedRectangle(cornerRadius: 10))
      .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .textSelection(.enabled)
    .task { instances = await DispatcherStatus.loadInstances() }
  }
}

private struct AppDetails: View {
  let name: String
  let version: String
  let pid: Int32
  let bundleURL: URL?

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        Text(name).font(.headline).frame(maxWidth: .infinity, alignment: .leading)
        Circle().fill(.green).frame(width: 7, height: 7).accessibilityHidden(true)
        Text("Running").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        Text(version).monospacedDigit().accessibilityLabel("Version (build) \(version)")
          .frame(maxWidth: .infinity, alignment: .leading)
        Text("PID \(String(pid))").font(.system(.callout, design: .monospaced))
          .foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
      }
      Text(bundleURL?.path(percentEncoded: false) ?? String(localized: "Unknown app location"))
        .font(.system(.callout, design: .monospaced))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

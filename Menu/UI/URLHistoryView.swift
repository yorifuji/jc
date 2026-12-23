import JunctionCore
import SwiftUI

struct URLHistoryView<Row: View>: View {
  let row: (URL, URLHistoryLabel) -> Row
  @State private var entries: [URLHistoryEntry]?
  @State private var loadedAt = Date()
  @State private var loadFailed = false

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("History").font(.headline)
        Spacer()
        if let entries, !entries.isEmpty {
          Text("\(entries.count) total").foregroundStyle(.secondary)
        }
      }
      if let entries, !entries.isEmpty {
        ScrollView {
          VStack(spacing: 0) {
            ForEach(entries) { entry in
              row(entry.url, URLHistoryLabel(entry: entry, loadedAt: loadedAt))
                .buttonStyle(.plain)
                .help(entry.url.absoluteString)
            }
          }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: CGFloat(min(entries.count, 6)) * 32)
      } else if loadFailed {
        Text("Couldn’t load history. Check that \(AppIdentity.dispatcherDisplayName) is running.")
          .foregroundStyle(.secondary)
      } else if entries == nil {
        ProgressView().controlSize(.small)
      } else {
        Text("No history yet.").foregroundStyle(.secondary)
      }
    }
    .task {
      do {
        entries = try await URLHistoryClient.request(.getHistory)
        loadedAt = Date()
      } catch {
        loadFailed = true
      }
    }
  }
}

struct URLHistoryLabel: View {
  let entry: URLHistoryEntry
  let loadedAt: Date
  @State private var hovered = false

  var body: some View {
    HStack(spacing: 6) {
      Text(entry.elapsed(at: loadedAt))
        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        .frame(width: 52, alignment: .leading)
      Text(entry.url.absoluteString)
        .lineLimit(1).truncationMode(.middle)
      Spacer(minLength: 0)
    }
    .frame(height: 32)
    .padding(.horizontal, 6)
    .background(
      Color.accentColor.opacity(hovered ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7)
    )
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .onHover { hovered = $0 }
  }
}

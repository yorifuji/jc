import JunctionCore
import SwiftUI

struct URLTest: View {
  @Binding var input: String
  let match: RulesPreview.Row?
  let canAdd: Bool
  let addFromURL: ([String]) -> Void
  @FocusState private var inputFocused: Bool
  @AppStorage(#keyPath(UserDefaults.recordsHistory)) private var recordsHistory = true
  @State private var showsHistory = false

  var body: some View {
    let suggestions = URLRuleSuggestions(input: input)
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("URL Test").font(.headline)
        Text("Tests your edits without opening Chrome.")
          .font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        TextField("URL to test", text: $input, prompt: Text("https://example.com/"))
          .textFieldStyle(.roundedBorder)
          .controlSize(.large)
          .autocorrectionDisabled()
          .focused($inputFocused)
          .onAppear { inputFocused = true }
          .accessibilityLabel("URL to test")
        if recordsHistory {
          Button("History", systemImage: "clock") { showsHistory = true }
            .popover(isPresented: $showsHistory, arrowEdge: .bottom) {
              URLHistoryView { url, label in
                Button {
                  input = url.absoluteString
                  showsHistory = false
                } label: {
                  label
                }
              }
              .padding(16)
              .frame(width: 440)
            }
        }
        Button("Add from This URL", systemImage: "plus") {
          if let suggestions { addFromURL(suggestions.patterns) }
        }
        .disabled(suggestions == nil || !canAdd)
      }
      URLTestResult(input: input, match: match).frame(minHeight: 24)
    }
  }
}

private struct URLTestResult: View {
  let input: String
  let match: RulesPreview.Row?

  var body: some View {
    HStack(spacing: 8) {
      if let match {
        Image(systemName: "arrow.right").foregroundStyle(.secondary)
        ProfileDestination(row: match).fontWeight(.semibold).frame(
          maxWidth: 230, alignment: .leading
        )
        .fixedSize(horizontal: true, vertical: false)
        Divider().frame(height: 14)
        if let priority = match.priority, let pattern = match.pattern {
          Text("Matched rule \(priority)").fontWeight(.medium).foregroundStyle(.tint).fixedSize()
          Text(pattern)
            .font(.system(.callout, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .help(pattern)
        } else {
          Text("No match (default)").fontWeight(.medium).fixedSize()
        }
      } else if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        Text("Enter an HTTP or HTTPS URL.").foregroundStyle(.secondary)
      } else {
        Label("Enter a valid HTTP or HTTPS URL.", systemImage: "exclamationmark.circle")
      }
    }
    .accessibilityElement(children: .combine)
  }
}

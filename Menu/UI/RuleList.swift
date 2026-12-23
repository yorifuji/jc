import JunctionCore
import SwiftUI

private enum RuleColumn {
  static let priority: CGFloat = 50
  static let profile: CGFloat = 100
  static let directory: CGFloat = 94
  static let enabled: CGFloat = 58
  static let actions: CGFloat = 50
}

struct RuleList: View {
  @Binding var draft: ConfigurationDraft
  let preview: RulesPreview
  let profiles: [ChromeProfile]
  let match: RulesPreview.Row?
  let edit: (ConfigurationDraft.Entry) -> Void

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text("Order").frame(width: RuleColumn.priority)
        Text("URL Pattern").frame(maxWidth: .infinity, alignment: .leading)
        Text("Profile").frame(width: RuleColumn.profile, alignment: .leading)
        Text("Directory").frame(width: RuleColumn.directory, alignment: .leading)
        Text("Enabled").frame(width: RuleColumn.enabled)
        Color.clear.frame(width: RuleColumn.actions, height: 1)
      }
      .font(.callout.weight(.medium))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .background(.quaternary.opacity(0.5))
      Divider()
      if preview.rows.isEmpty {
        Text("With no rules, all links open in the default profile.")
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollViewReader { proxy in
          List {
            ForEach(preview.rows, id: \.entry.id) { entry, row in
              RuleRow(
                row: row, enabled: $draft[enabled: entry.id],
                canEdit: !profiles.isEmpty, edit: { edit(entry) },
                isLast: entry.id == draft.entries.last?.id,
                move: { from, to in draft.move(from: [from], to: to) },
                remove: { draft.remove(entry.id) }
              )
              .listRowInsets(EdgeInsets())
              .listRowBackground(Color.accentColor.opacity(row == match ? 0.14 : 0))
              .accessibilityAddTraits(row == match ? .isSelected : [])
            }
            .onMove { draft.move(from: $0, to: $1) }
          }
          .listStyle(.plain)
          .contentMargins(.horizontal, 0, for: .scrollContent)
          .scrollContentBackground(.hidden)
          .onChange(of: match) { _, match in
            if let priority = match?.priority {
              proxy.scrollTo(preview.rows[priority - 1].entry.id)
            }
          }
          .onChange(of: draft.entries.map(\.id)) { before, after in
            if after.count == before.count + 1, after.starts(with: before), let last = after.last {
              proxy.scrollTo(last)
            }
          }
        }
      }
      Divider()
      HStack(spacing: 12) {
        Image(systemName: "arrow.turn.down.right").frame(width: RuleColumn.priority)
          .foregroundStyle(.secondary)
        Text("Default")
        Text("Used when no rule matches").font(.callout).foregroundStyle(.secondary)
        Spacer(minLength: 0)
        if profiles.isEmpty {
          ProfileDestination(row: preview.defaultRow)
        } else {
          ChromeProfilePicker(
            profiles: profiles, selection: $draft.defaultProfile, label: \.defaultPickerLabel
          )
          .frame(maxWidth: 300, alignment: .trailing)
          .accessibilityLabel("Default profile")
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 9)
      .background(Color.accentColor.opacity(match == preview.defaultRow ? 0.14 : 0))
    }
    .background(.background, in: RoundedRectangle(cornerRadius: 10))
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.separator) }

    if let message = preview.profileError {
      Label(message, systemImage: "exclamationmark.triangle")
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    } else if profiles.isEmpty {
      Label("No Chrome profiles available.", systemImage: "exclamationmark.triangle")
        .foregroundStyle(.secondary)
    }
  }
}

private struct RuleRow: View {
  let row: RulesPreview.Row
  @Binding var enabled: Bool
  let canEdit: Bool
  let edit: () -> Void
  let isLast: Bool
  let move: (Int, Int) -> Void
  let remove: () -> Void
  @State private var confirmingRemoval = false

  var body: some View {
    if let priority = row.priority, let pattern = row.pattern {
      let actions = Group {
        Button("Move Up", systemImage: "arrow.up") { move(priority - 1, priority - 2) }
          .disabled(priority == 1)
        Button("Move Down", systemImage: "arrow.down") { move(priority - 1, priority + 1) }
          .disabled(isLast)
        Divider()
        Button("Delete…", systemImage: "trash", role: .destructive) { confirmingRemoval = true }
      }
      HStack(spacing: 12) {
        HStack(spacing: 8) {
          Image(systemName: "line.3.horizontal")
            .foregroundStyle(.tertiary)
            .help("Drag to change priority")
          Text("\(priority)").monospacedDigit()
        }
        .frame(width: RuleColumn.priority)
        VStack(alignment: .leading, spacing: 2) {
          Text(pattern)
            .font(.system(.body, design: .monospaced))
            .lineLimit(1)
            .truncationMode(.middle)
            .help(pattern)
          if let warning = row.warning {
            Label {
              warning.message
            } icon: {
              Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.caption).foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(enabled ? 1 : 0.6)
        ProfileName(row: row)
          .frame(width: RuleColumn.profile, alignment: .leading)
          .opacity(enabled ? 1 : 0.6)
        ProfileDirectory(directory: row.directory)
          .frame(width: RuleColumn.directory, alignment: .leading)
          .opacity(enabled ? 1 : 0.6)
        Toggle("Enable rule \(priority)", isOn: $enabled)
          .toggleStyle(.switch)
          .controlSize(.small)
          .labelsHidden()
          .accessibilityLabel("Enable rule \(priority)")
          .help(enabled ? Text("Disable this rule") : Text("Enable this rule"))
          .frame(width: RuleColumn.enabled)
        HStack(spacing: 12) {
          Button("Edit Rule", systemImage: "pencil", action: edit)
            .disabled(!canEdit)
            .help("Edit Rule")
            .buttonStyle(.borderless)
            .labelStyle(.iconOnly)
          Menu("Actions for rule \(priority)", systemImage: "ellipsis") { actions }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .labelStyle(.iconOnly)
            .fixedSize()
            .help("Move or delete")
        }
        .frame(width: RuleColumn.actions)
      }
      .frame(minHeight: 26)
      .padding(.vertical, 6)
      // Account for the horizontal padding macOS adds to List rows when aligning the header.
      .padding(.horizontal, 4)
      .contentShape(Rectangle())
      .contextMenu { actions }
      .alert("Delete this rule?", isPresented: $confirmingRemoval) {
        Button("Cancel", role: .cancel) {}
        Button("Delete", role: .destructive, action: remove)
      } message: {
        Text("\(pattern) → \(row.directory)")
      }
    }
  }
}

extension RuleWarning {
  fileprivate var message: Text {
    switch self {
    case .duplicate(let index):
      Text("Duplicates rule \(index + 1)")
    case .shadowed(let index):
      Text("Rule \(index + 1) matches first")
    }
  }
}

struct ProfileDestination: View {
  let row: RulesPreview.Row

  var body: some View {
    HStack(spacing: 6) {
      ProfileName(row: row)
      ProfileDirectory(directory: row.directory).layoutPriority(1)
    }
  }
}

private struct ProfileName: View {
  let row: RulesPreview.Row

  var body: some View {
    HStack(spacing: 6) {
      if row.isMissing {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        Text("Not detected")
      } else if let name = row.name {
        Text(name).lineLimit(1).help(name)
      }
    }
  }
}

private struct ProfileDirectory: View {
  let directory: String

  var body: some View {
    Text(directory)
      .font(.system(.callout, design: .monospaced))
      .foregroundStyle(.secondary)
      .lineLimit(1)
      .truncationMode(.middle)
      .padding(.horizontal, 6)
      .padding(.vertical, 2)
      .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
      .help(directory)
  }
}

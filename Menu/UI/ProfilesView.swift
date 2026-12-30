import AppKit
import JunctionCore
import SwiftUI

struct ProfilesView: View {
  let snapshot: MenuSnapshot
  let addRule: (URL) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var launchError: String?
  @AppStorage(#keyPath(UserDefaults.recordsHistory)) private var recordsHistory = true

  var body: some View {
    let profiles = snapshot.profiles
    let settings = snapshot.settings
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Profiles").font(.headline)
        Spacer()
        if case .success(let items) = profiles {
          Text("\(items.count) total").foregroundStyle(.secondary)
        }
      }
      switch profiles {
      case .success(let items):
        if items.isEmpty {
          Text("No profiles available.").foregroundStyle(.secondary)
        } else {
          ScrollView {
            VStack(spacing: 0) {
              ForEach(items) { profile in
                Button {
                  open(in: profile)
                } label: {
                  ProfileRow(
                    profile: profile, subtitle: profile.menuSubtitle(in: items),
                    icon: snapshot.icons[profile.id],
                    isDefault: profile.directory == settings.defaultProfile)
                }
                .buttonStyle(.plain)
                .help("Open a new tab in \(profile.historyMenuLabel(in: items))")
                .accessibilityHint("Opens a new tab in this profile")
                .contextMenu {
                  Button("Copy Directory Name", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(profile.directory, forType: .string)
                  }
                }
              }
            }
          }
          .scrollBounceBehavior(.basedOnSize)
          .frame(height: CGFloat(min(items.count, 5)) * 46)
        }
        if let launchError {
          Label(launchError, systemImage: "exclamationmark.triangle")
            .fixedSize(horizontal: false, vertical: true)
        }
        if let directory = settings.defaultProfile,
          !items.contains(where: { $0.directory == directory })
        {
          Label(
            "Default profile “\(directory)” not found.", systemImage: "exclamationmark.triangle"
          )
          .font(.callout)
        }
      case .failure(let error):
        Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
          .fixedSize(horizontal: false, vertical: true)
      }
      if case .invalid(let message) = settings {
        Label(message, systemImage: "exclamationmark.triangle")
          .fixedSize(horizontal: false, vertical: true)
      } else if case .missing = settings {
        Text("Set up routing in Settings → Rules.")
          .foregroundStyle(.secondary)
      }
      if recordsHistory {
        let items = (try? profiles.get()) ?? []
        Divider().padding(.vertical, 4)
        URLHistoryView { url, label in
          Menu {
            Section("Open with Profile") {
              if !items.isEmpty {
                ForEach(items) { profile in
                  Button {
                    open(url, in: profile)
                  } label: {
                    Label {
                      Text(profile.historyMenuLabel(in: items))
                    } icon: {
                      snapshot.icons[profile.id] ?? Image(systemName: "person.crop.circle")
                    }
                  }
                }
              } else {
                Text("No profiles available.")
              }
            }
            Button("Add Rule…", systemImage: "plus") {
              dismiss()
              addRule(url)
            }
            .disabled(
              settings.defaultProfile == nil || items.isEmpty
                || URLRuleSuggestions(input: url.absoluteString) == nil)
          } label: {
            label
          }
          .menuStyle(.button)
          .menuIndicator(.hidden)
          .menuOrder(.fixed)
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
  }

  private func open(_ url: URL? = nil, in profile: ChromeProfile) {
    do {
      if let url {
        try ChromeLauncher().open(url, in: profile.directory)
      } else {
        try ChromeLauncher().openNewTab(in: profile.directory)
      }
      dismiss()
    } catch {
      launchError = error.localizedDescription
    }
  }
}

private struct ProfileRow: View {
  let profile: ChromeProfile
  let subtitle: String?
  let icon: Image?
  let isDefault: Bool
  @State private var isHovered = false

  var body: some View {
    HStack(spacing: 10) {
      (icon ?? Image(systemName: isDefault ? "person.crop.circle.fill" : "person.crop.circle"))
        .resizable().scaledToFill()
        .foregroundStyle(isDefault ? Color.accentColor : Color.secondary)
        .frame(width: 28, height: 28)
        .clipShape(Circle())
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 5) {
          Text(profile.name).fontWeight(.medium)
          if isDefault {
            Label("Default", systemImage: "checkmark")
              .font(.caption.bold()).foregroundStyle(.tint).fixedSize()
          }
        }
        if let subtitle {
          Text(subtitle).font(.caption).foregroundStyle(.secondary).help(subtitle)
        }
      }
    }
    .lineLimit(1)
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(height: 46)
    .padding(.horizontal, 6)
    .background(
      Color.accentColor.opacity(isHovered ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 7)
    )
    .contentShape(Rectangle())
    .onHover { isHovered = $0 }
  }
}

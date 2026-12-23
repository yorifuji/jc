import JunctionCore
import SwiftUI

struct RuleEditorSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Bindable var form: RuleForm
  @Binding var draft: ConfigurationDraft
  let profiles: [ChromeProfile]
  let currentResult: RulesPreview.Row?

  var body: some View {
    let patterns = form.patterns
    let candidate = form.rule
    let validPattern = candidate.hasValidPattern
    let placement = patterns.isEmpty ? .append : draft.placement(forURLRule: candidate)
    let detected = profiles.contains { $0.directory == form.profile }
    VStack(alignment: .leading, spacing: 16) {
      if patterns.isEmpty {
        (form.entryID == nil ? Text("Add Rule") : Text("Edit Rule")).font(.headline)
        VStack(alignment: .leading, spacing: 6) {
          Text("URL Pattern")
          TextField("URL Pattern", text: $form.pattern, prompt: Text("example.com"))
            .autocorrectionDisabled()
            .textFieldStyle(.roundedBorder)
          Text("Examples  `example.com`, `*.example.com`, `github.com/example-org/*`")
            .font(.caption)
            .foregroundStyle(.secondary)
          if !candidate.pattern.isEmpty && !validPattern {
            Text("Start with a domain. End paths with `/*`.")
              .font(.caption)
              .foregroundStyle(.red)
          }
        }
      } else {
        Text("Add Rule from URL").font(.headline)
        URLPatternPicker(patterns: patterns, selection: $form.pattern)
        if let currentResult {
          HStack {
            Text("Current test result").foregroundStyle(.secondary)
            ProfileDestination(row: currentResult)
          }
        }
        if case .duplicate(let index, let enabled) = placement {
          let warning: LocalizedStringKey =
            enabled
            ? "Rule \(index + 1) already uses this pattern."
            : "Rule \(index + 1) is disabled but already uses this pattern."
          Label(warning, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.orange)
        }
      }
      VStack(alignment: .leading, spacing: 6) {
        (patterns.isEmpty ? Text("Profile") : Text("Profile for the new rule"))
        ChromeProfilePicker(profiles: profiles, selection: $form.profile) {
          $0.rulePickerLabel(in: profiles)
        }
        if !detected {
          Text("Profile “\(form.profile)” not found. Choose another profile.")
            .font(.caption)
            .foregroundStyle(.orange)
        }
      }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel) { dismiss() }
          .keyboardShortcut(.cancelAction)
        Button {
          form.apply(to: &draft)
          dismiss()
        } label: {
          if case .before(let index) = placement {
            Text("Add Above Rule \(index + 1)")
          } else {
            (form.entryID == nil ? Text("Add") : Text("Apply"))
          }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(!validPattern || !detected || placement.isDuplicate)
      }
    }
    .padding(20)
    .frame(width: patterns.isEmpty ? 420 : 460)
  }
}

private struct URLPatternPicker: View {
  let patterns: [String]
  @Binding var selection: String

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("URL Pattern")
      let picker = Picker("URL Pattern", selection: $selection) {
        ForEach(patterns, id: \.self) { pattern in
          Text(verbatim: pattern)
            .monospaced()
            .lineLimit(1)
            .truncationMode(.middle)
            .help(pattern)
            .tag(pattern)
        }
      }
      .labelsHidden()
      if patterns.count <= 6 {
        picker.pickerStyle(.radioGroup)
      } else {
        picker.pickerStyle(.menu)
      }
      Text("“/*” matches the specified path and everything below it.")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
  }
}

struct ChromeProfilePicker: View {
  let profiles: [ChromeProfile]
  @Binding var selection: String
  let label: (ChromeProfile) -> String

  var body: some View {
    Picker("Profile", selection: $selection) {
      if !profiles.contains(where: { $0.directory == selection }) {
        Text("\(selection) (Not detected)").tag(selection)
      }
      ForEach(profiles) { profile in
        Text(label(profile)).tag(profile.directory)
      }
    }
    .labelsHidden()
    .lineLimit(1)
  }
}

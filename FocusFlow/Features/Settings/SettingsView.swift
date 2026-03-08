import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: PomodoroViewModel

    @State private var newDeepWorkCategory = ""
    @State private var newCodingCategory = ""
    @State private var newStudyCategory = ""
    @State private var lastTestURL = ""

    var body: some View {
        Form {
            Section("Durations") {
                Stepper("Focus: \(vm.settings.focusMinutes) min", value: $vm.settings.focusMinutes, in: 5...120, step: 5)
                Stepper("Break: \(vm.settings.shortBreakMinutes) min", value: $vm.settings.shortBreakMinutes, in: 1...30)
            }

            Section("Raycast Focus") {
                Toggle("Enable", isOn: $vm.settings.enableRaycast)
                Toggle("Use only macOS DND (skip Raycast start/complete)", isOn: $vm.settings.useOnlyMacDND)

                Picker("Default profile", selection: $vm.settings.selectedProfile) {
                    ForEach(FocusProfile.allCases) { profile in
                        Text(profile.title).tag(profile)
                    }
                }

                CategoryEditor(
                    title: "Deep Work",
                    categories: bindingForCategoriesString(\ .categoriesDeepWork),
                    newCategoryText: $newDeepWorkCategory
                )

                CategoryEditor(
                    title: "Coding",
                    categories: bindingForCategoriesString(\ .categoriesCoding),
                    newCategoryText: $newCodingCategory
                )

                CategoryEditor(
                    title: "Study",
                    categories: bindingForCategoriesString(\ .categoriesStudy),
                    newCategoryText: $newStudyCategory
                )

                HStack(spacing: 10) {
                    Button("Test Raycast Start") {
                        let categories = vm.selectedProfileCategories
                        let goal = "Test \(vm.settings.selectedProfile.title)"
                        let duration = vm.settings.focusMinutes * 60
                        let encodedGoal = goal.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? goal
                        let urlString = "raycast://focus/start?goal=\(encodedGoal)&categories=\(categories)&duration=\(duration)&mode=block"
                        lastTestURL = urlString
                        if let url = URL(string: urlString) {
                            NSWorkspace.shared.open(url)
                        }
                    }

                    Button("Test Raycast Complete") {
                        lastTestURL = "raycast://focus/complete"
                        if let url = URL(string: lastTestURL) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }

                if !lastTestURL.isEmpty {
                    Text("Last test URL: \(lastTestURL)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                Text("Tip: categories must exist in Raycast Focus (e.g. social, news, gaming).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Do Not Disturb") {
                Toggle("Enable", isOn: $vm.settings.enableDND)

                TextField("Raycast deeplink (ON)", text: $vm.settings.dndOnDeeplink)
                    .textFieldStyle(.roundedBorder)
                TextField("Raycast deeplink (OFF)", text: $vm.settings.dndOffDeeplink)
                    .textFieldStyle(.roundedBorder)

                TextField("Fallback shortcut name (ON)", text: $vm.settings.dndOnShortcutName)
                    .textFieldStyle(.roundedBorder)
                TextField("Fallback shortcut name (OFF)", text: $vm.settings.dndOffShortcutName)
                    .textFieldStyle(.roundedBorder)

                Text("If deeplinks are set, app uses Raycast. Otherwise it falls back to Apple Shortcuts.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
    }

    private func bindingForCategoriesString(_ keyPath: WritableKeyPath<PomodoroSettings, String>) -> Binding<[String]> {
        Binding<[String]>(
            get: {
                vm.settings[keyPath: keyPath]
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            },
            set: { newValue in
                vm.settings[keyPath: keyPath] = newValue.joined(separator: ",")
            }
        )
    }
}

private struct CategoryEditor: View {
    let title: String
    @Binding var categories: [String]
    @Binding var newCategoryText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            FlowLayout(spacing: 8) {
                ForEach(categories, id: \.self) { category in
                    HStack(spacing: 6) {
                        Text(category)
                            .font(.caption)
                        Button {
                            categories.removeAll { $0 == category }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(Capsule())
                }
            }

            HStack {
                TextField("Add category", text: $newCategoryText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addCategory)

                Button("Add", action: addCategory)
                    .disabled(newCategoryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.vertical, 4)
    }

    private func addCategory() {
        let trimmed = newCategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !categories.contains(trimmed) {
            categories.append(trimmed)
        }
        newCategoryText = ""
    }
}

private struct FlowLayout<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
    }
}

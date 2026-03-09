import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var vm: PomodoroViewModel

    @State private var newDeepWorkCategory = ""
    @State private var newCodingCategory = ""
    @State private var newStudyCategory = ""
    @State private var lastTestURL = ""

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("General", systemImage: "slider.horizontal.3") }

            profilesTab
                .tabItem { Label("Profiles", systemImage: "person.3") }

            integrationsTab
                .tabItem { Label("Integrations", systemImage: "bolt.horizontal.circle") }
        }
        .padding(FFSpacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var generalTab: some View {
        Form {
            Section("Timer") {
                LabeledContent("Focus") {
                    Stepper("\(vm.settings.focusMinutes) min", value: $vm.settings.focusMinutes, in: 5...120, step: 5)
                }
                LabeledContent("Break") {
                    Stepper("\(vm.settings.shortBreakMinutes) min", value: $vm.settings.shortBreakMinutes, in: 1...30)
                }
                Toggle("Auto-start break", isOn: $vm.settings.autoStartBreak)
                Toggle("Auto-start focus", isOn: $vm.settings.autoStartFocus)
            }
            Section("Default Session") {
                Picker("Profile", selection: $vm.settings.selectedProfile) {
                    ForEach(FocusProfile.allCases) { profile in
                        Text(profile.title).tag(profile)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var profilesTab: some View {
        ScrollView {
            VStack(spacing: FFSpacing.md) {
                CategoryEditorCard(
                    title: "Deep Work",
                    subtitle: "High concentration sessions",
                    categories: bindingForCategoriesString(\.categoriesDeepWork),
                    newCategoryText: $newDeepWorkCategory
                )
                CategoryEditorCard(
                    title: "Coding",
                    subtitle: "Development-focused blocks",
                    categories: bindingForCategoriesString(\.categoriesCoding),
                    newCategoryText: $newCodingCategory
                )
                CategoryEditorCard(
                    title: "Study",
                    subtitle: "Learning and reading sessions",
                    categories: bindingForCategoriesString(\.categoriesStudy),
                    newCategoryText: $newStudyCategory
                )
            }
            .padding(.horizontal, FFSpacing.xs)
            .padding(.vertical, FFSpacing.xs)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private var integrationsTab: some View {
        Form {
            Section("Raycast Focus") {
                Toggle("Enable Raycast Focus", isOn: $vm.settings.enableRaycast)
                Toggle("Use only macOS DND (skip Raycast start/complete)", isOn: $vm.settings.useOnlyMacDND)

                HStack(spacing: FFSpacing.sm) {
                    Button("Test Start") {
                        let categories = vm.selectedProfileCategories
                        let goal = "Test \(vm.settings.selectedProfile.title)"
                        let duration = vm.settings.focusMinutes * 60
                        let encodedGoal = goal.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? goal
                        let urlString = "raycast://focus/start?goal=\(encodedGoal)&categories=\(categories)&duration=\(duration)&mode=block"
                        lastTestURL = urlString
                        if let url = URL(string: urlString) { NSWorkspace.shared.open(url) }
                    }
                    Button("Test Complete") {
                        lastTestURL = "raycast://focus/complete"
                        if let url = URL(string: lastTestURL) { NSWorkspace.shared.open(url) }
                    }
                }

                if !lastTestURL.isEmpty {
                    Text(lastTestURL)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            Section("Do Not Disturb") {
                Toggle("Enable DND automation", isOn: $vm.settings.enableDND)
                TextField("Raycast deeplink (ON)", text: $vm.settings.dndOnDeeplink)
                TextField("Raycast deeplink (OFF)", text: $vm.settings.dndOffDeeplink)
                TextField("Fallback shortcut name (ON)", text: $vm.settings.dndOnShortcutName)
                TextField("Fallback shortcut name (OFF)", text: $vm.settings.dndOffShortcutName)
            }

            Section {
                Text("Tip: categories must exist in Raycast Focus (for example: social, news, gaming).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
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

private struct CategoryEditorCard: View {
    let title: String
    let subtitle: String
    @Binding var categories: [String]
    @Binding var newCategoryText: String

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: FFSpacing.sm) {
                VStack(alignment: .leading, spacing: FFSpacing.xxs) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                FlowLayout(spacing: FFSpacing.xs) {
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
                        .background(Color.secondary.opacity(0.12), in: Capsule())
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
        }
    }

    private func addCategory() {
        let trimmed = newCategoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !categories.contains(trimmed) { categories.append(trimmed) }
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

import SwiftUI

@main
struct MacTweaksApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        // A panel rather than a menu, so it stays open while several settings are changed.
        MenuBarExtra {
            PanelContent(state: state)
        } label: {
            Image(systemName: menuBarSymbol)
        }
        .menuBarExtraStyle(.window)
    }

    /// Filled when the Dock lock is working, a warning when it is switched on but cannot run.
    private var menuBarSymbol: String {
        if state.isTapActive { return "wrench.and.screwdriver.fill" }
        return state.isEnabled ? "exclamationmark.triangle" : "wrench.and.screwdriver"
    }
}

private struct PanelContent: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("MacTweaks").font(.headline)
            DockSection(state: state)
            Divider()
            FinderSection(state: state)
            Divider()
            HStack {
                Toggle("Open at Login", isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.setLaunchAtLogin($0) }
                ))
                .toggleStyle(.checkbox)
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}

private struct DockSection: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: $state.isEnabled) {
                Text("Lock the Dock").font(.subheadline.weight(.semibold))
            }
            .toggleStyle(.switch)

            if !state.hasPermission {
                Warning(text: "Accessibility permission is missing.", action: "Open Settings…") {
                    state.requestPermission()
                    state.openAccessibilitySettings()
                }
            } else if state.screens.count < 2 {
                Text("Only one display is connected.").font(.caption).foregroundStyle(.secondary)
            }

            Text("Keep the Dock on").font(.caption).foregroundStyle(.secondary)
            Picker("Keep the Dock on", selection: Binding(
                get: { state.anchorUUID },
                set: { state.anchorUUID = $0 }
            )) {
                ForEach(state.screens) { screen in
                    Text(screen.name).tag(screen.uuid)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
    }
}

/// Text field state. `@State` is a macro whose plugin the Command Line Tools don't ship,
/// so the panel keeps it in an observable object instead.
private final class AddTypeModel: ObservableObject {
    @Published var text = ""
    @Published var error: String?
}

private struct FinderSection: View {
    @ObservedObject var state: AppState
    @StateObject private var model = AddTypeModel()

    private let columns = [GridItem(.adaptive(minimum: 80), alignment: .leading)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("New File types in Finder").font(.subheadline.weight(.semibold))

            if !state.isFinderExtensionEnabled {
                Warning(text: "The Finder extension is off.", action: "Enable…") {
                    state.openFinderExtensionSettings()
                }
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(state.knownFileTypes, id: \.self) { type in
                    Toggle(".\(type)", isOn: Binding(
                        get: { state.isFileTypeOn(type) },
                        set: { state.setFileType(type, on: $0) }
                    ))
                    .toggleStyle(.checkbox)
                }
            }

            HStack {
                TextField("Add a type, e.g. csv", text: $model.text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                Button("Add", action: add)
                    .disabled(model.text.isEmpty)
            }
            if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            Button("Reset to Defaults") {
                state.resetFileTypes()
                model.error = nil
            }

            Toggle("Finder shortcut (⌥⌘N)", isOn: $state.isFinderShortcutEnabled)
                .toggleStyle(.checkbox)
            Text("Works in all folders, including iCloud Drive. Also available under right-click ▸ Services.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func add() {
        guard !model.text.isEmpty else { return }
        if state.addCustomFileType(model.text) {
            model.text = ""
            model.error = nil
        } else {
            model.error = "Use 1 to 16 letters or digits, without the dot."
        }
    }
}

private struct Warning: View {
    let text: String
    let action: String
    let perform: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            Text(text).font(.caption)
            Spacer()
            Button(action, action: perform).controlSize(.small)
        }
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PaperCore
import DustWaveUpdates

struct PaperView: View {
    @ObservedObject var state: PaperState
    @ObservedObject var updates: AppUpdateController
    let showDiagnostics: () -> Void
    @State private var choosingFile = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: "doc.text")
                    .font(.system(size: 29, weight: .light))
                    .frame(width: 50, height: 54)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Paper").font(.system(size: 26, weight: .semibold, design: .serif))
                    Text(state.status).font(.callout).foregroundStyle(.secondary)
                        .accessibilityIdentifier("paper.status")
                }
                Spacer()
                Toggle("Enable Paper", isOn: Binding(get: { state.settings.enabled }, set: { _ in state.toggle() }))
                    .toggleStyle(.switch).labelsHidden()
                    .accessibilityIdentifier("paper.enabled")
            }.padding(22)

            Form {
                Section("Your paper") {
                    Picker("Texture", selection: Binding(get: { state.texture.id }, set: { try? state.selectTexture($0) })) {
                        if !state.favoriteTextures.isEmpty {
                            Section("Favorites") {
                                ForEach(state.favoriteTextures) { texture in Text(texture.name).tag(texture.id) }
                            }
                        }
                        Section("All papers") {
                            ForEach(state.otherTextures) { texture in Text(texture.name).tag(texture.id) }
                        }
                    }.accessibilityIdentifier("paper.texture")
                    LibraryControls(state: state)
                    if state.settings.automaticLooks.enabled || state.settings.appLooksEnabled {
                        Text(state.activeLook.map { "Automatic look: \($0.name)" } ?? "Choose saved looks and a switching rule to finish setup.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    TextureSample(preset: state.texture, adjustments: state.adjustments, intensity: state.appearance.intensity)
                        .frame(height: 92)
                    PercentageSlider(title: "Intensity", value: appearanceBinding(\.intensity), identifier: "paper.intensity")
                        .disabled(state.activeLook != nil)
                    PercentageSlider(title: "Matte finish", value: appearanceBinding(\.matte),
                                     identifier: "paper.matte", range: PaperSettings.matteRange, step: 0.05)
                        .help("Soften contrast by shifting the tint toward gray.")
                        .disabled(state.activeLook != nil)
                    Group {
                        Picker("Grain size", selection: appearanceBinding(\.grainScale)) {
                            ForEach(GrainSize.allCases, id: \.self) { size in
                                Text(size.title).tag(size.rawValue)
                            }
                        }.pickerStyle(.segmented)
                        PercentageSlider(title: "Grain strength", value: appearanceBinding(\.grainStrength),
                                         identifier: "paper.grainStrength", range: PaperSettings.grainStrengthRange, step: 0.05)
                    }.disabled(state.activeLook != nil || !state.texture.hasGrain)
                    HStack {
                        Button("Import paper…", action: importPaper).disabled(choosingFile)
                        Spacer()
                        if state.customPapers.contains(where: { $0.id == state.settings.textureID }) {
                            Button("Remove imported paper", role: .destructive) { state.removeSelectedImport() }
                                .disabled(state.activeLook != nil)
                        }
                    }
                }
                Section("Surface options") { SurfaceControls(state: state) }
                Section("When to show it") {
                    Toggle("Use a daily schedule", isOn: $state.settings.schedule.enabled)
                    if state.settings.schedule.enabled {
                        Picker("Schedule", selection: $state.settings.schedule.mode) {
                            ForEach(ScheduleMode.allCases) { Text($0.title).tag($0) }
                        }
                        if state.settings.schedule.mode == .fixed {
                            HStack {
                                DatePicker("From", selection: timeBinding(start: true), displayedComponents: .hourAndMinute)
                                DatePicker("To", selection: timeBinding(start: false), displayedComponents: .hourAndMinute)
                            }
                            Text(state.settings.schedule.startMinute == state.settings.schedule.endMinute
                                 ? "Matching times keep Paper available all day."
                                 : "Uses your Mac’s local time. Turning Paper off always takes priority.")
                                .font(.caption).foregroundStyle(.secondary)
                        } else { SolarScheduleControls(state: state) }
                    }
                    AutomaticLooksControls(state: state)
                    Toggle("Pause on battery", isOn: $state.settings.pauseOnBattery)
                    Toggle("Pause in Low Power Mode", isOn: $state.settings.pauseOnLowPower)
                    Toggle("Pause at low battery", isOn: Binding(get: { state.settings.lowBatteryThreshold != nil },
                        set: { state.settings.lowBatteryThreshold = $0 ? 20 : nil }))
                    if state.settings.lowBatteryThreshold != nil {
                        Stepper("Pause at \(state.settings.lowBatteryThreshold ?? 20)% or below", value: Binding(
                            get: { state.settings.lowBatteryThreshold ?? 20 }, set: { state.settings.lowBatteryThreshold = $0 }), in: 1...100)
                        Text("Applies only while running on battery. Resumes above the threshold or when plugged in, if other rules allow.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Displays") {
                    ForEach(state.displayChoices) { display in
                        Toggle(display.name, isOn: Binding(
                            get: { !state.settings.disabledDisplays.contains(display.id) },
                            set: { included in
                                if included { state.settings.disabledDisplays.remove(display.id) }
                                else { state.settings.disabledDisplays.insert(display.id) }
                            }))
                        Toggle("Custom intensity for \(display.name)", isOn: Binding(
                            get: { state.settings.displayIntensities[display.id] != nil },
                            set: { enabled in state.settings.displayIntensities[display.id] = enabled ? state.appearance.intensity : nil }))
                            .font(.caption)
                        if state.settings.displayIntensities[display.id] != nil {
                            PercentageSlider(title: "\(display.name) intensity", value: Binding(
                                get: { state.settings.intensity(for: display.id) },
                                set: { state.settings.displayIntensities[display.id] = $0 }),
                                identifier: "paper.displayIntensity")
                        }
                    }
                }
                Section("Desk profiles") { DeskControls(state: state) }
                Section("App-specific looks") { AppLookControls(state: state, choosingFile: choosingFile, chooseApp: chooseApp) }
                Section("App rules") {
                    Toggle("Only show in selected apps", isOn: Binding(
                        get: { state.settings.appRuleMode == .only },
                        set: { state.settings.appRuleMode = $0 ? .only : .except }))
                    if state.settings.appRuleMode == .only {
                        Text("Paper waits until a selected app is active. Excluded apps still take priority.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(state.settings.includedApps) { app in
                            HStack {
                                Text(app.name)
                                Spacer()
                                Button { state.settings.includedApps.removeAll { $0.id == app.id } } label: {
                                    Image(systemName: "minus.circle")
                                }.buttonStyle(.borderless).accessibilityLabel("Remove \(app.name) from selected apps")
                            }
                        }
                        Button("Add selected app…") { addApp(included: true) }.disabled(choosingFile)
                    }
                }
                Section("Pause in these apps") {
                    Text("Pauses when an app is active. Floating panels from excluded apps stay above the texture.")
                        .font(.caption).foregroundStyle(.secondary)
                    if state.settings.excludedApps.isEmpty {
                        Text("Keep an unmodified view in photo, video, or other apps you choose.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    ForEach(state.settings.excludedApps) { app in
                        HStack {
                            Text(app.name)
                            Spacer()
                            Button {
                                state.settings.excludedApps.removeAll { $0.id == app.id }
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove \(app.name) from excluded apps")
                                .help("Remove \(app.name)")
                        }
                    }
                    Button("Add app…") { addApp() }.disabled(choosingFile)
                }
                Section("Library backup") {
                    HStack {
                        Button("Export library…", action: exportLibrary).disabled(choosingFile)
                        Spacer()
                        Button("Import library…", action: importLibrary).disabled(choosingFile)
                    }
                    Text("Includes favorites, saved looks and custom papers. Import merges them without replacing your existing items.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Updates & support") {
                    Toggle("Check for updates automatically", isOn: Binding(get: { updates.automaticallyChecksForUpdates }, set: updates.setAutomaticChecks))
                    HStack {
                        Button("Check for Updates…") { updates.checkForUpdates() }.disabled(!updates.canCheckForUpdates || updates.busy)
                        Spacer()
                        Button("Help & diagnostics…", action: showDiagnostics)
                    }
                    Text("Update checks use GitHub. Reports are sent only after you review them and choose Send.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Shortcuts") { ShortcutControls(state: state) }
                Section("Preferences") {
                    Toggle("Launch at login", isOn: Binding(get: { state.loginState == .enabled }, set: { _ in state.toggleLogin() }))
                        .disabled(state.loginState == .unavailable)
                    if state.loginState == .requiresApproval {
                        Button("Approve in Login Items…") { state.login.openSystemSettings() }
                    } else if state.loginState == .unavailable {
                        Text("Launch at login is unavailable on this Mac.").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Pause Paper before screenshots, screen sharing, or color-sensitive work.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped)
            HStack {
                Text("A softer surface for your screen.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("About Paper") { NSApp.orderFrontStandardAboutPanel(nil) }.buttonStyle(.link)
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.link)
            }.padding(.horizontal, 22).padding(.vertical, 12)
        }
        .frame(minWidth: 480, minHeight: 550)
        .sheet(isPresented: $state.showingCustomSnooze) { CustomSnoozeView(state: state) }
        .alert(item: $state.alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message), dismissButton: .default(Text("OK")))
        }
    }

    private func appearanceBinding(_ key: WritableKeyPath<PaperSettings, Double>) -> Binding<Double> {
        Binding(get: { state.appearance[keyPath: key] }, set: { state.settings[keyPath: key] = $0 })
    }

    private func timeBinding(start: Bool) -> Binding<Date> {
        Binding(get: {
            let minute = start ? state.settings.schedule.startMinute : state.settings.schedule.endMinute
            return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            if start { state.settings.schedule.startMinute = minute }
            else { state.settings.schedule.endMinute = minute }
        })
    }
    private func importPaper() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose a Deckle-compatible JSON paper recipe."
        panel.prompt = "Import"
        chooseFile(panel) { response in
            guard response == .OK else { return }
            state.importRecipes(urls: panel.urls)
        }
    }
    private func addApp(included: Bool = false) {
        chooseApp { state.addExcludedApp(url: $0, included: included) }
    }
    private func chooseApp(_ completion: @escaping (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = false
        panel.prompt = "Add app"
        chooseFile(panel) { response in
            guard response == .OK, let url = panel.url else { return }
            completion(url)
        }
    }

    private func exportLibrary() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Paper-library.json"
        chooseFile(panel) { response in
            guard response == .OK, let url = panel.url else { return }
            do { try state.exportLibrary().write(to: url, options: .atomic) }
            catch { state.showError("Could not export library", error) }
        }
    }
    private func importLibrary() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false
        panel.message = "Merge a Paper library backup. Existing items and visibility settings are preserved."
        chooseFile(panel) { response in
            guard response == .OK, let url = panel.url else { return }
            do { try state.importLibrary(BoundedJSONFile.read(url)) }
            catch { state.showError("Could not import library", error) }
        }
    }
    private func chooseFile(_ panel: NSSavePanel, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        guard !choosingFile,
              let window = NSApp.windows.first(where: { $0.contentViewController is NSHostingController<PaperView> })
        else { return }
        choosingFile = true
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        panel.beginSheetModal(for: window) { response in
            choosingFile = false
            completion(response)
        }
    }
}

private extension GrainSize {
    var title: LocalizedStringKey {
        switch self {
        case .fine: "Fine"
        case .natural: "Natural"
        case .coarse: "Coarse"
        case .extraCoarse: "Extra coarse"
        }
    }
}

struct PercentageSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let identifier: String
    var range = 0.05...0.45
    var step = 0.01

    var percentage: String { value.formatted(.percent.precision(.fractionLength(0))) }

    var body: some View {
        HStack {
            Slider(value: $value, in: range, step: step) { Text(title) }
                .accessibilityValue(percentage)
                .accessibilityIdentifier(identifier)
            Text(percentage).monospacedDigit().frame(minWidth: 44, alignment: .trailing).accessibilityHidden(true)
        }
    }
}

extension TexturePreset {
    var hasGrain: Bool { darkStrength > 0 || lightStrength > 0 }
}

/// Rendering is keyed and kept out of body evaluation, as highlighted by Deckle PR #49.
struct TextureSample: View {
    let preset: TexturePreset
    let adjustments: TextureRenderer.GrainAdjustments
    let intensity: Double
    @Environment(\.displayScale) private var displayScale
    @State private var tile: NSImage?
    var body: some View {
        ZStack(alignment: .leading) {
            Color(white: preset.isDark ? 0.12 : 1)
            VStack(alignment: .leading, spacing: 7) {
                Text("A little room to think.").font(.system(size: 20, design: .serif))
                Text("Keep the words clear and the background quiet.").font(.system(size: 12))
            }.foregroundStyle(Color(white: preset.isDark ? 0.94 : 0.18)).padding(16)
            if let tile {
                Image(nsImage: tile).resizable(resizingMode: .tile).opacity(intensity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.black.opacity(0.08)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(preset.name) texture preview")
        .task(id: preset.cacheSignature + adjustments.cacheKey + "@\(displayScale)") {
            tile = TextureRenderer.compositeTile(for: preset, adjustments: adjustments, backingScale: displayScale)
        }
    }
}

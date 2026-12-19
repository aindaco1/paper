import AppIntents
import PaperCore

// Intents execute in Paper and share the same state and commands as the controls.
struct TogglePaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Paper"
    static var description = IntentDescription("Switch the current overlay state. Use Set Paper Enabled for an explicit on or off request.")
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        PaperState.shared.toggle()
        return .result()
    }
}

struct SetPaperEnabledIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Paper Enabled"
    static let description = IntentDescription("Turn the Paper overlay on or off. Enabling it also ends a snooze.")
    static var openAppWhenRun = true
    @Parameter(title: "Enabled", description: "Turn on for true or off for false.", default: true) var enabled: Bool
    static var parameterSummary: some ParameterSummary { Summary("Set Paper enabled to \(\.$enabled)") }
    @MainActor func perform() async throws -> some IntentResult {
        PaperState.shared.setEnabled(enabled)
        return .result()
    }
}

struct SnoozePaperIntent: AppIntent {
    static var title: LocalizedStringResource = "Snooze Paper"
    static let description = IntentDescription("Temporarily hide the Paper overlay without changing the enabled setting.")
    static var openAppWhenRun = true
    @Parameter(title: "Minutes", description: "Whole minutes from 1 through 1440.", default: 30) var minutes: Int
    static var parameterSummary: some ParameterSummary { Summary("Snooze Paper for \(\.$minutes) minutes") }
    @MainActor func perform() async throws -> some IntentResult {
        guard (1...1440).contains(minutes) else { throw PaperActionError.invalidDuration }
        PaperState.shared.snooze(minutes: Double(minutes))
        return .result()
    }
}

struct PaperTextureEntity: AppEntity {
    var id: String
    var name: String
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Paper texture")
    static var defaultQuery = PaperTextureQuery()
    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)") }
}

struct PaperTextureQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [PaperTextureEntity] {
        PaperState.shared.allTextures.filter { identifiers.contains($0.id) }.map { .init(id: $0.id, name: $0.name) }
    }
    @MainActor func suggestedEntities() async throws -> [PaperTextureEntity] {
        (PaperState.shared.favoriteTextures + PaperState.shared.otherTextures).map { .init(id: $0.id, name: $0.name) }
    }
    @MainActor func entities(matching string: String) async throws -> [PaperTextureEntity] {
        try await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }
}

struct SelectPaperTextureIntent: AppIntent {
    static var title: LocalizedStringResource = "Select Paper Texture"
    static let description = IntentDescription("Switch the overlay to a specific texture and leave automatic look selection.")
    static var openAppWhenRun = true
    @Parameter(title: "Texture", description: "The texture to use.") var texture: PaperTextureEntity
    static var parameterSummary: some ParameterSummary { Summary("Select \(\.$texture) in Paper") }
    @MainActor func perform() async throws -> some IntentResult {
        try PaperState.shared.selectTexture(texture.id)
        return .result()
    }
}

struct PaperLookEntity: AppEntity {
    var id: String
    var name: String
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Saved Paper look")
    static var defaultQuery = PaperLookQuery()
    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)") }
}

struct PaperLookQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [PaperLookEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }
    @MainActor func suggestedEntities() async throws -> [PaperLookEntity] {
        PaperState.shared.library.looks.map { .init(id: $0.id.uuidString, name: $0.name) }
    }
    @MainActor func entities(matching string: String) async throws -> [PaperLookEntity] {
        try await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }
}

struct ApplyPaperLookIntent: AppIntent {
    static var title: LocalizedStringResource = "Apply Paper Look"
    static let description = IntentDescription("Restore a saved appearance and leave automatic look selection.")
    static var openAppWhenRun = true
    @Parameter(title: "Look", description: "The saved look to apply.") var look: PaperLookEntity
    static var parameterSummary: some ParameterSummary { Summary("Apply \(\.$look) in Paper") }
    @MainActor func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: look.id) else { throw PaperActionError.missingLook }
        try PaperState.shared.applyLook(id)
        return .result()
    }
}

struct PaperShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TogglePaperIntent(), phrases: ["Toggle \(.applicationName)"],
                    shortTitle: "Toggle Paper", systemImageName: "doc.text")
        AppShortcut(intent: SnoozePaperIntent(), phrases: ["Snooze \(.applicationName)"],
                    shortTitle: "Snooze Paper", systemImageName: "moon.zzz")
        AppShortcut(intent: SelectPaperTextureIntent(), phrases: ["Choose a texture in \(.applicationName)"],
                    shortTitle: "Select Texture", systemImageName: "square.stack")
        AppShortcut(intent: ApplyPaperLookIntent(), phrases: ["Apply a saved look in \(.applicationName)"],
                    shortTitle: "Apply Saved Look", systemImageName: "star")
    }
}

// Keep the existing actions and shortcut IDs available from macOS 13. Only
// development builds opt in to Siri's replacement for app shortcut phrases.
// The 27.3 SDK ships AppIntents 301.2.12.2. Earlier SDKs also use Swift 6.4.
#if SIRI_PREVIEW && os(macOS) && arch(arm64) && compiler(>=6.4) && canImport(AppIntents, _version: 301.2.12.2)
@available(macOS 27.3, *)
extension SetPaperEnabledIntent: ToolIntent {}
@available(macOS 27.3, *)
extension TogglePaperIntent: ToolIntent {}
@available(macOS 27.3, *)
extension SnoozePaperIntent: ToolIntent {}
@available(macOS 27.3, *)
extension SelectPaperTextureIntent: ToolIntent {}
@available(macOS 27.3, *)
extension ApplyPaperLookIntent: ToolIntent {}

import AppKit

@available(macOS 27.3, *)
private enum PreviewFailure: LocalizedError {
    case inactive, displays
    var errorDescription: String? {
        switch self {
        case .inactive: "Turn Paper on and finish any snooze or comparison first."
        case .displays: "Use an enabled built-in screen and one separate external display. No display settings changed."
        }
    }
}

@available(macOS 27.3, *)
@AppIntent(.tool)
struct CleanPaperImageIntent: AppIntent {
    static let title: LocalizedStringResource = "Show a Clean Image"
    static let description = IntentDescription("Hide Paper for five seconds without changing the texture or shortening an existing snooze.")
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        try Task.checkCancellation()
        guard PaperState.shared.showCleanImage() else { throw PreviewFailure.inactive }
        return .result()
    }
}

@available(macOS 27.3, *)
@AppIntent(.tool)
struct ClearPaperProjectorIntent: AppIntent {
    static let title: LocalizedStringResource = "Clear the External Display"
    static let description = IntentDescription("Exclude the single external display from Paper while keeping Paper on the built-in screen.")
    static var supportedModes: IntentModes { .foreground }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        try Task.checkCancellation()
        let screens = NSScreen.screens
        guard screens.count == 2 else { throw PreviewFailure.displays }
        let pair = screens.compactMap { screen -> (String, Bool)? in
            guard let id = screen.paperIdentifier,
                  let number = screen.deviceDescription[.init("NSScreenNumber")] as? NSNumber,
                  CGDisplayIsInMirrorSet(number.uint32Value) == 0 else { return nil }
            return (id, CGDisplayIsBuiltin(number.uint32Value) != 0)
        }
        guard PaperState.shared.clearExternalScreen(pair) else { throw PreviewFailure.displays }
        return .result()
    }
}
#endif

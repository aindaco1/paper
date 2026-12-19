import AppIntents
import PaperCore
import XCTest
@testable import Paper

@MainActor
final class PaperIntentTests: XCTestCase {
    #if SIRI_PREVIEW && os(macOS) && arch(arm64) && compiler(>=6.4) && canImport(AppIntents, _version: 301.2.12.2)
    @available(macOS 27.3, *)
    func testBriefPauseAndExternalOnly() async throws {
        try XCTSkipUnless(PaperState.isTestRun)
        let state = PaperState.shared
        let old = state.settings
        let displays = state.displayChoices
        defer { state.settings = old; state.displayChoices = displays; state.refreshClock() }
        state.settings = PaperSettings()
        state.settings.enabled = true
        let date = Date()
        XCTAssertTrue(state.showCleanImage(at: date))
        XCTAssertEqual(state.settings.snoozeUntil, date.addingTimeInterval(5))
        state.snooze(minutes: 30, at: date)
        XCTAssertFalse(state.showCleanImage(at: date))
        XCTAssertEqual(state.settings.snoozeUntil, date.addingTimeInterval(1800))
        state.displayChoices = [.init(id: "a", name: "Laptop"), .init(id: "b", name: "External")]
        state.settings.disabledDisplays = ["unconnected"]
        XCTAssertFalse(state.clearExternalScreen([("b", false)]))
        XCTAssertFalse(state.clearExternalScreen([("a", true), ("x", false)]))
        XCTAssertTrue(state.clearExternalScreen([("a", true), ("b", false)]))
        XCTAssertEqual(state.settings.disabledDisplays, ["unconnected", "b"])
        state.settings.disabledDisplays.insert("a")
        XCTAssertFalse(state.clearExternalScreen([("a", true), ("b", false)]))
        state.settings.enabled = false
        XCTAssertFalse(state.showCleanImage(at: date.addingTimeInterval(2000)))
    }
    #endif

    // Use the app's existing disposable suite. Never run an intent on real user preferences.
    func testIntentCommandsAndStaleEntities() async throws {
        try XCTSkipUnless(PaperState.isTestRun, "Run with PAPER_TEST_SUITE=$(uuidgen)")
        let state = PaperState.shared
        let enable = SetPaperEnabledIntent()
        enable.enabled = false
        _ = try await enable.perform()
        _ = try await enable.perform()
        XCTAssertFalse(state.settings.enabled)
        let snooze = SnoozePaperIntent()
        for minutes in [0, -1, 1441, Int.max] {
            snooze.minutes = minutes
            do {
                _ = try await snooze.perform()
                XCTFail("Invalid snooze succeeded")
            } catch PaperActionError.invalidDuration {}
            XCTAssertNil(state.settings.snoozeUntil)
        }
        for minutes in [1, 20, 1440] {
            snooze.minutes = minutes
            let before = Date()
            _ = try await snooze.perform()
            let deadline = try XCTUnwrap(state.settings.snoozeUntil)
            XCTAssertEqual(deadline.timeIntervalSince(before), Double(minutes * 60), accuracy: 2)
            XCTAssertFalse(state.settings.enabled)
        }
        _ = try await TogglePaperIntent().perform()
        XCTAssertTrue(state.settings.enabled)
        XCTAssertNil(state.settings.snoozeUntil)

        let original = state.texture.id
        let lookID = try state.saveLook(name: "Synthetic")
        let select = SelectPaperTextureIntent()
        select.texture = .init(id: "quiet-gray", name: "Test")
        _ = try await select.perform()
        XCTAssertEqual(state.texture.id, "quiet-gray")
        let apply = ApplyPaperLookIntent()
        apply.look = .init(id: lookID.uuidString, name: "Test")
        _ = try await apply.perform()
        XCTAssertEqual(state.texture.id, original)
        state.removeLook(lookID)
        do {
            _ = try await apply.perform()
            XCTFail("Deleted look was applied")
        } catch PaperActionError.missingLook {}
        select.texture = .init(id: "missing", name: "Test")
        do {
            _ = try await select.perform()
            XCTFail("Deleted texture was applied")
        } catch PaperActionError.missingTexture {}
        XCTAssertEqual(state.texture.id, original)
    }
}

#if os(macOS) && arch(arm64) && compiler(>=6.4) && canImport(AppIntents, _version: 301.2.12.2)
extension PaperIntentTests {
    func testToolAvailability() throws {
        guard #available(macOS 27.3, *) else { return }
        let types: [any AppIntent.Type] = [
            TogglePaperIntent.self, SetPaperEnabledIntent.self, SnoozePaperIntent.self,
            SelectPaperTextureIntent.self, ApplyPaperLookIntent.self
        ]
        for type in types {
            #if SIRI_PREVIEW
            XCTAssertTrue(type is any ToolIntent.Type)
            #else
            XCTAssertFalse(type is any ToolIntent.Type)
            #endif
        }
    }
}
#endif

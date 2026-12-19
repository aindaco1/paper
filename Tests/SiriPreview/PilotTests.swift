import Foundation
import AppIntentsTesting
import XCTest

// The runner is sandboxed. Verify the visible result here and let the launcher
// check and remove the app's actual preferences outside the runner's container.
@MainActor
func launchPilot(suiteKey: String) throws -> XCUIApplication {
    let suite = try XCTUnwrap(ProcessInfo.processInfo.environment[suiteKey].flatMap(UUID.init(uuidString:)),
                              "Run the pilot via script/test_siri_preview.sh")
    let app = XCUIApplication()
    app.launchEnvironment["PAPER_TEST_SUITE"] = suite.uuidString
    app.launch()
    return app
}

@MainActor
func verifySnooze(in app: XCUIApplication) async throws {
    let status = app.staticTexts["paper.status"]
    for _ in 0..<20 {
        if status.exists, let text = status.value as? String, text.hasPrefix("Snoozed until ") {
            return
        }
        try await Task.sleep(for: .milliseconds(250))
    }
    throw NSError(domain: "PaperPilot", code: 1, userInfo: [
        NSLocalizedDescriptionKey: "The PaperPilot window did not show a snooze."
    ])
}

final class PilotTests: XCTestCase {
    @MainActor func testSnooze() async throws {
        let app = try launchPilot(suiteKey: "PAPER_DIRECT_SUITE")
        defer { app.terminate() }
        let definitions = IntentDefinitions(bundleIdentifier: "xyz.dustwave.paper.siripilot")
        _ = try await definitions.intents["SnoozePaperIntent"].makeIntent(minutes: 20).run()
        try await verifySnooze(in: app)
    }
}

import AppIntentsTesting
import Evaluations
import Foundation
import SiriEvaluations
import Testing
import XCTest

private struct SnoozeEvaluation: Evaluation {
    let name = "Snooze a disposable Paper overlay"
    let dataset = SiriScenarioLoader {
        SiriScenario {
            UserTurn("Snooze PaperPilot for twenty minutes.") {
                Calls {
                    IntentDefinitions(bundleIdentifier: "xyz.dustwave.paper.siripilot")
                        .intents["SnoozePaperIntent"].expect(minutes: .matches(#Predicate<Int> { $0 == 20 }))
                }
            }
        }
    }
    var evaluators: Evaluators { SiriExpectationEvaluator() }

    func subject(from sample: SiriScenario) async throws -> SiriScenarioSubject {
        try await runOnTestApp(sample)
    }

    @MainActor
    private func runOnTestApp(_ sample: SiriScenario) async throws -> SiriScenarioSubject {
        let app = try launchPilot(suiteKey: "PAPER_VOICE_SUITE")
        // Return the entire turn for grading before inspecting the app. A UI
        // error inside subject(from:) would discard Siri's response.
        do {
            let subject = try await SiriService.run(scenario: sample)
            if let turn = subject.siriTranscript.turns.first {
                if turn.intentInvocations.isEmpty {
                    print("PaperPilot check — Siri returned a reply without invoking a PaperPilot action.")
                } else {
                    print("PaperPilot check — Siri reported an action. Checking its identity, minutes and result.")
                }
            } else {
                print("PaperPilot check — Siri returned no completed turn.")
            }
            return subject
        } catch {
            print("PaperPilot check — Siri Evaluations could not complete the request.")
            app.terminate()
            throw error
        }
    }

    func aggregateMetrics(using aggregator: inout MetricsAggregator) {
        Self.computeSiriMetrics(into: &aggregator)
    }
}

@Test(.evaluates(SnoozeEvaluation()))
@MainActor
func snoozeViaSiri() async throws {
    let app = XCUIApplication()
    defer { if app.state != .notRunning { app.terminate() } }
    let result = EvaluationContext.current.result
    try #require(result.aggregateValue(.mean(of: .intentsAllPass)) == 1,
                 "Siri did not verify a call to Snooze Paper with 20 minutes. See the Siri evaluation report.")
    try #require(app.state != .notRunning)
    if app.state != .runningForeground { app.activate() }
    try await verifySnooze(in: app)
}

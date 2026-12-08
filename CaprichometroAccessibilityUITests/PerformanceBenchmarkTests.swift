import XCTest

/// XCTest equivalent of the Android startup and feed-frame benchmarks.
/// The app uses the deterministic, in-memory feed preview so the measurements
/// exclude Firebase and network variability. Run only with the performance scheme.
@MainActor
final class PerformanceBenchmarkTests: XCTestCase {
    private let feedLabel = NSPredicate(format: "label BEGINSWITH %@", "Abrir capricho:")

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard ProcessInfo.processInfo.environment["CAPRICHOMETRO_RUN_PERFORMANCE_BENCHMARKS"] == "YES" else {
            throw XCTSkip("Run these measurements with the CaprichometroPerformance scheme.")
        }
        continueAfterFailure = false
    }

    func testColdStartup() throws {
        let app = makeFeedApp()
        let options = measureOptions(iterations: 5)

        measure(
            metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)],
            options: options
        ) {
            if app.state != .notRunning {
                app.terminate()
            }
            app.launch()
        }
    }

    func testWarmForegroundResume() throws {
        let app = makeFeedApp()
        app.launch()
        try waitForFeed(in: app)

        let options = measureOptions(iterations: 5)
        measure(
            metrics: [XCTClockMetric(), XCTHitchMetric(application: app)],
            options: options
        ) {
            XCUIDevice.shared.press(.home)
            app.activate()
            XCTAssertTrue(firstFeedCard(in: app).waitForExistence(timeout: 10))
        }
        app.terminate()
    }

    func testFeedScrollHitches() throws {
        let app = makeFeedApp()
        app.launch()
        try waitForFeed(in: app)

        let options = measureOptions(iterations: 3)
        measure(metrics: [XCTClockMetric(), XCTHitchMetric(application: app)], options: options) {
            app.swipeUp()
            app.swipeDown()
        }
        app.terminate()
    }

    private func makeFeedApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["CAPRICHOMETRO_ACCESSIBILITY_SCENARIO"] = "feed"
        app.launchArguments += ["-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        return app
    }

    private func waitForFeed(in app: XCUIApplication) throws {
        guard firstFeedCard(in: app).waitForExistence(timeout: 10) else {
            XCTFail("The deterministic feed preview did not load.\n\(app.debugDescription)")
            throw XCTSkip("Cannot measure feed performance without the preview feed.")
        }
    }

    private func firstFeedCard(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(feedLabel).firstMatch
    }

    private func measureOptions(iterations: Int) -> XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = iterations
        return options
    }
}

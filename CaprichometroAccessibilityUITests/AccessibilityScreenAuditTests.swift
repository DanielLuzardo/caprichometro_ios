import XCTest

final class AccessibilityScreenAuditTests: XCTestCase {
    @MainActor
    func testFeed() throws {
        let app = launch("feed")
        try audit(app, after: app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Abrir capricho:")).firstMatch)
    }

    @MainActor
    func testCreateCaprice() throws {
        let app = launch("create")
        try audit(app, after: app.navigationBars["Antes de lanzarlo"])
    }

    @MainActor
    func testActivePoll() throws {
        let app = launch("activePoll")
        try audit(app, after: app.staticTexts["¿Me compro estas zapatillas?"].firstMatch)
    }

    @MainActor
    func testResult() throws {
        let app = launch("result")
        try audit(app, after: app.staticTexts["El veredicto"].firstMatch)
    }

    @MainActor
    func testProfileMemoriesAndStatistics() throws {
        let app = launch("profile")
        try audit(app, after: app.buttons["Recuerdos"])
        let statistics = app.buttons["Estadísticas"]
        guard statistics.waitForExistence(timeout: 10) else {
            XCTFail("No aparece la pestaña Estadísticas.")
            return
        }
        statistics.tap()
        try audit(app, after: app.staticTexts["Mis categorías"].firstMatch)
    }

    @MainActor
    func testEditCapriceSheet() throws {
        let app = launch("edit")
        try audit(app, after: app.navigationBars["Editar capricho"])
    }

    @MainActor
    func testReportCapriceSheet() throws {
        let app = launch("report")
        try audit(app, after: app.navigationBars["Denunciar publicación"])
    }

    @MainActor
    private func launch(_ scenario: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["CAPRICHOMETRO_ACCESSIBILITY_SCENARIO"] = scenario
        app.launchArguments += ["-AppleLanguages", "(es)", "-AppleLocale", "es_ES"]
        app.launch()
        return app
    }

    @MainActor
    private func audit(_ app: XCUIApplication, after readyElement: XCUIElement) throws {
        guard readyElement.waitForExistence(timeout: 10) else {
            XCTFail("La pantalla prevista no llegó a mostrarse: \(readyElement)")
            return
        }
        try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait])
    }
}

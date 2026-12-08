import Foundation
import XCTest
@testable import Caprichometro

final class AccessibilityAuditTests: XCTestCase {
    func testCriticalTextAndControlColorsMeetWCAGContrast() {
        let textPairs: [(String, UInt32, UInt32)] = [
            ("Primary text on auth background", AccessibilityPalette.primaryText, AccessibilityPalette.authBackground),
            ("Auth placeholder on auth background", AccessibilityPalette.authMutedText, AccessibilityPalette.authBackground),
            ("Auth placeholder on field surface", AccessibilityPalette.authMutedText, AccessibilityPalette.authSurface),
            ("Feed secondary text on card", AccessibilityPalette.feedSecondaryText, AccessibilityPalette.feedCard),
            ("Profile secondary text on background", AccessibilityPalette.profileSecondaryText, AccessibilityPalette.profileBackground),
            ("Profile secondary text on surface", AccessibilityPalette.profileSecondaryText, AccessibilityPalette.profileSurface),
            ("Destructive text on profile surface", AccessibilityPalette.destructiveText, AccessibilityPalette.profileSurface),
            ("Black button label on auth accent", AccessibilityPalette.buttonTextOnAccent, AccessibilityPalette.authAccent),
            ("White request badge text", AccessibilityPalette.primaryText, AccessibilityPalette.requestBadgeBackground)
        ]

        for (name, foreground, background) in textPairs {
            XCTAssertGreaterThanOrEqual(
                AccessibilityAudit.contrastRatio(foreground: foreground, background: background),
                AccessibilityAudit.minimumTextContrast,
                name
            )
        }
    }

    func testImportantNonTextIndicatorsMeetWCAGContrast() {
        let indicators: [(String, UInt32, UInt32)] = [
            ("Feed accent against card", AccessibilityPalette.feedAccent, AccessibilityPalette.feedCard),
            ("Profile accent against background", AccessibilityPalette.profileAccent, AccessibilityPalette.profileBackground),
            ("Inactive tab icon against tab bar", AccessibilityPalette.inactiveTabIcon, AccessibilityPalette.tabBarBackground)
        ]

        for (name, foreground, background) in indicators {
            XCTAssertGreaterThanOrEqual(
                AccessibilityAudit.contrastRatio(foreground: foreground, background: background),
                AccessibilityAudit.minimumNonTextContrast,
                name
            )
        }
    }

    func testTouchTargetStandardIsAtLeast44Points() {
        XCTAssertGreaterThanOrEqual(AccessibilityAudit.minimumHitTarget, 44)
    }

    func testCriticalControlsKeepAccessibleLabelsRolesAndState() throws {
        let loggedIn = try source("Infrastructure/Presentation/Session/LoggedInView.swift")
        XCTAssertContains(loggedIn, ".accessibilityLabel(title)")
        XCTAssertContains(loggedIn, ".accessibilityAddTraits(.isButton)")
        XCTAssertContains(loggedIn, ".accessibilityAddTraits(isSelected ? .isSelected : [])")
        XCTAssertContains(loggedIn, ".accessibleHitTarget()")
        XCTAssertContains(loggedIn, ".accessibilityLabel(\"Buscar amigos\")")

        let pollOption = try source("Infrastructure/Presentation/Caprice/PollOptionCard.swift")
        XCTAssertContains(pollOption, ".accessibilityLabel(text)")
        XCTAssertContains(pollOption, ".accessibilityValue(accessibilitySummary)")
        XCTAssertContains(pollOption, ".accessibilityAddTraits(.isButton)")
        XCTAssertContains(pollOption, ".accessibleHitTarget()")

        let auth = try source("Infrastructure/Presentation/Authentication/AuthView.swift")
        XCTAssertContains(auth, ".accessibilityLabel(\"Correo electrónico\")")
        XCTAssertContains(auth, ".accessibilityLabel(\"Contraseña\")")
        XCTAssertContains(auth, ".accessibilityLabel(showsPassword ? \"Ocultar contraseña\" : \"Mostrar contraseña\")")
        XCTAssertContains(auth, ".accessibilityAddTraits(isSelected ? .isSelected : [])")
        XCTAssertContains(auth, ".accessibleHitTarget()")

        let profile = try source("Infrastructure/Presentation/Profile/ProfileView.swift")
        XCTAssertContains(profile, ".accessibilityLabel(\"Ajustes del perfil\")")
        XCTAssertContains(profile, ".accessibilityAddTraits(.isButton)")
        XCTAssertContains(profile, ".accessibleHitTarget()")

        let profileSettings = try source("Infrastructure/Presentation/Profile/ProfileSettingsView.swift")
        XCTAssertContains(profileSettings, ".accessibilityLabel(\"Volver a ajustes\")")
        XCTAssertContains(profileSettings, ".accessibleHitTarget()")
    }

    private func source(_ relativePath: String) throws -> String {
        let testsDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let appRoot = testsDirectory.deletingLastPathComponent().appendingPathComponent("Caprichometro")
        return try String(contentsOf: appRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func XCTAssertContains(
        _ source: String,
        _ fragment: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(source.contains(fragment), "Missing accessibility contract: \(fragment)", file: file, line: line)
    }
}

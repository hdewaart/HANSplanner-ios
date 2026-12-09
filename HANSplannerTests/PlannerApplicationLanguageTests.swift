import XCTest
@testable import HANSplanner

final class PlannerApplicationLanguageTests: XCTestCase {
    func testSupportedLanguagesMatchAndroidPreferences() {
        XCTAssertEqual(
            PlannerApplicationLanguage.allCases.map(\.rawValue).sorted(),
            ["de", "en", "es", "fr", "nl", "system"]
        )
    }

    func testExplicitLanguagePreferencesResolveToTheirLocales() {
        XCTAssertEqual(PlannerApplicationLanguage.locale(forPreference: "nl").identifier, "nl")
        XCTAssertEqual(PlannerApplicationLanguage.locale(forPreference: "en").identifier, "en")
        XCTAssertEqual(PlannerApplicationLanguage.locale(forPreference: "fr").identifier, "fr")
        XCTAssertEqual(PlannerApplicationLanguage.locale(forPreference: "de").identifier, "de")
        XCTAssertEqual(PlannerApplicationLanguage.locale(forPreference: "es").identifier, "es")
    }

    func testSystemAndUnknownPreferencesFollowTheDeviceLocale() {
        let currentLocale = Locale.autoupdatingCurrent.identifier

        XCTAssertEqual(
            PlannerApplicationLanguage.locale(forPreference: "system").identifier,
            currentLocale
        )
        XCTAssertEqual(
            PlannerApplicationLanguage.locale(forPreference: "unsupported").identifier,
            currentLocale
        )
    }
}

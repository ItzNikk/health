import XCTest

/// Run this target directly inside Xcode on any iOS Simulator:
/// Select scheme `PulseFitUITests` → choose an iPhone Simulator → press Cmd+U.
final class PulseFitUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--simulator-seed"]
        app.launch()
    }

    func testNavigateAllMainTabsAndSearch() {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 8), "Tab bar should stay visible on launch.")

        for tabName in ["Home", "Insights", "Workouts", "Coach", "Settings"] {
            let tab = tabBar.buttons[tabName]
            if tab.exists {
                tab.tap()
            }
        }

        // Open Settings and verify key sections exist
        tabBar.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["App Updates"].waitForExistence(timeout: 4) || app.buttons["App Updates"].exists)

        // Open Search tab if present
        let searchTab = tabBar.buttons["Search"]
        if searchTab.exists {
            searchTab.tap()
            XCTAssertTrue(app.navigationBars["Search"].waitForExistence(timeout: 4))
        }
    }
}

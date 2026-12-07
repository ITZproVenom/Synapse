import XCTest

final class SynapseWorkbenchUITests: XCTestCase {
    func testWorkbenchOpensItsOwnConversationLibraryAndReturns() {
        let app = XCUIApplication()
        app.launchArguments += ["-launchScreen", "3"]
        app.launch()
        let newTask = app.buttons["synapse.workbench.start"]
        XCTAssertTrue(newTask.waitForExistence(timeout: 30))
        let library = app.buttons["synapse.workbench.library"]
        XCTAssertTrue(library.exists)
        library.tap()
        XCTAssertTrue(app.textFields["synapse.library.filter"].waitForExistence(timeout: 5))
        app.buttons["synapse.library.manage"].tap()
        XCTAssertTrue(app.buttons["synapse.organizer.folder"].waitForExistence(timeout: 5))
        app.buttons["synapse.organizer.back"].tap()
        XCTAssertTrue(app.textFields["synapse.library.filter"].waitForExistence(timeout: 5))
        app.buttons["synapse.library.back"].tap()
        XCTAssertTrue(newTask.waitForExistence(timeout: 5))
    }

    func testTeamBriefKeepsDraftWhileReturningToWorkbench() {
        let app = XCUIApplication()
        app.launchArguments += ["-launchScreen", "3"]
        app.launch()

        let entry = app.buttons["synapse.workbench.teamBrief"]
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        entry.tap()

        let goal = app.descendants(matching: .any)["synapse.teamBrief.goal"].firstMatch
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        let copy = app.buttons["synapse.teamBrief.copy"]
        XCTAssertFalse(copy.isEnabled)
        goal.tap()
        goal.typeText("Compare the drafts")
        app.buttons["synapse.teamBrief.done"].tap()

        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.tap()
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertEqual(goal.value as? String, "Compare the drafts")
        XCTAssertTrue(copy.isEnabled)
    }
}

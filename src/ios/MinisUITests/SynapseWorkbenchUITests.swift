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
}

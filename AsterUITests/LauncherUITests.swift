import XCTest

@MainActor
final class LauncherUITests: XCTestCase {
    func testNormalSlideLaunchErrorAndEmptyPanel() {
        let app = launch()
        let center = controller(in: app)
        coordinate(center, in: app).press(forDuration: 0.08, thenDragTo:
            coordinate(CGPoint(x: center.x, y: center.y - 63), in: app))
        let unavailable = app.buttons["app-Unsupported"]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        attach(app, name: "Light panel")
        unavailable.tap()
        let error = app.alerts["Couldn’t open app"]
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        error.buttons["OK"].tap()
        let games = app.buttons["category-3"]
        XCTAssertTrue(games.waitForExistence(timeout: 5))
        games.tap()
        XCTAssertTrue(app.buttons["add-app"].waitForExistence(timeout: 5))
        app.buttons["close-category"].tap()
        XCTAssertTrue(games.waitForExistence(timeout: 5))
    }

    func testQuickReleaseOutsideThenLaunchWithOneContinuousDrag() {
        let app = launch("--aster-ui-quick", "--aster-ui-dark")
        let center = controller(in: app)
        attach(app, name: "Dark home")

        // Open first to obtain the real icon coordinates on this simulator.
        app.buttons["category-4"].tap()
        let unavailable = app.buttons["app-Unsupported"]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        let frame = unavailable.frame
        let icon = CGPoint(x: frame.midX, y: min(frame.minY + 41, frame.maxY - 1))
        app.buttons["close-category"].tap()
        XCTAssertTrue(app.buttons["category-4"].waitForExistence(timeout: 5))

        let empty = CGPoint(x: center.x - 106, y: center.y + 70)
        coordinate(center, in: app).press(forDuration: 0.08, thenDragTo: coordinate(empty, in: app),
                                          withVelocity: .slow, thenHoldForDuration: 0.36)
        XCTAssertTrue(unavailable.waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Couldn’t open app"].exists)
        app.buttons["close-category"].tap()
        XCTAssertTrue(app.buttons["category-4"].waitForExistence(timeout: 5))

        coordinate(center, in: app).press(forDuration: 0.08, thenDragTo: coordinate(icon, in: app),
                                          withVelocity: .slow, thenHoldForDuration: 0.36)
        let error = app.alerts["Couldn’t open app"]
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        error.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["category-4"].waitForExistence(timeout: 5))
    }

    func testManyAppsScrollAndBackgroundResetsToCenter() {
        let app = launch()
        app.buttons["category-2"].tap()
        let first = app.buttons["app-Tool 1"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let last = app.buttons["app-Tool 48"]
        let center = first.frame.midX
        let start = CGPoint(x: center, y: app.frame.minY + app.frame.height * 0.71)
        let end = CGPoint(x: center, y: app.frame.minY + app.frame.height * 0.34)
        for _ in 0..<3 where !last.isHittable {
            coordinate(start, in: app).press(forDuration: 0.1, thenDragTo: coordinate(end, in: app))
        }
        XCTAssertTrue(last.isHittable)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons["category-2"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["close-category"].exists)
    }

    private func launch(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--aster-ui-test"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["category-0"].waitForExistence(timeout: 8))
        return app
    }

    private func controller(in app: XCUIApplication) -> CGPoint {
        let top = app.buttons["category-0"].frame
        let bottom = app.buttons["category-3"].frame
        return CGPoint(x: top.midX, y: (top.midY + bottom.midY) / 2)
    }

    private func coordinate(_ point: CGPoint, in app: XCUIApplication) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - app.frame.minX, dy: point.y - app.frame.minY))
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }
}

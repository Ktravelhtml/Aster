import XCTest
@testable import Aster

final class AsterTests: XCTestCase {
    func testAllSixDirections() {
        for index in 0..<6 {
            XCTAssertEqual(RadialDirection.selection(at: RadialDirection.point(index: index, radius: 55), retaining: nil), index)
        }
    }

    func testHysteresisAtAllBoundaries() {
        for index in 0..<6 {
            let next = (index + 1) % 6
            let boundary = RadialDirection.angle(for: index) + RadialDirection.step / 2
            func vector(_ degrees: CGFloat) -> CGPoint {
                let a = boundary + degrees * .pi / 180
                return CGPoint(x: cos(a) * 65, y: sin(a) * 65)
            }
            XCTAssertEqual(RadialDirection.selection(at: vector(4), retaining: index), index)
            XCTAssertEqual(RadialDirection.selection(at: vector(10), retaining: index), next)
            XCTAssertEqual(RadialDirection.selection(at: vector(-4), retaining: next), next)
            XCTAssertEqual(RadialDirection.selection(at: vector(-10), retaining: next), index)
        }
    }

    func testDeadZoneAndCancellation() {
        var gesture = GestureCoordinator()
        XCTAssertNil(RadialDirection.selection(at: CGPoint(x: 25, y: 0), retaining: nil))
        _ = gesture.dragDirection(CGPoint(x: 0, y: -55), quick: false)
        XCTAssertEqual(gesture.phase, .categoryHighlighted(0))
        _ = gesture.dragDirection(CGPoint(x: 0, y: -25), quick: false)
        XCTAssertEqual(gesture.phase, .categoryHighlighted(0))
        _ = gesture.dragDirection(.zero, quick: false)
        XCTAssertEqual(gesture.endDrag(over: nil), .collapse)
        XCTAssertEqual(gesture.phase, .idle)
    }

    func testNormalLaunchAndReset() {
        var gesture = GestureCoordinator()
        XCTAssertEqual(gesture.dragDirection(RadialDirection.point(index: 3, radius: 160), quick: false), .none)
        XCTAssertEqual(gesture.endDrag(over: nil), .expand(3))
        gesture.didExpand(3)
        XCTAssertTrue(gesture.tapApp())
        XCTAssertFalse(gesture.tapApp())
        XCTAssertEqual(gesture.phase, .launching)
        gesture.reset()
        XCTAssertEqual(gesture.phase, .idle)
    }

    func testQuickLaunchWhileExpanding() {
        var gesture = GestureCoordinator()
        let app = UUID()
        XCTAssertEqual(gesture.dragDirection(RadialDirection.point(index: 2, radius: 100), quick: true), .expand(2))
        XCTAssertEqual(gesture.phase, .expanding(2, tracking: true))
        gesture.dragApp(app)
        XCTAssertEqual(gesture.highlightedApp, app)
        gesture.didExpand(2)
        XCTAssertEqual(gesture.endDrag(over: app), .launch(app))
        XCTAssertEqual(gesture.phase, .launching)
    }

    func testQuickReleaseOutsideAndRapidInput() {
        var gesture = GestureCoordinator()
        _ = gesture.dragDirection(RadialDirection.point(index: 4, radius: 100), quick: true)
        gesture.dragApp(UUID())
        XCTAssertEqual(gesture.endDrag(over: nil), .none)
        XCTAssertEqual(gesture.phase, .expanded(4, tracking: false))
        XCTAssertFalse(gesture.open(0))
        XCTAssertTrue(gesture.close())
        XCTAssertFalse(gesture.close())
        XCTAssertFalse(gesture.open(2))
        gesture.didExpand(4)
        XCTAssertEqual(gesture.phase, .collapsing)
        gesture.didCollapse()
        XCTAssertTrue(gesture.open(2))
    }

    func testGestureInterruptionPreservesAnOpenedPanel() {
        var gesture = GestureCoordinator()
        _ = gesture.dragDirection(CGPoint(x: 0, y: -100), quick: true)
        gesture.cancelDrag()
        XCTAssertEqual(gesture.phase, .expanded(0, tracking: false))
        XCTAssertTrue(gesture.tapApp())
    }

    func testAddressValidation() {
        XCTAssertNil(LaunchAddress.parse("no scheme"))
        XCTAssertNil(LaunchAddress.parse("https://"))
        XCTAssertNil(LaunchAddress.parse("javascript:alert(1)"))
        XCTAssertNil(LaunchAddress.parse("aster-launcher://home"))
        XCTAssertNotNil(LaunchAddress.parse("example://item"))
        XCTAssertNotNil(LaunchAddress.parse(" https://example.com/a "))
    }

    @MainActor
    func testLaunchFallbackAndFailure() async {
        var options: [Bool] = []
        var urls: [String] = []
        let web = await AppLauncher.launch("https://example.com/open-app", fallback: "https://example.com") { url, universal in
            urls.append(url.absoluteString)
            options.append(universal)
            return !universal
        }
        XCTAssertTrue(web)
        XCTAssertEqual(options, [true, false])
        XCTAssertEqual(urls, ["https://example.com/open-app", "https://example.com"])
        options.removeAll()
        let unsupported = await AppLauncher.launch("aster-test-unsupported://open") { _, universal in
            options.append(universal)
            return false
        }
        XCTAssertFalse(unsupported)
        XCTAssertEqual(options, [false])
        options.removeAll()
        let native = await AppLauncher.launch("https://example.com") { _, universal in
            options.append(universal)
            return true
        }
        XCTAssertTrue(native)
        XCTAssertEqual(options, [true])
    }

    @MainActor
    func testPersistenceAndOrdering() throws {
        let suite = "AsterTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStorage(defaults: defaults)
        XCTAssertEqual(store.data.categories.count, 6)
        XCTAssertTrue(store.data.categories[3].apps.isEmpty)
        store.update { data in
            data.categories.swapAt(0, 2)
            data.categories[0].name = "Personal"
            data.categories[0].apps = Array(repeating: "example", count: 60).enumerated().map { index, name in
                LauncherApp(name: "\(name) \(index)", launchURL: "example://\(index)", iconReference: "app")
            }
            data.preferences.appearance = .dark
            data.preferences.quickLaunchEnabled = true
        }
        let restored = LocalStorage(defaults: defaults)
        XCTAssertEqual(restored.data, store.data)
        XCTAssertEqual(restored.data.categories[0].apps.last?.sortOrder, 59)
    }

    func testPanelSizes() {
        let size = CGSize(width: 390, height: 580)
        let center = CGPoint(x: 195, y: 300)
        let empty = PanelLayout(size: size, center: center, appCount: 0, rowHeight: 78, headerHeight: 55)
        let small = PanelLayout(size: size, center: center, appCount: 4, rowHeight: 78, headerHeight: 55)
        let large = PanelLayout(size: size, center: center, appCount: 60, rowHeight: 78, headerHeight: 55)
        XCTAssertEqual(small.columns, 4)
        XCTAssertFalse(empty.scrolls)
        XCTAssertFalse(small.scrolls)
        XCTAssertTrue(large.scrolls)
        XCTAssertLessThan(empty.height, small.height)
        XCTAssertLessThan(small.height, large.height)
        XCTAssertLessThan(large.viewport.maxY, size.height)
    }
}

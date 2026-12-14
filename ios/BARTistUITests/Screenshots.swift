import UIKit
import XCTest

@MainActor
final class Screenshots: XCTestCase {
    func testScreenshots() throws {
        let app = XCUIApplication()
        setupSnapshot(app)
        app.launchArguments += ["-bartist.station", "EMBR", "-bartist.appearance", "system"]

        captureSet(
            app,
            appearance: .light,
            trains: "01-Trains",
            stations: "02-Stations",
            map: "03-Map",
            settings: "04-Settings"
        )
        captureSet(
            app,
            appearance: .dark,
            trains: "05-Trains-Dark",
            stations: "06-Stations-Dark",
            map: "07-Map-Dark",
            settings: "08-Settings-Dark"
        )
    }

    private func captureSet(
        _ app: XCUIApplication,
        appearance: XCUIDevice.Appearance,
        trains: String,
        stations: String,
        map: String,
        settings: String
    ) {
        XCUIDevice.shared.appearance = appearance
        app.launch()

        let station = app.buttons["selected-station"]
        XCTAssertTrue(station.waitForExistence(timeout: 20))

        let named = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Embarcadero"),
            object: station
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [named], timeout: 20),
            .completed,
            "Station chip should show Embarcadero"
        )

        let ready = app.descendants(matching: .any)["trains-ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 30), "Trains should finish loading")

        let display = litDisplay()
        snapshotLit(trains, display: display)

        station.tap()
        XCTAssertTrue(app.navigationBars["Select a station"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any)["station-EMBR"].waitForExistence(timeout: 8))
        snapshotLit(stations, display: display)

        app.buttons["Back"].tap()
        XCTAssertTrue(station.waitForExistence(timeout: 8))

        tapTab(app, "Map")
        XCTAssertTrue(app.descendants(matching: .any)["map-screen"].waitForExistence(timeout: 8))
        snapshotLit(map, display: display)

        tapTab(app, "Settings")
        XCTAssertTrue(app.descendants(matching: .any)["settings-screen"].waitForExistence(timeout: 8))
        snapshotLit(settings, display: display)

        app.terminate()
    }

    /// iOS 27 Duo does not expose a TabBar to XCTest; fall back to any matching control.
    private func tapTab(_ app: XCUIApplication, _ name: String) {
        let tabBar = app.tabBars.buttons[name]
        if tabBar.exists {
            tabBar.tap()
            return
        }
        let button = app.buttons[name]
        if button.exists {
            button.tap()
            return
        }
        let any = app.descendants(matching: .any)[name]
        XCTAssertTrue(any.waitForExistence(timeout: 8), "\(name) tab")
        any.firstMatch.tap()
    }

    /// Duo's `XCUIScreen.main` is always the cover. Capture the lit display instead,
    /// and prefix inner shots so they do not replace the folded 01–08 set.
    private func snapshotLit(_ name: String, display: LitDisplay) {
        let key = display.inner ? "Open-\(name)" : name
        snapshot(key, screenshotProvider: display.screen)
    }

    private struct LitDisplay {
        let screen: XCUIScreen
        let inner: Bool
    }

    private func litDisplay() -> LitDisplay {
        let screens = XCUIScreen.screens
        guard screens.count > 1 else {
            return LitDisplay(screen: XCUIScreen.main, inner: false)
        }

        var best: (screen: XCUIScreen, minPixels: CGFloat)?
        for screen in screens {
            let image = screen.screenshot().image
            guard !isMostlyBlack(image) else { continue }
            let minPixels = min(image.size.width, image.size.height) * image.scale
            if best == nil || minPixels > best!.minPixels {
                best = (screen, minPixels)
            }
        }

        let screen = best?.screen ?? XCUIScreen.main
        // Outer 1398×2034, inner 2007×2853 (points × scale).
        return LitDisplay(screen: screen, inner: (best?.minPixels ?? 0) >= 1800)
    }

    private func isMostlyBlack(_ image: UIImage) -> Bool {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let tiny = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        guard let cgImage = tiny.cgImage else { return true }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return true }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2]) < 24
    }
}

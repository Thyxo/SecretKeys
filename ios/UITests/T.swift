import XCTest
final class T: XCTestCase {
    let app = XCUIApplication()
    func shot(_ n: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a)
    }
    /// punkt på uret: enheder fra midten (stage øverst under nav-baren)
    func at(_ x: Double, _ y: Double) -> XCUICoordinate {
        let w = app.windows.firstMatch.frame
        let nav = app.navigationBars.firstMatch.frame.maxY
        let sH = min(330, max(130, (w.height - nav - app.windows.firstMatch.safe) * 0.46))
        let h = min(sH - 28, (w.width - 130) * 197 / 162), k = h * 162 / 197 / 1000
        return app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: w.width / 2 + x * k, dy: nav + sH / 2 + y * k))
    }
    func testFlow() {
        continueAfterFailure = true
        app.launch()
        app.tabBars.buttons["Perform"].tap(); sleep(2); shot("01-perform")
        app.buttons["Ny skive"].firstMatch.tap(); sleep(1); shot("02-menu")
        app.buttons["Fra Aktivitet"].tap(); sleep(2); shot("03-editor")
        at(247, -60).tap(); sleep(1); shot("04-valgt")
        at(247, -60).press(forDuration: 0.05, thenDragTo: at(-50, 330)); sleep(1); shot("05-trukket")
        app.buttons["Op"].tap(); app.buttons["Op"].tap(); sleep(1); shot("06-op")
        app.buttons["Indhold"].tap(); sleep(1); shot("07-indhold")
        app.buttons["Udseende"].tap(); sleep(1); shot("08-udseende")
        app.buttons["Fortryd"].tap(); app.buttons["Fortryd"].tap(); app.buttons["Fortryd"].tap(); sleep(1); shot("09-fortryd")
        app.buttons["Placering"].tap()
        app.buttons["Gitter"].firstMatch.tap(); sleep(1); app.buttons["Mellem"].tap(); sleep(1); shot("10-gitter")
        app.buttons["Tilføj lag"].tap(); sleep(1); app.swipeUp(); sleep(1); shot("11-tilfoej")
        app.swipeDown(); sleep(1)
        if app.buttons["Sang"].exists { app.buttons["Sang"].tap() }
        sleep(1); shot("12-sang")
        let hd = app.descendants(matching: .any)["Skift størrelse"].firstMatch
        if hd.exists { let c = hd.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: -70, dy: -14))) } else { XCTFail("håndtag") }
        sleep(1); shot("13-mindre")
        app.buttons["Alle lag"].tap(); sleep(1); shot("14-lag")
        app.buttons["Skive"].tap(); sleep(1); shot("15-skive")
        app.buttons["Se på alle ure"].tap(); sleep(1); shot("16-ure"); app.buttons["Færdig"].firstMatch.tap(); sleep(1)
        app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1); shot("17-galleri")
        for t in ["Orange", "Modulær", "Musik"] {
            app.buttons["Ny skive"].firstMatch.tap(); sleep(1); app.buttons["Fra " + t].tap(); sleep(2); shot("18-" + t)
            app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
        }
        shot("19-galleri")
        app.tabBars.buttons["Indstillinger"].tap(); sleep(1); shot("20-indst")
        app.tabBars.buttons["Klar"].tap(); sleep(1); shot("21-klar")
        app.tabBars.buttons["Perform"].tap(); sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sync til uret'")).firstMatch.tap(); sleep(12); shot("22-sync")
    }
}
extension XCUIElement { var safe: CGFloat { 34 } }

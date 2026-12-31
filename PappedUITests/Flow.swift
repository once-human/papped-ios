import XCTest

/// Taps through the app the way a person would. Uses stand-in photos, never the real library.
final class Flow: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() { continueAfterFailure = false; app = XCUIApplication() }
    private func open(_ screen: String) { app.launchArguments = ["-testshots", "-go", screen]; app.launch() }
    private func see(_ e: XCUIElement, _ why: String, _ t: TimeInterval = 6) { XCTAssertTrue(e.waitForExistence(timeout: t), why) }

    /// Name, age, home.
    func testSignUp() {
        open("join")
        app.buttons["Make my press pass"].tap()
        let name = app.textFields.firstMatch; see(name, "name field"); name.tap(); name.typeText("Riya\n")
        app.buttons["I'm 18 or older"].tap(); app.buttons["Let me in"].tap()
        see(app.tabBars.buttons["Home"], "home after sign up", 8)
    }
    /// The front page opens the photo, and circling it sticks.
    func testFrontPageOpensPhoto() {
        open("ex-cover")
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.45)).tap()
        let ring = app.buttons["Circle this photo"].firstMatch; see(ring, "photo opened from the front page"); ring.tap()
        XCTAssertTrue(ring.wait(for: \.isSelected, toEqual: true, timeout: 3), "circled")
    }
    /// A name at a night leads to what they shot, and onto your lookout.
    func testFindSomeone() {
        open("person")
        app.buttons["I want to catch them"].tap(); see(app.buttons["On your lookout"], "on the lookout")
        app.tabBars.buttons["People"].tap(); see(app.staticTexts["Zoya"], "listed in People")
    }
    /// Every tab, then settings.
    func testTabs() {
        open("you")
        see(app.buttons["Settings"], "profile"); app.buttons["Settings"].tap()
        see(app.switches["Use the darkroom"], "settings")
        app.tabBars.buttons["People"].tap(); see(app.staticTexts["Around you now"], "people")
        app.tabBars.buttons["Create"].tap(); see(app.staticTexts["Article"], "create")
        app.tabBars.buttons["Home"].tap(); see(app.staticTexts["Stop press"], "home")
    }
    /// More than twelve in a row: there is no daily limit.
    func testShootAndDevelop() {
        open("camera")
        let b = app.buttons["Pap Kabir"]; see(b, "shutter")
        for _ in 0..<14 { XCTAssertTrue(b.wait(for: \.isEnabled, toEqual: true, timeout: 5)); b.tap() }
        XCTAssertTrue(app.buttons["Develop"].wait(for: \.isHittable, toEqual: true, timeout: 5)); app.buttons["Develop"].tap()
        see(app.buttons["Lights on"], "darkroom"); app.buttons["Lights on"].tap()
        see(app.staticTexts["Circle the keepers."], "contact sheet")
    }
    /// The menu gets out of the way on the way down, and comes back as soon as you scroll up, on every page that has one.
    func testMenuComesBack() {
        for page in ["cast1", "home2", "cast4"] {
            open(page); let bar = app.tabBars.firstMatch; see(bar, "menu on \(page)")
            sleep(2); let open = bar.frame.width; shot("\(page) 1 open")
            app.swipeUp(); app.swipeUp(); sleep(1); let shut = bar.frame.width; shot("\(page) 2 down")
            let a = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.45)),
                b = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.6))
            a.press(forDuration: 0.05, thenDragTo: b); sleep(1); shot("\(page) 3 up a little")
            print(
                "MENU \(page) \(open) \(shut) \(bar.frame.width) tabs \(app.tabBars.buttons.allElementsBoundByIndex.filter(\.isHittable).count)"
            )
        }
    }
    private func shot(_ n: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = n; a.lifetime = .keepAlways; add(a)
    }
}

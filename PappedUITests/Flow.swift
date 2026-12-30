import XCTest

/// Taps through the app the way a person would. Uses stand-in photos, never the real library.
final class Flow: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() { continueAfterFailure = false; app = XCUIApplication() }
    private func open(_ screen: String) { app.launchArguments = ["-testshots", "-go", screen]; app.launch() }
    private func see(_ e: XCUIElement, _ why: String, _ t: TimeInterval = 6) { XCTAssertTrue(e.waitForExistence(timeout: t), why) }

    /// Number, code, press pass, home.
    func testSignUp() {
        open("join")
        app.buttons["Continue with your number"].tap()
        let n = app.textFields["Phone number"]; see(n, "number field"); n.tap(); n.typeText("9820000000")
        app.buttons["Send the code"].tap()
        let c = app.textFields["Six digit code"]; see(c, "code field"); c.tap(); c.typeText("123456")
        see(app.staticTexts["Your press pass."], "press pass")
        let name = app.textFields.firstMatch; name.tap(); name.typeText("Riya\n")
        app.buttons["I'm 18 or older"].tap(); app.buttons["Let me in"].tap()
        see(app.tabBars.buttons["Home"], "home after sign up", 8)
    }
    /// The picture on a cover has to open it, not just the caption underneath.
    func testCoverOpensIssue() {
        open("at-stand")
        let cover = app.buttons.matching(NSPredicate(format: "label CONTAINS 'You, issue 1' OR label CONTAINS 'issue 1.'")).firstMatch
        see(cover, "cover on the newsstand"); sleep(1)
        cover.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.4)).tap()
        see(app.buttons["Send this issue"], "issue opened from its cover", 10)
    }
    /// Every tab, then settings.
    func testTabs() {
        open("you")
        see(app.buttons["Settings"], "profile"); app.buttons["Settings"].tap()
        see(app.switches["Use the darkroom"], "settings")
        app.tabBars.buttons["People"].tap(); see(app.staticTexts["Around you now"], "people")
        app.tabBars.buttons["Create"].tap(); see(app.buttons["Publish"], "create")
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
}

import XCTest

final class Flow: XCTestCase {
    let app = XCUIApplication()
    var n = 0
    override func setUp() { continueAfterFailure = false; app.launchArguments = ["-testshots"]; app.launch() }
    func snap(_ name: String) { n += 1; let a = XCTAttachment(screenshot: app.screenshot()); a.name = String(format: "%02d-", n) + name; a.lifetime = .keepAlways; add(a) }
    func tap(_ t: String, _ wait: TimeInterval = 5) {
        let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", t)).firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: wait), "no button \(t)"); b.tap()
    }
    func has(_ t: String, _ wait: TimeInterval = 5) { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", t)).firstMatch.waitForExistence(timeout: wait), "missing \(t)") }
    func develop() {
        let b = app.buttons["Lights on"]; XCTAssertTrue(b.waitForExistence(timeout: 5))
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: b)], timeout: 20), .completed); b.tap(); sleep(2)
    }
    func testEverything() {
        tap("Hand your phone"); sleep(1)
        app.textFields["You"].tap(); app.textFields["You"].typeText("Test\n"); app.textFields["The friend next to you"].typeText("Friend\n"); snap("form")
        tap("They've got"); has("Friend, catch Test"); sleep(1); snap("caught-camera"); tap("Pap Test")
        has("Rock the tray"); sleep(4); snap("darkroom"); develop(); has("Got you"); snap("got-you"); tap("Tear it up"); sleep(2)
        has("Someone has to catch you"); snap("after-tear"); tap("They've got"); sleep(1); tap("Pap Test"); develop(); tap("Keep it"); sleep(1); snap("camera")
        for _ in 0..<4 { tap("Pap Friend"); sleep(2) }
        has("8, left"); tap("Pap Friend"); usleep(350_000); snap("winding"); sleep(2)
        tap("Develop"); sleep(3); snap("roll-dark"); develop(); snap("roll-lit")
        let sheet = app.buttons.matching(NSPredicate(format: "label == 'Friend'")); XCTAssertGreaterThanOrEqual(sheet.count, 4)
        sheet.element(boundBy: 0).tap(); sheet.element(boundBy: 3).tap(); sleep(1); snap("circled"); tap("Print 2"); sleep(2); snap("cover")
        app.swipeUp(); sleep(1); snap("issue15"); app.swipeUp(); app.swipeUp(); app.swipeDown(velocity: .slow); sleep(1); snap("bar")
        tap("Contents"); sleep(1); snap("menu"); tap("Next cover"); sleep(2); snap("vote"); tap("Vote for"); sleep(1); has("lips are sealed"); snap("voted")
        app.swipeDown(velocity: .slow); sleep(1); tap("Contents"); tap("Saturday dinner"); sleep(2); app.swipeUp(); sleep(1); snap("dinner")
    }
    func testPages() {
        tap("Hand your phone"); sleep(1); app.textFields["You"].tap(); app.textFields["You"].typeText("Test\n"); app.textFields["The friend next to you"].typeText("Friend\n")
        tap("They've got"); sleep(1); tap("Pap Test"); develop(); tap("Keep it"); sleep(1)
        tap("Issue 14 is out"); sleep(1); app.swipeUp(); app.swipeUp(); app.swipeDown(velocity: .slow); sleep(1)
        tap("Your file"); sleep(2); snap("file"); app.swipeUp(); sleep(1); snap("file-grid"); app.buttons.matching(NSPredicate(format: "label CONTAINS 'by Friend'")).firstMatch.tap(); sleep(2); snap("photo"); has("Send it"); tap("Back"); sleep(1); tap("Back"); sleep(1)
        tap("Contents"); tap("Saturday dinner"); sleep(2); app.swipeUp(velocity: .slow); tap("Saturday dinner"); sleep(2); snap("sheet")
        let l = app.descendants(matching: .any)["Loupe"].firstMatch; let c = l.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)); c.press(forDuration: 0.1, thenDragTo: c.withOffset(.init(dx: -140, dy: 150))); sleep(1); snap("loupe")
        tap("Back"); sleep(1); app.swipeDown(velocity: .slow); sleep(1); tap("Contents"); tap("Classifieds"); sleep(2); snap("ads")
        app.swipeUp(velocity: .slow); tap("Has anyone"); sleep(3); snap("thread"); tap("This helped"); has("Dev knows"); tap("Back"); sleep(1); tap("Back to the camera"); sleep(1); has("left"); snap("back-at-camera")
    }
}

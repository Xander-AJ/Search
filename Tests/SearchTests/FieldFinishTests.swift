import AppKit
import XCTest
@testable import Search

/// Return on an address the grey ending finished goes to the row it was
/// finished from, at that row's own address: "youtube" finished as
/// youtube.com from a visit to www.youtube.com goes to the www, as a click
/// on the row does. And Shift-Return in the field over other apps searches
/// with the engine chosen for it, as in the window's own field.
@MainActor
final class FieldFinishTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private let page = URL(string: "https://www.tubefinish.example/")!

    func testFinishedFromAWwwVisitGoesToTheWww() throws {
        try withBrowser { browser, _ in
            browser.typed = "tubefin"
            XCTAssertEqual(browser.completed, "tubefinish.example", "finished without the www, as always")
            XCTAssertEqual(History.finishedPlace(browser.completed, among: browser.offers), page)
            browser.submit()
            XCTAssertEqual(browser.active?.address, page, "Return went where the row goes, not to the bare name")
        }
    }

    func testAnAddressNoRowReadsAsIsTakenAsTyped() throws {
        try withBrowser { browser, _ in
            browser.typed = "tubefin"
            XCTAssertNil(History.finishedPlace("tubefinish.example/other", among: browser.offers))
            XCTAssertNil(History.finishedPlace("", among: browser.offers))
        }
    }

    func testLauncherReturnOnAFinishedAddressGoesToTheWww() throws {
        try withBrowser { browser, launcher in
            launcher.show()
            launcher.type("tubefin")
            XCTAssertEqual(launcher.completed, "tubefinish.example")
            launcher.submit()
            XCTAssertEqual(browser.active?.address, page)
        }
    }

    func testLauncherShiftReturnSearchesWithTheShiftEngine() throws {
        try withBrowser { browser, launcher in
            let prefs = browser.prefs
            let saved = (prefs.engine, prefs.shiftEngine)
            defer { (prefs.engine, prefs.shiftEngine) = saved }
            prefs.engine = .ecosia
            prefs.shiftEngine = .google
            launcher.show()
            launcher.type("skunk works")
            let shiftReturn = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0, windowNumber: 0,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            XCTAssertTrue(launcher.take(shiftReturn), "the key is the launcher's")
            let address = try XCTUnwrap(browser.active?.address)
            XCTAssertEqual(address.host(), "www.google.com")
            XCTAssertEqual(URLComponents(url: address, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "q" }?.value, "skunk works")
        }
    }

    func testLauncherShiftReturnWithNoEngineIsLeftToReturn() throws {
        try withBrowser { browser, launcher in
            let prefs = browser.prefs
            let saved = prefs.shiftEngine
            defer { prefs.shiftEngine = saved }
            prefs.shiftEngine = nil
            launcher.show()
            launcher.type("skunk works")
            let shiftReturn = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0, windowNumber: 0,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
            XCTAssertFalse(launcher.take(shiftReturn), "plain Return handles it")
        }
    }

    private func commandReturn() throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
    }

    /// An open page that tops the list for what is typed.
    private func openDocs(in browser: Browser, title: String) -> Tab {
        let tab = browser.newTab()
        tab.restore(url: URL(string: "https://docs.tubefinish.example/")!, title: title)
        return tab
    }

    func testLauncherReturnTakesTheOpenTabOnTop() throws {
        try withBrowser { browser, launcher in
            let docs = openDocs(in: browser, title: "Tube Finish Docs")
            launcher.show()
            launcher.type("tubefinish.example")
            XCTAssertNotNil(launcher.offers.first?.tab, "the open page is on top of the list")
            launcher.submit()
            XCTAssertEqual(browser.active?.id, docs.id, "plain Return still goes to the row on top")
        }
    }

    func testLauncherCommandReturnOpensTheTextNotTheTabOnTop() throws {
        try withBrowser { browser, launcher in
            let docs = openDocs(in: browser, title: "Tube Finish Docs")
            launcher.show()
            launcher.type("tubefinish.example")
            XCTAssertNotNil(launcher.offers.first?.tab, "the open page is on top of the list")
            XCTAssertTrue(launcher.take(try commandReturn()), "the key is the launcher's")
            XCTAssertNotEqual(browser.active?.id, docs.id)
            XCTAssertEqual(browser.active?.address?.host(), "tubefinish.example")
        }
    }

    func testLauncherCommandReturnSearchesWordsWithTheDefaultEngine() throws {
        try withBrowser { browser, launcher in
            let prefs = browser.prefs
            let saved = prefs.engine
            defer { prefs.engine = saved }
            prefs.engine = .ecosia
            let notes = openDocs(in: browser, title: "skunk works notes")
            launcher.show()
            launcher.type("skunk works")
            XCTAssertEqual(launcher.offers.first?.tab, notes.id, "the open page is on top of the list")
            XCTAssertTrue(launcher.take(try commandReturn()))
            let address = try XCTUnwrap(browser.active?.address)
            XCTAssertNotEqual(browser.active?.id, notes.id)
            XCTAssertEqual(address.host(), "www.ecosia.org")
            XCTAssertEqual(URLComponents(url: address, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "q" }?.value, "skunk works")
        }
    }

    func testLauncherCommandReturnOpensTheFinishedAddress() throws {
        try withBrowser { browser, launcher in
            launcher.show()
            launcher.type("tubefin")
            XCTAssertEqual(launcher.completed, "tubefinish.example")
            XCTAssertTrue(launcher.take(try commandReturn()))
            XCTAssertEqual(browser.active?.address?.host(), "tubefinish.example", "the bare name the field shows, not the www row")
        }
    }

    private func withBrowser(_ body: (Browser, Launcher) throws -> Void) rethrows {
        _ = NSApplication.shared
        let activationPolicy = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        browser.window = window
        let previous = Front.shared.browser
        let prefs = browser.prefs
        let saved = (prefs.launcher, prefs.launcherLittle, prefs.bench, prefs.returnTakesTop)
        let launcher = Launcher()
        browser.history.record(page, title: "Tube Finish")
        Front.shared.set(browser)
        defer {
            launcher.dismiss(keeping: false)
            (prefs.launcher, prefs.launcherLittle, prefs.bench, prefs.returnTakesTop) = saved
            Front.shared.set(previous)
            browser.history.forget(History.identity(for: page))
            browser.closeAll()
            window.close()
            NSApp.setActivationPolicy(activationPolicy)
        }
        prefs.launcher = true
        prefs.launcherLittle = false
        prefs.bench = true
        prefs.returnTakesTop = false
        browser.newTab()
        browser.edit()
        try body(browser, launcher)
    }
}

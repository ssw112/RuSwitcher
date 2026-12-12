import XCTest
@testable import RuSwitcher

final class PasteInsertTests: XCTestCase {
    private var d: UserDefaults!

    override func setUp() {
        super.setUp()
        d = UserDefaults(suiteName: "ruswitcher.tests.pasteinsert")!
        d.removePersistentDomain(forName: "ruswitcher.tests.pasteinsert")
    }

    override func tearDown() {
        d.removePersistentDomain(forName: "ruswitcher.tests.pasteinsert")
        super.tearDown()
    }

    func testDefaultAppsIsWave() {
        XCTAssertEqual(PasteInsert.apps(d), ["dev.commandline.waveterm"])
        XCTAssertEqual(PasteInsert.bundleIDIfListed("dev.commandline.waveterm", d), "dev.commandline.waveterm")
        XCTAssertNil(PasteInsert.bundleIDIfListed("com.apple.Notes", d))
        XCTAssertNil(PasteInsert.bundleIDIfListed(nil, d))
    }

    func testCustomAndEmptyAppList() {
        d.set(["com.example.term", "dev.commandline.waveterm"], forKey: PasteInsert.appsKey)
        XCTAssertEqual(PasteInsert.bundleIDIfListed("com.example.term", d), "com.example.term")
        d.set([String](), forKey: PasteInsert.appsKey)   // explicit empty list disables the feature
        XCTAssertNil(PasteInsert.bundleIDIfListed("dev.commandline.waveterm", d))
    }

    func testGapDefaultAndClamp() {
        XCTAssertEqual(PasteInsert.gapUs(d), 40_000)
        d.set(100, forKey: PasteInsert.gapKey)
        XCTAssertEqual(PasteInsert.gapUs(d), 5_000)
        d.set(9_000_000, forKey: PasteInsert.gapKey)
        XCTAssertEqual(PasteInsert.gapUs(d), 300_000)
        d.set(60_000, forKey: PasteInsert.gapKey)
        XCTAssertEqual(PasteInsert.gapUs(d), 60_000)
    }

    func testRestoreDelayDefaultAndClamp() {
        XCTAssertEqual(PasteInsert.restoreDelayUs(d), 150_000)
        d.set(1, forKey: PasteInsert.restoreDelayKey)
        XCTAssertEqual(PasteInsert.restoreDelayUs(d), 20_000)
        d.set(99_000_000, forKey: PasteInsert.restoreDelayKey)
        XCTAssertEqual(PasteInsert.restoreDelayUs(d), 2_000_000)
        d.set(250_000, forKey: PasteInsert.restoreDelayKey)
        XCTAssertEqual(PasteInsert.restoreDelayUs(d), 250_000)
    }
}

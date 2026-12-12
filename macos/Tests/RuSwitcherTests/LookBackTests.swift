import XCTest
import AppKit
@testable import RuSwitcher

final class LookBackTests: XCTestCase {
    private func keys(_ n: Int) -> [TypedKey] {
        (0..<n).map { TypedKey(keyCode: UInt16($0 + 1), shift: false, caps: false) }
    }

    private func word(_ n: Int, spaces: Int = 1, layout: String = "uk", bundle: String? = "app") -> LookBackWord {
        LookBackWord(keys: keys(n), spaces: spaces, layoutID: layout, bundleID: bundle)
    }

    /// Stub pair table: typed Cyrillic -> ABC text, one char per key.
    private func deps(table: [String: String] = ["иге": "but", "иг": "bu", "ыщьуфышьш": "somethin"],
                      valid: Set<String> = ["but", "bu"], denied: Bool = false) -> LookBack.Deps {
        // convert() is called with the keys of word N-1; the stub identifies it by key count.
        let byCount: [Int: String] = Dictionary(table.map { ($0.key.count, $0.key) }, uniquingKeysWith: { a, _ in a })
        return LookBack.Deps(
            convert: { k in byCount[k.count].map { ($0, table[$0]!) } },
            isValidTarget: { valid.contains($0) },
            isValidWord: { valid.contains($0) },
            isDenied: { _, _ in denied },
            punctThroughPair: { $0 })
    }

    private func plan(prevKeys: Int = 3, prevSpaces: Int = 1, prevLayout: String = "uk", curLayout: String = "uk",
                      nowLayout: String = "uk", prevBundle: String? = "app", front: String? = "app",
                      max: Int = 5, deps d: LookBack.Deps? = nil) -> LookBack.Plan? {
        LookBack.plan(prev: word(prevKeys, spaces: prevSpaces, layout: prevLayout, bundle: prevBundle),
                      current: word(4, layout: curLayout), frontBundleID: front,
                      currentLayoutID: nowLayout, maxLetters: max, deps: d ?? deps())
    }

    func testConvertsShortPreviousWord() {
        let p = plan()
        XCTAssertEqual(p, LookBack.Plan(letters: 3, eraseCount: 4, original: "иге ", converted: "but "))
    }

    func testSixLetterWordIsLeftAlone() {
        let d = deps(table: ["аааааа": "bbbbbb"], valid: ["bbbbbb"])
        XCTAssertNil(plan(prevKeys: 6, deps: d))
    }

    func testMaxLettersSettingRaisesLimit() {
        let d = deps(table: ["аааааа": "bbbbbb"], valid: ["bbbbbb"])
        XCTAssertNotNil(plan(prevKeys: 6, max: 6, deps: d))
    }

    func testPunctuationOnlyWordWithoutSpaceIsLeftAlone() {
        XCTAssertNil(plan(prevSpaces: 0))
        XCTAssertNil(plan(prevSpaces: 2))
    }

    func testDifferentLayoutsAreLeftAlone() {
        XCTAssertNil(plan(prevLayout: "en"))
        XCTAssertNil(plan(nowLayout: "en"))
    }

    func testDifferentAppIsLeftAlone() {
        XCTAssertNil(plan(front: "other"))
        XCTAssertNil(plan(prevBundle: "other"))
    }

    func testConversionThatIsNotAWordIsLeftAlone() {
        XCTAssertNil(plan(deps: deps(valid: [])))
    }

    func testDeniedWordIsLeftAlone() {
        XCTAssertNil(plan(deps: deps(denied: true)))
    }

    func testMixedLettersAndDigitsAreLeftAlone() {
        let d = deps(table: ["иге": "b2t"], valid: ["b2t"])
        XCTAssertNil(plan(deps: d))
    }

    func testOneLetterWordIsLeftAlone() {
        let d = deps(table: ["и": "b"], valid: ["b"])
        XCTAssertNil(plan(prevKeys: 1, deps: d))
    }

    func testTrailingPunctuationIsConvertedThroughPair() {
        // "иг," -> "bu,": core 2 letters, "," literal; erase = 3 keys + space
        var d = deps(table: ["иг,": "bu,"])
        d.punctThroughPair = { _ in "," }
        let p = plan(prevKeys: 3, deps: d)
        XCTAssertEqual(p, LookBack.Plan(letters: 2, eraseCount: 4, original: "иг, ", converted: "bu, "))
    }

    func testSettingDefaultsAndClamp() {
        let d = UserDefaults(suiteName: "lookback.tests")!
        d.removePersistentDomain(forName: "lookback.tests")
        XCTAssertTrue(LookBack.enabled(d))
        XCTAssertEqual(LookBack.maxLetters(d), 5)
        d.set(false, forKey: LookBack.enabledKey)
        d.set(99, forKey: LookBack.maxLettersKey)
        XCTAssertFalse(LookBack.enabled(d))
        XCTAssertEqual(LookBack.maxLetters(d), 12)
    }

    // MARK: KeyboardMonitor state

    private let autoKey = "com.ruswitcher.autoConvert"
    private let lbKey = LookBack.enabledKey
    private var savedAuto: Any?, savedLB: Any?

    override func setUp() {
        super.setUp()
        savedAuto = UserDefaults.standard.object(forKey: autoKey)
        savedLB = UserDefaults.standard.object(forKey: lbKey)
        UserDefaults.standard.set(true, forKey: autoKey)
        UserDefaults.standard.removeObject(forKey: lbKey)
    }

    override func tearDown() {
        for (k, v) in [(autoKey, savedAuto), (lbKey, savedLB)] {
            if let v { UserDefaults.standard.set(v, forKey: k) } else { UserDefaults.standard.removeObject(forKey: k) }
        }
        super.tearDown()
    }

    private let kB: UInt16 = 11, kU: UInt16 = 32, kT: UInt16 = 17, kW: UInt16 = 13, kH: UInt16 = 4, kA: UInt16 = 0

    @MainActor
    private func typeWord(_ m: KeyboardMonitor, _ codes: [UInt16], thenSpace: Bool = true) {
        for c in codes { m.handleKeyDown(keyCode: c, flags: []) }
        if thenSpace { m.handleKeyDown(keyCode: KC.space, flags: []) }
    }

    @MainActor
    private func twoWords(_ m: KeyboardMonitor) {
        typeWord(m, [kB, kU, kT])
        typeWord(m, [kW, kH, kA, kT])
    }

    @MainActor
    func testMonitorKeepsPreviousWord() {
        let m = KeyboardMonitor()
        m.layoutIDResolver = { "uk" }
        twoWords(m)
        XCTAssertEqual(m.lookBackPrev?.keys.map(\.keyCode), [kB, kU, kT])
        XCTAssertEqual(m.lookBack?.keys.count, 4)
        XCTAssertEqual(m.lookBackPrev?.layoutID, "uk")
    }

    @MainActor
    func testMonitorDropsOnBackspaceBetween() {
        let m = KeyboardMonitor()
        m.layoutIDResolver = { "uk" }
        typeWord(m, [kB, kU, kT])
        m.handleKeyDown(keyCode: kW, flags: [])
        m.handleKeyDown(keyCode: KC.backspace, flags: [])
        for c in [kW, kH, kA, kT] { m.handleKeyDown(keyCode: c, flags: []) }
        m.handleKeyDown(keyCode: KC.space, flags: [])
        XCTAssertNil(m.lookBackPrev)
    }

    @MainActor
    func testMonitorDropsOnDoubleSpace() {
        let m = KeyboardMonitor()
        m.layoutIDResolver = { "uk" }
        typeWord(m, [kB, kU, kT])
        m.handleKeyDown(keyCode: KC.space, flags: [])
        typeWord(m, [kW, kH, kA, kT])
        XCTAssertNil(m.lookBackPrev)
    }

    @MainActor
    func testMonitorDropsOnNavigationAndShortcuts() {
        for clear in [{ (m: KeyboardMonitor) in m.handleKeyDown(keyCode: KC.left, flags: []) },
                      { m in m.handleKeyDown(keyCode: KC.enter, flags: []) },
                      { m in m.handleKeyDown(keyCode: 9, flags: .maskCommand) },
                      { m in m.clearLookBack() },
                      { m in m.markConverted() }] {
            let m = KeyboardMonitor()
            m.layoutIDResolver = { "uk" }
            typeWord(m, [kB, kU, kT])
            clear(m)
            typeWord(m, [kW, kH, kA, kT])
            XCTAssertNil(m.lookBackPrev)
        }
    }

    @MainActor
    func testMonitorDisabledSettingRecordsNothing() {
        UserDefaults.standard.set(false, forKey: lbKey)
        let m = KeyboardMonitor()
        m.layoutIDResolver = { "uk" }
        twoWords(m)
        XCTAssertNil(m.lookBack)
        XCTAssertNil(m.lookBackPrev)
    }

    @MainActor
    func testMonitorPunctuationThenSpaceKeepsWord() {
        let m = KeyboardMonitor()
        m.layoutIDResolver = { "uk" }
        m.punctuationBoundaryResolver = { code, _ in code == 44 }
        typeWord(m, [kB, kU, 44], thenSpace: false)
        XCTAssertEqual(m.lookBack?.spaces, 0)
        m.handleKeyDown(keyCode: KC.space, flags: [])
        XCTAssertEqual(m.lookBack?.spaces, 1)
        typeWord(m, [kW, kH, kA, kT])
        XCTAssertEqual(m.lookBackPrev?.keys.count, 3)
    }

    @MainActor
    func testMonitorPunctuationWithoutSpaceDropsWord() {
        let m = KeyboardMonitor()
        m.layoutIDResolver = { "uk" }
        m.punctuationBoundaryResolver = { code, _ in code == 44 }
        typeWord(m, [kB, kU, 44], thenSpace: false)
        typeWord(m, [kW, kH, kA, kT])
        XCTAssertNil(m.lookBackPrev)
    }

}

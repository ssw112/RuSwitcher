import XCTest
import AppKit
@testable import RuSwitcher

final class WordEndPunctuationTests: XCTestCase {
    private let punctKey = "com.ruswitcher.wordEnd.punct"
    private let autoKey = "com.ruswitcher.autoConvert"
    // ABC key codes
    private let kG: UInt16 = 5, kH: UInt16 = 4, kB: UInt16 = 11
    private let kSlash: UInt16 = 44, kPeriod: UInt16 = 47, kComma: UInt16 = 43

    private var savedPunct: Any?, savedAuto: Any?

    override func setUp() {
        super.setUp()
        savedPunct = UserDefaults.standard.object(forKey: punctKey)
        savedAuto = UserDefaults.standard.object(forKey: autoKey)
        UserDefaults.standard.removeObject(forKey: punctKey)
    }

    override func tearDown() {
        for (k, v) in [(punctKey, savedPunct), (autoKey, savedAuto)] {
            if let v { UserDefaults.standard.set(v, forKey: k) } else { UserDefaults.standard.removeObject(forKey: k) }
        }
        super.tearDown()
    }

    /// Stub: only key 44 (no shift) is a boundary, like '/' on ABC paired with '.' on Ukrainian-PC.
    @MainActor
    private func monitor() -> KeyboardMonitor {
        let m = KeyboardMonitor()
        m.punctuationBoundaryResolver = { code, shift in code == 44 && !shift }
        return m
    }

    // MARK: pure rule

    func testBoundaryRulePairs() {
        // ABC '/' <-> Ukrainian-PC '.'
        XCTAssertTrue(DynamicKeyMapping.isPunctuationBoundary(current: "/", other: "."))
        // Ukrainian-PC '.' <-> ABC '/'
        XCTAssertTrue(DynamicKeyMapping.isPunctuationBoundary(current: ".", other: "/"))
        // ABC shift+'/' '?' <-> Ukrainian-PC ','
        XCTAssertTrue(DynamicKeyMapping.isPunctuationBoundary(current: "?", other: ","))
        XCTAssertTrue(DynamicKeyMapping.isPunctuationBoundary(current: "!", other: "!"))
        // keys that are letters on the other side stay in the word
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: ".", other: "ю"))
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: ",", other: "б"))
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: ";", other: "ж"))
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: "ю", other: "."))
        // digits and non-sentence marks
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: "1", other: "1"))
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: "-", other: "-"))
        XCTAssertFalse(DynamicKeyMapping.isPunctuationBoundary(current: "(", other: ")"))
    }

    // MARK: KeyboardMonitor trigger (stubbed resolver)

    @MainActor
    func testPunctuationEndsWordWithZeroBoundary() {
        let m = monitor()
        m.handleKeyDown(keyCode: kG, flags: [])
        m.handleKeyDown(keyCode: kH, flags: [])
        m.handleKeyDown(keyCode: kSlash, flags: [])
        XCTAssertEqual(m.prevWordKeys.map(\.keyCode), [kG, kH, kSlash])
        XCTAssertEqual(m.boundaryCount, 0)
        XCTAssertEqual(m.wordBeforeBoundaryLength, 3)
        XCTAssertEqual(m.currentWordLength, 0)
        XCTAssertTrue(m.currentWordKeys.isEmpty)
        XCTAssertEqual(m.lineKeys.count, 3)
        // following Space only counts, the word stays reachable for the manual trigger
        m.handleKeyDown(keyCode: KC.space, flags: [])
        XCTAssertEqual(m.boundaryCount, 1)
        XCTAssertEqual(m.prevWordKeys.count, 3)
    }

    @MainActor
    func testNewLetterAfterPunctuationDropsPreviousWord() {
        let m = monitor()
        for c in [kG, kH, kSlash] { m.handleKeyDown(keyCode: c, flags: []) }
        m.handleKeyDown(keyCode: kB, flags: [])
        XCTAssertTrue(m.prevWordKeys.isEmpty)
        XCTAssertEqual(m.boundaryCount, 0)
        XCTAssertEqual(m.currentWordLength, 1)
    }

    @MainActor
    func testNonBoundaryKeysDoNotEnd() {
        let m = monitor()
        // ABC '.' / ',' resolve to false (ю / б on Ukrainian-PC): word continues
        for c in [kG, kPeriod, kComma, kH] { m.handleKeyDown(keyCode: c, flags: []) }
        XCTAssertEqual(m.currentWordLength, 4)
        XCTAssertTrue(m.prevWordKeys.isEmpty)
    }

    @MainActor
    func testShiftedKeyUsesShiftInResolver() {
        let m = monitor()
        m.handleKeyDown(keyCode: kG, flags: [])
        m.handleKeyDown(keyCode: kSlash, flags: .maskShift)   // stub: shift+44 is not a boundary
        XCTAssertEqual(m.currentWordLength, 2)
        XCTAssertTrue(m.prevWordKeys.isEmpty)
    }

    @MainActor
    func testLonePunctuationAndEllipsisDoNotEnd() {
        let m = monitor()
        m.handleKeyDown(keyCode: kSlash, flags: [])
        XCTAssertEqual(m.currentWordLength, 1)
        XCTAssertTrue(m.prevWordKeys.isEmpty)
        // "word." ends the word, the following dots start a punctuation-only token
        let m2 = monitor()
        for c in [kG, kH, kSlash] { m2.handleKeyDown(keyCode: c, flags: []) }
        m2.handleKeyDown(keyCode: kSlash, flags: [])
        m2.handleKeyDown(keyCode: kSlash, flags: [])
        XCTAssertTrue(m2.prevWordKeys.isEmpty, "a further key drops the stale previous word")
        XCTAssertEqual(m2.currentWordLength, 2)
    }

    @MainActor
    func testOptionKeyNeverEnds() {
        let m = monitor()
        m.optionLayerResolver = { _, _, _ in "÷" }
        m.handleKeyDown(keyCode: kG, flags: [])
        m.handleKeyDown(keyCode: kSlash, flags: .maskAlternate)
        XCTAssertEqual(m.currentWordLength, 2)
        XCTAssertTrue(m.prevWordKeys.isEmpty)
    }

    @MainActor
    func testSettingOffDoesNotEnd() {
        UserDefaults.standard.set(false, forKey: punctKey)
        let m = monitor()
        for c in [kG, kH, kSlash] { m.handleKeyDown(keyCode: c, flags: []) }
        XCTAssertEqual(m.currentWordLength, 3)
        XCTAssertTrue(m.prevWordKeys.isEmpty)
    }

    @MainActor
    func testBoundaryFiresOnceAndNotOnFollowingSpace() {
        UserDefaults.standard.set(true, forKey: autoKey)   // pipeline active
        let m = monitor()
        var fired = 0
        m.onWordBoundary = { fired += 1 }
        for c in [kG, kH, kSlash] { m.handleKeyDown(keyCode: c, flags: []) }
        m.handleKeyDown(keyCode: KC.space, flags: [])
        let done = expectation(description: "main queue drained")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 2)
        XCTAssertEqual(fired, 1)
    }

    // MARK: planner

    @MainActor
    private func requireDictionaries() throws {
        let langs = NSSpellChecker.shared.availableLanguages.map { String($0.prefix(2)) }
        for l in ["uk", "ru", "en"] where !langs.contains(l) {
            throw XCTSkip("NSSpellChecker has no \(l) dictionary on this machine")
        }
    }

    @MainActor
    func testPlanConvertsWordWithPunctuationKeyAsLastKey() throws {
        try requireDictionaries()
        // "ghbdtn/" on ABC = "привет." on Ukrainian-PC; the '/' key is the sentence period
        let plan = LayoutDetector.plan(typed: "ghbdtn/", converted: "привет.", canSplit: true,
                                       currentLang: "en", otherLang: "uk", capsLock: false)
        guard case .convert(let core) = plan else { return XCTFail("expected convert, got \(plan)") }
        XCTAssertEqual(core, 6)
        // the tail goes through the pair, not the keycode table: '/' -> '.'
        XCTAssertEqual(String("ghbdtn/".dropFirst(core)), "/")
    }

    @MainActor
    func testPlanKeepsCorrectTextAndAbbreviations() throws {
        try requireDictionaries()
        for (typed, converted) in [("hello/", "руддщ."), ("main.py", "ьфштюзн"), ("e.g.", "у.п."), ("3.14", "3юю4")] {
            let plan = LayoutDetector.plan(typed: typed, converted: converted, canSplit: typed.count == converted.count,
                                           currentLang: "en", otherLang: "uk", capsLock: false)
            if case .convert = plan { XCTFail("\(typed) must not convert") }
        }
    }
}

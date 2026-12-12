import XCTest
import Carbon
@testable import RuSwitcher

final class OptionLayerTests: XCTestCase {
    // Key codes (ANSI): s = 1, e = 14
    private let kS: UInt16 = 1
    private let kE: UInt16 = 14

    private func layoutData(_ id: String) -> Data? {
        let props = [kTISPropertyInputSourceID as String: id] as CFDictionary
        guard let list = TISCreateInputSourceList(props, true)?.takeRetainedValue() as? [TISInputSource],
              let src = list.first,
              let ptr = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        return Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
    }

    // MARK: KeyboardMonitor (stubbed layout resolver, no installed layouts needed)

    @MainActor
    func testOptionLetterIsAppendedNotReset() {
        let m = KeyboardMonitor()
        m.optionLayerResolver = { code, _, _ in code == 1 ? "ы" : nil }
        m.handleKeyDown(keyCode: 0, flags: [])                 // plain 'a'
        m.handleKeyDown(keyCode: 1, flags: .maskAlternate)     // Option+s
        m.handleKeyDown(keyCode: 0, flags: [])
        XCTAssertEqual(m.currentWordLength, 3)
        XCTAssertEqual(m.currentWordKeys.map(\.option), [false, true, false])
        XCTAssertEqual(m.lineKeys.count, 3)
    }

    @MainActor
    func testDeadKeyComboStillResets() {
        let m = KeyboardMonitor()
        m.optionLayerResolver = { _, _, _ in nil }             // resolver says: dead / not one char
        m.handleKeyDown(keyCode: 0, flags: [])
        m.handleKeyDown(keyCode: 14, flags: .maskAlternate)    // Option+e
        XCTAssertEqual(m.currentWordLength, 0)
        XCTAssertTrue(m.currentWordKeys.isEmpty)
    }

    @MainActor
    func testCmdOrCtrlWithOptionResets() {
        let m = KeyboardMonitor()
        m.optionLayerResolver = { _, _, _ in "ß" }
        m.handleKeyDown(keyCode: 0, flags: [])
        m.handleKeyDown(keyCode: 1, flags: [.maskAlternate, .maskCommand])
        XCTAssertEqual(m.currentWordLength, 0)
        m.handleKeyDown(keyCode: 0, flags: [])
        m.handleKeyDown(keyCode: 1, flags: [.maskAlternate, .maskControl])
        XCTAssertEqual(m.currentWordLength, 0)
    }

    @MainActor
    func testOptionBackspaceResetsPlainBackspaceRemovesOne() {
        let m = KeyboardMonitor()
        m.handleKeyDown(keyCode: 0, flags: [])
        m.handleKeyDown(keyCode: 11, flags: [])
        m.handleKeyDown(keyCode: 51, flags: [])                // Backspace
        XCTAssertEqual(m.currentWordLength, 1)
        m.handleKeyDown(keyCode: 51, flags: .maskAlternate)    // Option+Backspace
        XCTAssertEqual(m.currentWordLength, 0)
        XCTAssertTrue(m.currentWordKeys.isEmpty)
    }

    // MARK: UCKeyTranslate on real layout data (ABC ships with macOS; others skipped if absent)

    func testABCOptionLayer() throws {
        let abc = try XCTUnwrap(layoutData("com.apple.keylayout.ABC"), "ABC layout not available")
        XCTAssertEqual(DynamicKeyMapping.optionLayerChar(kS, shift: false, caps: false, layoutData: abc), "ß")
        XCTAssertNil(DynamicKeyMapping.optionLayerChar(kE, shift: false, caps: false, layoutData: abc), "Option+E is a dead key on ABC")
        XCTAssertNil(DynamicKeyMapping.optionLayerChar(50, shift: false, caps: false, layoutData: abc), "Option+` is a dead key on ABC")
    }

    func testConvertKeysMapsThroughOptionLayer() throws {
        let abc = try XCTUnwrap(layoutData("com.apple.keylayout.ABC"), "ABC layout not available")
        guard let ua = layoutData("com.apple.keylayout.Ukrainian-PC") ?? layoutData("com.apple.keylayout.RussianWin") else {
            throw XCTSkip("no Cyrillic layout installed")
        }
        let target = DynamicKeyMapping.optionLayerChar(kS, shift: false, caps: false, layoutData: ua)
        // Option+s typed on ABC gives ß; the Cyrillic layout's Option+s must be a single char or the word is not converted.
        let keys = [TypedKey(keyCode: kS, shift: false, caps: false, option: true)]
        let r = DynamicKeyMapping.convertKeys(keys, sourceData: abc, targetData: ua)
        if let t = target {
            XCTAssertEqual(r?.original, "ß")
            XCTAssertEqual(r?.converted, String(t))
        } else {
            XCTAssertNil(r)
        }
    }

    func testConvertKeysRejectsDeadKeyOnTarget() throws {
        let abc = try XCTUnwrap(layoutData("com.apple.keylayout.ABC"), "ABC layout not available")
        // Option+e is dead on ABC: as source or target the word must not convert.
        let keys = [TypedKey(keyCode: 0, shift: false, caps: false),
                    TypedKey(keyCode: kE, shift: false, caps: false, option: true)]
        XCTAssertNil(DynamicKeyMapping.convertKeys(keys, sourceData: abc, targetData: abc))
    }

    func testPlainKeysUnaffectedByOptionField() throws {
        let abc = try XCTUnwrap(layoutData("com.apple.keylayout.ABC"), "ABC layout not available")
        let keys = [TypedKey(keyCode: kS, shift: false, caps: false)]
        let r = DynamicKeyMapping.convertKeys(keys, sourceData: abc, targetData: abc)
        XCTAssertEqual(r?.original, "s")
    }
}

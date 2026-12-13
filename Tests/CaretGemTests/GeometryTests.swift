import Testing
import Foundation
@testable import CaretGem

@Test func recognizedIcons() {
    #expect(Mode(iconDescription: "statusModeEn Dark") == .english)
    #expect(Mode(iconDescription: "statusModeCn Light") == .chinese)
    #expect(Mode(iconDescription: "statusModeCn_Dark") == .chinese)
    #expect(Mode(iconDescription: "statusModeEnInput Dark") == .unknown)
    #expect(Mode(iconDescription: "statusModeUpper") == .unknown)
    #expect(Mode(iconDescription: "") == .unknown)
}

@Test func filterScope() {
    var f = ModeFilter()
    #expect(f.resolve(.english, sameField: false, now: 0) == .english)
    #expect(f.resolve(.unknown, sameField: true, now: 1) == .english)
    #expect(f.resolve(.unknown, sameField: true, now: 1.29) == .english)
    #expect(f.resolve(.unknown, sameField: true, now: 1.31) == .unknown)
    #expect(f.resolve(.chinese, sameField: true, now: 2) == .chinese)
    #expect(f.resolve(.english, sameField: true, now: 2.01) == .english)
    #expect(f.resolve(.unknown, sameField: false, now: 2.02) == .unknown)
}

@Test func caretBounds() {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 700)
    let caret = CGRect(x: 100, y: 90, width: 0, height: 20)
    let placement = Anchor.insertionPoint(caret, in: screen)
    #expect(placement?.point(primaryTop: 700, screens: [screen]) == CGPoint(x: 92, y: 618))
    #expect(placement?.point(primaryTop: 700, screens: [screen], position: .below) == CGPoint(x: 100, y: 582))
    #expect(Anchor.insertionPoint(.zero, in: screen) == nil)
    #expect(Anchor.insertionPoint(screen, in: screen) == nil)
    #expect(Anchor.insertionPoint(caret.offsetBy(dx: -400, dy: 0), in: screen) == nil)
    let bottom = Anchor(rect: caret.offsetBy(dx: 0, dy: 587), fallback: false)
    #expect(bottom.point(primaryTop: 700, screens: [screen], position: .below) == CGPoint(x: 100, y: 31))
    let extra = screen.offsetBy(dx: -1000, dy: 100)
    let left = Anchor(rect: caret.offsetBy(dx: -1000, dy: 0), fallback: false)
    #expect(left.point(primaryTop: 700, screens: [screen, extra]) == CGPoint(x: -908, y: 618))
    let box = Anchor(rect: CGRect(x: 50, y: 100, width: 180, height: 30), fallback: true)
    #expect(box.point(primaryTop: 700, screens: [screen]) == CGPoint(x: 42, y: 608))
}

@Test func positionPreferenceAndScreenEdges() {
    #expect(GemPosition(saved: nil) == .upperLeft)
    #expect(GemPosition(saved: "bad") == .upperLeft)
    #expect(GemPosition(saved: "below") == .below)
    let screen = CGRect(x: 0, y: 0, width: 700, height: 500)
    let top = Anchor(rect: CGRect(x: 3, y: 2, width: 0, height: 20), fallback: false)
    #expect(top.point(primaryTop: 500, screens: [screen]) == CGPoint(x: 8, y: 470))
}

private let document = CaretLocator(field: CGRect(x: 60, y: 80, width: 600, height: 400), multiline: true)
private let corner = CGRect(x: 60, y: 80, width: 0, height: 18)

@Test func lineStartOverridesCornerAndPreviousRow() {
    let first = CGRect(x: 75, y: 160, width: 11, height: 18)
    let result = document.locate(marker: corner, index: 20, bounds: { i, n in
        guard i == 20 else { return nil }
        return n == 1 ? first : CGRect(x: 75, y: 142, width: 0, height: 18)
    }, lineNumber: { _ in nil }, lineRange: { _ in nil })
    #expect(result?.rect == CGRect(x: 75, y: 160, width: 0, height: 18))
}

@Test func newlineAndTrailingEmptyRow() {
    let newline = CGRect(x: 75, y: 160, width: 568, height: 18)
    let empty = document.locate(marker: nil, index: 20, bounds: { _, n in
        n == 1 ? newline : nil
    }, lineNumber: { _ in nil }, lineRange: { _ in nil })
    #expect(empty?.rect.minY == 160)
    let end = document.locate(marker: nil, index: 21, bounds: { i, n in
        i == 20 && n == 1 ? newline : nil
    }, lineNumber: { _ in 3 }, lineRange: { $0 == 2 ? NSRange(location: 20, length: 1) : nil })
    #expect(end?.rect == CGRect(x: 75, y: 178, width: 0, height: 18))
}

@Test func missingGeometryAndScroll() {
    let lost = document.locate(marker: corner, index: 10, bounds: { _, _ in .zero },
                               lineNumber: { _ in nil }, lineRange: { _ in nil })
    #expect(lost == nil)
    let hidden = document.locate(marker: corner.offsetBy(dx: 4, dy: 9), index: 10,
                                 visible: NSRange(location: 40, length: 100), bounds: { _, _ in nil },
                                 lineNumber: { _ in nil }, lineRange: { _ in nil })
    #expect(hidden == nil)
    let box = CaretLocator(field: CGRect(x: 3, y: 5, width: 152, height: 24), multiline: false)
    let fallback = box.locate(marker: nil, index: nil, bounds: { _, _ in nil },
                              lineNumber: { _ in nil }, lineRange: { _ in nil })
    #expect(fallback?.fallback == true)
}

@Test func gemOutlineSizes() {
    #expect(GemSize(saved: nil) == .medium)
    #expect(GemSize(saved: "invalid") == .medium)
    #expect(GemSize.allCases.map(\.diameter) == [6, 8, 12])
    for size in GemSize.allCases {
        #expect(GemSize(saved: size.rawValue) == size)
        let bounds = size.path.boundingBoxOfPath
        #expect(abs(bounds.width + GemSize.stroke - size.diameter) < 0.01)
        #expect(abs(bounds.height + GemSize.stroke - size.diameter) < 0.01)
        #expect(abs(bounds.midX) < 0.01 && abs(bounds.midY) < 0.01)
    }
}

@Test func systemModeNeverReadsSogouHint() {
    var calls = 0
    func hint(_ pid: pid_t) -> Mode { calls += 1; return .english }
    let mode = DetectionMode(saved: "system")
    #expect(mode == .system)
    #expect(mode.resolve(.sogou(0), readHint: hint) == .chinese)
    #expect(mode.resolve(.sogou(42), readHint: hint) == .chinese)
    #expect(mode.resolve(.latin, readHint: hint) == .english)
    #expect(mode.resolve(.other, readHint: hint) == .unknown)
    #expect(calls == 0)
}

@Test func originalModePreservesInternalSwitching() {
    #expect(DetectionMode(saved: nil) == .sogou)
    #expect(DetectionMode(saved: "unrecognized") == .sogou)
    let mode = DetectionMode(saved: "sogou")
    #expect(mode.resolve(.sogou(0)) { _ in .english } == .unknown)
    for sample in [Mode.unknown, .chinese, .english] {
        #expect(mode.resolve(.sogou(42)) { _ in sample } == sample)
        #expect(mode.resolve(.latin) { _ in sample } == .english)
    }
}

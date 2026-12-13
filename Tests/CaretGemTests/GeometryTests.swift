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
    #expect(placement?.point(primaryTop: 700, screens: [screen]) == CGPoint(x: 100, y: 582))
    #expect(Anchor.insertionPoint(.zero, in: screen) == nil)
    #expect(Anchor.insertionPoint(screen, in: screen) == nil)
    #expect(Anchor.insertionPoint(caret.offsetBy(dx: -400, dy: 0), in: screen) == nil)
    let bottom = Anchor(rect: caret.offsetBy(dx: 0, dy: 587), fallback: false)
    #expect(bottom.point(primaryTop: 700, screens: [screen]) == CGPoint(x: 100, y: 31))
    let extra = screen.offsetBy(dx: -1000, dy: 100)
    let left = Anchor(rect: caret.offsetBy(dx: -1000, dy: 0), fallback: false)
    #expect(left.point(primaryTop: 700, screens: [screen, extra]) == CGPoint(x: -900, y: 582))
    let box = Anchor(rect: CGRect(x: 50, y: 100, width: 180, height: 30), fallback: true)
    #expect(box.point(primaryTop: 700, screens: [screen]) == CGPoint(x: 41, y: 588))
}

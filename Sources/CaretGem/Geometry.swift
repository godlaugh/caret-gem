// SPDX-License-Identifier: GPL-3.0-only
// Adapted from runjuu/InputSourcePro 2.13.2, AXSwift.swift (see NOTICE).
// 2026-12-13: geometry-only input, edge fallback and multi-display placement.
import Foundation

typealias Mode = SogouModeReader.Mode

struct ModeFilter {
    private var known: Mode = .unknown
    private var missingSince: TimeInterval?

    mutating func resolve(_ sample: Mode, sameField: Bool, now: TimeInterval) -> Mode {
        if !sameField || sample != .unknown {
            known = sample
            missingSince = nil
        } else if let start = missingSince {
            if now - start >= 0.3 { known = .unknown }
        } else {
            missingSince = now
        }
        return known
    }
}

struct Anchor: Sendable, Equatable {
    let rect: CGRect   // AX coordinates, top left origin
    let fallback: Bool

    static func insertionPoint(_ rect: CGRect, in field: CGRect) -> Anchor? {
        guard [rect.origin.x, rect.origin.y, rect.width, rect.height].allSatisfy(\.isFinite),
              rect.width >= 0, rect.width <= 10, rect.height > 0, rect.height <= 200,
              field.insetBy(dx: -4, dy: -5).contains(CGPoint(x: rect.midX, y: rect.midY))
        else { return nil }
        return Anchor(rect: rect, fallback: false)
    }

    // AX uses top-left coordinates, while AppKit uses the bottom of the primary display.
    func point(primaryTop: CGFloat, screens: [CGRect], position: GemPosition = .upperLeft) -> CGPoint? {
        let x = fallback ? rect.minX + min(8, rect.width / 2) : rect.midX
        let center = CGPoint(x: x, y: primaryTop - rect.midY)
        guard let screen = screens.first(where: { $0.contains(center) }) else { return nil }
        let pad: CGFloat = 8
        let above = primaryTop - rect.minY + pad
        let below = primaryTop - rect.maxY - pad
        let useTop = position == .upperLeft ? above <= screen.maxY - pad : below < screen.minY + pad
        let targetX = position == .upperLeft ? rect.minX - pad : x
        return CGPoint(
            x: min(screen.maxX - pad, max(screen.minX + pad, targetX)),
            y: min(screen.maxY - pad, max(screen.minY + pad, useTop ? above : below))
        )
    }
}

enum GemPosition: String, CaseIterable {
    case upperLeft, below

    init(saved: String?) { self = saved.flatMap(Self.init(rawValue:)) ?? .upperLeft }
    var title: String { self == .upperLeft ? "光标左上方" : "光标正下方" }
}

// Ask for ranges and coordinates only. Keep the common, valid caret path cheap.
struct CaretLocator {
    let field: CGRect
    let multiline: Bool

    func locate(marker: CGRect?, index: Int?, visible: NSRange? = nil, bounds: (Int, Int) -> CGRect?,
                lineNumber: (Int) -> Int?, lineRange: (Int) -> NSRange?) -> Anchor? {
        func caret(_ rect: CGRect?) -> Anchor? {
            guard let rect, let anchor = Anchor.insertionPoint(rect, in: field) else { return nil }
            // Some editors return the text area's origin as a placeholder for a missing caret.
            if multiline, index != 0, abs(rect.minX - field.minX) < 1,
               abs(rect.minY - field.minY) < 1 { return nil }
            return anchor
        }
        func leadingEdge(_ rect: CGRect?) -> Anchor? {
            guard let rect, rect.width.isFinite, rect.height > 0 else { return nil }
            return caret(CGRect(x: rect.minX, y: rect.minY, width: 0, height: rect.height))
        }
        if let index, let visible, visible.length > 0,
           index < visible.location || index > NSMaxRange(visible) { return nil }
        if let exact = caret(marker) { return exact }
        if let i = index, i >= 0, i < Int.max {
            // NSTextView can return the previous row's Y for a zero-length range.
            // A newline glyph may span the entire available width.
            let glyph = bounds(i, 1)
            if let glyph, glyph.width < min(200, field.width / 2),
               let edge = leadingEdge(glyph) { return edge }
            let direct = caret(bounds(i, 0))
            // The final newline can cover two rows. Its union starts at the
            // left margin, so use the preceding glyph to find the actual X.
            if let glyph, glyph.width <= field.width + 4,
               glyph.height <= (direct?.rect.height ?? glyph.height) * 1.5,
               let edge = leadingEdge(glyph) { return edge }
            if multiline, let line = lineNumber(i), line >= 0 {
                let row = lineRange(line)
                if let row, row.location == i, row.length > 1,
                   let start = leadingEdge(bounds(i, row.length)) { return start }
                if row?.location == i || row == nil {
                    // NSTextView can omit the range of the last, empty row entirely.
                    let prior = line > 0 ? lineRange(line - 1) : nil
                    let priorRect = prior.flatMap { r -> CGRect? in
                        guard r.length > 0, NSMaxRange(r) == i else { return nil }
                        return bounds(r.location, 1)
                    }
                    if let prev = priorRect, prev.height > 0, prev.height <= 200 {
                        if let direct, direct.rect.minY > prev.minY + prev.height / 2 { return direct }
                        if let edge = leadingEdge(prev.offsetBy(dx: 0, dy: prev.height)) { return edge }
                    }
                    if let direct { return direct }
                    if line < Int.max, let next = lineRange(line + 1), next.length > 0,
                       let rect = bounds(next.location, 1) {
                        return leadingEdge(rect.offsetBy(dx: 0, dy: -rect.height))
                    }
                    return nil
                }
            }
            // At the end of a nonempty row prefer the trailing edge of its last glyph.
            if i > 0, let prev = bounds(i - 1, 1), prev.width > 0, prev.width < 200,
               let edge = caret(CGRect(x: prev.maxX, y: prev.minY, width: 0, height: prev.height)),
               direct.map({ abs($0.rect.minX - prev.maxX) <= 2 }) ?? true { return edge }
            if let direct { return direct }
        }
        // A document-sized fallback would put the diamond in the window corner.
        guard field.height <= 44, !multiline || index == nil || index == 0 else { return nil }
        return Anchor(rect: field, fallback: true)
    }
}

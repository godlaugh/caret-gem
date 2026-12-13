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

    // Flip against the primary display, including when a secondary screen is above it.
    func point(primaryTop: CGFloat, screens: [CGRect]) -> CGPoint? {
        let x = fallback ? rect.minX + 8 : rect.midX
        let y = primaryTop - (fallback ? rect.minY + min(12, rect.height / 2) : rect.midY)
        guard let screen = screens.first(where: { $0.contains(CGPoint(x: x, y: y)) }) else { return nil }
        let pad: CGFloat = 8
        let below = primaryTop - rect.maxY - 8
        let above = primaryTop - rect.minY + 8
        let targetX = fallback && rect.minX >= screen.minX + 17 ? rect.minX - 9 : x
        let targetY = fallback ? y : (below < screen.minY + pad ? above : below)
        return CGPoint(
            x: min(screen.maxX - pad, max(screen.minX + pad, targetX)),
            y: min(screen.maxY - pad, max(screen.minY + pad, targetY))
        )
    }
}

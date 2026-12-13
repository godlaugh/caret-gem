import AppKit
import Carbon

enum Source: Equatable, Sendable {
    case sogou(pid_t), latin, other

    @MainActor static func current() -> Source {
        guard let ref = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return .other }
        func property(_ key: CFString) -> String? {
            guard let value = TISGetInputSourceProperty(ref, key) else { return nil }
            return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
        }
        if property(kTISPropertyBundleID) == SogouModeReader.bundleID,
           let app = NSRunningApplication.runningApplications(withBundleIdentifier: SogouModeReader.bundleID)
            .first(where: { !$0.isTerminated }) {
            return .sogou(app.processIdentifier)
        }
        switch property(kTISPropertyInputSourceID) {
        case "com.apple.keylayout.ABC", "com.apple.keylayout.US": return .latin
        default: return .other
        }
    }
}

struct Reading: Sendable {
    var anchor: Anchor?
    var mode: Mode = .unknown
}

// All synchronous cross-process AX calls stay off the UI thread.
actor Reader {
    private var lastField: AXUIElement?
    private var lastSource = Source.other
    private var filter = ModeFilter()

    func sample(pid: pid_t, source: Source) -> Reading {
        guard source != .other, let field = Self.focus(pid),
              let anchor = Self.locate(field) else {
            lastField = nil
            return Reading()
        }
        var same = false
        if lastSource == source, let lastField { same = CFEqual(lastField, field) }
        lastField = field
        lastSource = source
        let sample: Mode
        switch source {
        case .latin: sample = .english
        case let .sogou(pid): sample = SogouModeReader.read(pid: pid)
        case .other: sample = .unknown
        }
        return Reading(anchor: anchor, mode: filter.resolve(sample, sameField: same,
                                                           now: ProcessInfo.processInfo.systemUptime))
    }

    private static func attr(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, key as CFString, &raw) == .success else { return nil }
        return raw
    }

    private static func focus(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.06)
        guard let raw = attr(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let field = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.06)
        guard let role = attr(field, kAXRoleAttribute) as? String,
              ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role),
              attr(field, kAXSubroleAttribute) as? String != "AXSecureTextField" else { return nil }
        return field
    }

    private static func unpack<T>(_ raw: CFTypeRef?, _ type: AXValueType, _ zero: T) -> T? {
        guard let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var value = zero
        return withUnsafeMutablePointer(to: &value) { ptr in
            AXValueGetValue(raw as! AXValue, type, ptr) ? ptr.pointee : nil
        }
    }

    private static func locate(_ e: AXUIElement) -> Anchor? {
        guard let pos = unpack(attr(e, kAXPositionAttribute), .cgPoint, CGPoint.zero),
              let size = unpack(attr(e, kAXSizeAttribute), .cgSize, CGSize.zero),
              size.width > 1, size.height > 1, size.width.isFinite, size.height.isFinite,
              pos.x.isFinite, pos.y.isFinite else { return nil }
        let field = CGRect(origin: pos, size: size)
        func bounds(_ key: String, _ range: CFTypeRef) -> CGRect? {
            var raw: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(e, key as CFString, range, &raw) == .success
            else { return nil }
            return unpack(raw, .cgRect, CGRect.zero)
        }
        if let marker = attr(e, "AXSelectedTextMarkerRange"),
           let rect = bounds("AXBoundsForTextMarkerRange", marker),
           let anchor = Anchor.insertionPoint(rect, in: field) { return anchor }
        if let selected = unpack(attr(e, kAXSelectedTextRangeAttribute), .cfRange, CFRange()),
           selected.location >= 0, selected.location < Int.max {
            func native(_ location: Int, _ length: Int) -> CGRect? {
                var r = CFRange(location: location, length: length)
                guard let value = AXValueCreate(.cfRange, &r) else { return nil }
                return bounds(kAXBoundsForRangeParameterizedAttribute, value)
            }
            let i = selected.location
            if let rect = native(i, 0), let anchor = Anchor.insertionPoint(rect, in: field) {
                return anchor
            }
            // Some web editors expose glyph bounds but an empty caret rectangle.
            for offset in [0, -1] where i + offset >= 0 {
                if let rect = native(i + offset, 1), rect.width > 0, rect.width < 200,
                   let anchor = Anchor.insertionPoint(CGRect(x: offset == 0 ? rect.minX : rect.maxX,
                                                             y: rect.minY, width: 0, height: rect.height),
                                                      in: field) { return anchor }
            }
        }
        return Anchor(rect: field, fallback: true)
    }
}

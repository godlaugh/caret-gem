import AppKit
import Carbon

enum DetectionMode: String, CaseIterable, Sendable {
    case system, sogou

    init(saved: String?) {
        self = saved.flatMap(Self.init(rawValue:)) ?? .sogou
    }

    var title: String {
        self == .system ? "按系统输入源" : "按搜狗内部状态"
    }

    func resolve(_ source: Source, readHint: (pid_t) -> Mode) -> Mode {
        switch source {
        case .latin: return .english
        case .other: return .unknown
        case let .sogou(pid):
            if self == .system { return .chinese }
            guard pid > 0 else { return .unknown }
            return readHint(pid)
        }
    }
}

enum Source: Equatable, Sendable {
    case sogou(pid_t), latin, other

    @MainActor static func current() -> Source {
        guard let ref = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return .other }
        func property(_ key: CFString) -> String? {
            guard let value = TISGetInputSourceProperty(ref, key) else { return nil }
            return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
        }
        let id = property(kTISPropertyInputSourceID)
        if id == "com.sogou.inputmethod.sogou.pinyin" || property(kTISPropertyBundleID) == SogouModeReader.bundleID {
            let app = NSRunningApplication.runningApplications(withBundleIdentifier: SogouModeReader.bundleID)
                .first(where: { !$0.isTerminated })
            return .sogou(app?.processIdentifier ?? 0)
        }
        switch id {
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
    private var lastDetection: DetectionMode?
    private var filter = ModeFilter()

    func sample(pid: pid_t, source: Source, detection: DetectionMode = .sogou) -> Reading {
        guard source != .other, let (field, multiline) = Self.focus(pid),
              let anchor = Self.locate(field, multiline: multiline) else {
            lastField = nil
            return Reading()
        }
        var same = false
        if lastDetection == detection, lastSource == source, let lastField { same = CFEqual(lastField, field) }
        lastField = field
        lastSource = source
        lastDetection = detection
        let sample = detection.resolve(source, readHint: SogouModeReader.read(pid:))
        return Reading(anchor: anchor, mode: filter.resolve(sample, sameField: same,
                                                           now: ProcessInfo.processInfo.systemUptime))
    }

    private static func attr(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
        var raw: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, key as CFString, &raw) == .success else { return nil }
        return raw
    }

    private static func focus(_ pid: pid_t) -> (AXUIElement, Bool)? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.06)
        guard let raw = attr(app, kAXFocusedUIElementAttribute),
              CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
        let field = raw as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.06)
        guard let role = attr(field, kAXRoleAttribute) as? String,
              ["AXTextArea", "AXTextField", "AXComboBox", "AXSearchField"].contains(role),
              attr(field, kAXSubroleAttribute) as? String != "AXSecureTextField" else { return nil }
        return (field, role == "AXTextArea")
    }

    private static func unpack<T>(_ raw: CFTypeRef?, _ type: AXValueType, _ zero: T) -> T? {
        guard let raw, CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
        var value = zero
        return withUnsafeMutablePointer(to: &value) { ptr in
            AXValueGetValue(raw as! AXValue, type, ptr) ? ptr.pointee : nil
        }
    }

    private static func locate(_ e: AXUIElement, multiline: Bool) -> Anchor? {
        guard let pos = unpack(attr(e, kAXPositionAttribute), .cgPoint, CGPoint.zero),
              let size = unpack(attr(e, kAXSizeAttribute), .cgSize, CGSize.zero),
              size.width > 1, size.height > 1, size.width.isFinite, size.height.isFinite,
              pos.x.isFinite, pos.y.isFinite else { return nil }
        let field = CGRect(origin: pos, size: size)
        func query(_ key: String, _ value: CFTypeRef) -> CFTypeRef? {
            var raw: CFTypeRef?
            guard AXUIElementCopyParameterizedAttributeValue(e, key as CFString, value, &raw) == .success
            else { return nil }
            return raw
        }
        let marker = attr(e, "AXSelectedTextMarkerRange").flatMap {
            unpack(query("AXBoundsForTextMarkerRange", $0), .cgRect, CGRect.zero)
        }
        let selection = unpack(attr(e, kAXSelectedTextRangeAttribute), .cfRange, CFRange())
        func validRange(_ raw: CFTypeRef?) -> NSRange? {
            guard let r = unpack(raw, .cfRange, CFRange()), r.location >= 0, r.length >= 0,
                  r.length <= Int.max - r.location else { return nil }
            return NSRange(location: r.location, length: r.length)
        }
        let visible = multiline ? validRange(attr(e, kAXVisibleCharacterRangeAttribute)) : nil
        return CaretLocator(field: field, multiline: multiline).locate(
            marker: marker, index: selection?.location, visible: visible,
            bounds: { location, length in
                var r = CFRange(location: location, length: length)
                guard let value = AXValueCreate(.cfRange, &r) else { return nil }
                return unpack(query(kAXBoundsForRangeParameterizedAttribute, value), .cgRect, CGRect.zero)
            },
            lineNumber: { index in
                (query(kAXLineForIndexParameterizedAttribute, NSNumber(value: index)) as? NSNumber)?.intValue
            },
            lineRange: { line in
                validRange(query(kAXRangeForLineParameterizedAttribute, NSNumber(value: line)))
            })
    }
}

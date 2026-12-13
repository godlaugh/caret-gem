import AppKit
import ApplicationServices
import Carbon

/// A best-effort snapshot of Sogou's mode hint, not a supported IME API.
/// No keyboard interception, input-source writes, screenshots or text reads.
enum SogouModeReader {
    enum Mode: String, Sendable {
        case chinese, english, unknown

        init(iconDescription: String) {
            let name = iconDescription.split { $0 == " " || $0 == "_" }.first
            switch name {
            case "statusModeCn": self = .chinese
            case "statusModeEn": self = .english
            default: self = .unknown
            }
        }
    }

    static let bundleID = "com.sogou.inputmethod.sogou"


    /// AX calls are synchronous. Use a serial background queue, with one read in flight.
    static func read(pid: pid_t) -> Mode {
        guard pid > 0, AXIsProcessTrusted() else { return .unknown }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        guard let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement]
        else { return .unknown }
        var result = Mode.unknown
        for window in windows.prefix(16) {
            guard let rawSize = attribute(window, kAXSizeAttribute),
                  CFGetTypeID(rawSize) == AXValueGetTypeID() else { continue }
            var size = CGSize.zero
            guard AXValueGetValue(rawSize as! AXValue, .cgSize, &size),
                  (24...64).contains(size.width), abs(size.width - size.height) < 1,
                  let children = attribute(window, kAXChildrenAttribute) as? [AXUIElement]
            else { continue }
            for child in children.prefix(6) {
                guard attribute(child, kAXRoleAttribute) as? String == kAXImageRole,
                      let name = attribute(child, kAXDescriptionAttribute) as? String
                else { continue }
                let mode = Mode(iconDescription: name)
                guard mode != .unknown else { continue }
                if result != .unknown && result != mode { return .unknown }
                result = mode
            }
        }
        return result
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success
        else { return nil }
        return value
    }
}

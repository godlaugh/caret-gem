import Carbon
import Foundation
import IOKit.hid

// Only the Karabiner virtual keyboard, only Shift, Control and the Space usage.
// Never request device reports, text, other keys or app/window metadata.
let keyboard = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
let match: [String: Any] = [
  "VendorID": 1452, "ProductID": 591, "PrimaryUsagePage": 1, "PrimaryUsage": 6,
  "Product": "Karabiner DriverKit VirtualHIDKeyboard 1.8.0",
]
IOHIDManagerSetDeviceMatching(keyboard, match as CFDictionary)
let usages = [225, 229, 224, 228, 44].map { ["UsagePage": 7, "Usage": $0] as CFDictionary }
IOHIDManagerSetInputValueMatchingMultiple(keyboard, usages as CFArray)
func sourceName() -> String {
  guard let s = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
    let v = TISGetInputSourceProperty(s, kTISPropertyInputSourceID)
  else { return "?" }
  let id = Unmanaged<CFString>.fromOpaque(v).takeUnretainedValue() as String
  if id == "com.apple.keylayout.ABC" { return "ABC" }
  if id.hasPrefix("com.sogou.") { return "Sogou" }
  return "other"
}
let now = { ProcessInfo.processInfo.systemUptime }
let start = now()
var held = Set<UInt32>()
var pressed: Double?

var chord: Double?
var previous = sourceName()
var attempts = 0
func log(_ s: String) {
  print(String(format: "%.3f", now() - start), s)
  fflush(stdout)
}
let callback: IOHIDValueCallback = { _, code, _, value in
  guard code == kIOReturnSuccess else { return }
  let e = IOHIDValueGetElement(value)
  guard IOHIDElementGetUsagePage(e) == 7 else { return }
  let u = IOHIDElementGetUsage(e)
  guard [225, 229, 224, 228, 44].contains(u) else { return }
  let down = IOHIDValueGetIntegerValue(value) != 0
  if u == 44 {
    if down && (!held.isDisjoint(with: [224, 228])) && (!held.isDisjoint(with: [225, 229])) {
      chord = now()
      log("Ctrl+Shift+Space down source=" + sourceName())
    } else if !down, let t = chord {
      log("chord duration=\(Int((now()-t)*1000))ms")
      chord = nil
    }
    return
  }
  if down { held.insert(u) } else { held.remove(u) }
  guard u == 225 || u == 229 else { return }
  if down {
    pressed = now()
  } else if let t = pressed {
    let ms = Int((now() - t) * 1000)
    if ms >= 8 {
      log("Shift duration=\(ms)ms source=" + sourceName())
      attempts += 1
    }
    pressed = nil
  }
}
IOHIDManagerRegisterInputValueCallback(keyboard, callback, nil)
IOHIDManagerScheduleWithRunLoop(keyboard, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
let status = IOHIDManagerOpen(keyboard, 0)
guard status == kIOReturnSuccess, let devices = IOHIDManagerCopyDevices(keyboard),
  CFSetGetCount(devices) > 0
else {
  print("No matching available Karabiner keyboard", status)
  exit(1)
}
log("ready, filtered virtual keyboard, initial=" + previous)
let seconds = min(60, max(1, Int(CommandLine.arguments.dropFirst().first ?? "") ?? 45))
while now() - start < Double(seconds) {
  CFRunLoopRunInMode(.defaultMode, 0.025, false)
  let s = sourceName()
  if previous != s {
    log("IME " + previous + " -> " + s)
    previous = s
  }
}
IOHIDManagerClose(keyboard, 0)
log("finished, shifts=\(attempts)")

import Carbon
import Foundation

let abc = "com.apple.keylayout.ABC"
let sogou = "com.sogou.inputmethod.sogou.pinyin"
func identifier(_ source: TISInputSource) -> String? {
  guard let p = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
  return Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String
}
func current() -> String? {
  guard let input = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
  return identifier(input)
}
func other(_ s: String) -> String? {
  switch s {
  case abc: return sogou
  case sogou: return abc
  default: return nil
  }
}
let args = Array(CommandLine.arguments.dropFirst())
guard args == ["--check"] || args == ["--toggle"] else {
  print("Usage: switch-ime --check | --toggle")
  exit(64)
}
guard let list = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource],
  list.contains(where: { identifier($0) == abc }), list.contains(where: { identifier($0) == sogou })
else {
  print("Enable ABC and Sogou Pinyin in macOS Input Sources.")
  exit(69)
}
guard let before = current(), let target = other(before),
  let dest = list.first(where: { identifier($0) == target })
else {
  if args == ["--check"] { print("Both sources available. Current source is outside this pair.") }
  exit(0)
}
if args == ["--check"] {
  precondition(other(abc) == sogou && other(sogou) == abc && other("other") == nil)
  print("available: ABC and Sogou, dry run:", before, "->", target)
  exit(0)
}
guard current() == before else { exit(75) }
guard TISSelectInputSource(dest) == noErr else { exit(1) }
// Never send a second toggle: a delayed success must not be undone.
let until = Date(timeIntervalSinceNow: 0.30)
repeat {
  RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
  if current() == target { exit(0) }
} while Date() < until
exit(2)

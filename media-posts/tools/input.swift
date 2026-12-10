// Plays mouse and keyboard input into the game window while a demo is filmed, so clicks in the
// game's own windows are real clicks (hover highlight, click sound). One command per call:
//
//   input move X Y [MS]          glide the pointer to X,Y (global points) over MS milliseconds (eased)
//   input click X Y [MS]         glide there, then a left click
//   input key NAME [NAME...]     press and release keys: a-z, 0-9, return, escape, tab, backspace, space
//   input scroll X Y STEPS       wheel steps at X,Y (positive: up, which zooms in)
//
// Posting events needs the Accessibility permission for the terminal that runs record.sh.
import CoreGraphics
import Foundation

let a = CommandLine.arguments
let src = CGEventSource(stateID: .hidSystemState)

func here() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

func glide(to p: CGPoint, ms: Double) {
  let from = here()
  let steps = max(1, Int(ms / 8))
  for i in 1...steps {
    let t = Double(i) / Double(steps)
    let f = t * t * (3 - 2 * t)
    let q = CGPoint(x: from.x + (p.x - from.x) * f, y: from.y + (p.y - from.y) * f)
    CGEvent(mouseEventSource: src, mouseType: .mouseMoved, mouseCursorPosition: q, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(8000)
  }
}

let codes: [String: CGKeyCode] = [
  "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
  "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26,
  "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
  "return": 36, "left": 123, "right": 124, "delete": 117, "tab": 48, "space": 49, "backspace": 51, "escape": 53,
]

func point(_ i: Int) -> CGPoint { CGPoint(x: Double(a[i])!, y: Double(a[i + 1])!) }

switch a[1] {
case "move":
  glide(to: point(2), ms: a.count > 4 ? Double(a[4])! : 400)
case "click":
  let p = point(2)
  glide(to: p, ms: a.count > 4 ? Double(a[4])! : 400)
  usleep(120_000)
  CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
  usleep(70_000)
  CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
case "drag":
  // Left-button drag from X1,Y1 to X2,Y2 over MS milliseconds (pans the space map).
  let p = point(2), q = point(4)
  glide(to: p, ms: 200)
  CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
  let ms = a.count > 6 ? Double(a[6])! : 600
  let steps = max(1, Int(ms / 8))
  for i in 1...steps {
    let t = Double(i) / Double(steps)
    let f = t * t * (3 - 2 * t)
    let r = CGPoint(x: p.x + (q.x - p.x) * f, y: p.y + (q.y - p.y) * f)
    CGEvent(mouseEventSource: src, mouseType: .leftMouseDragged, mouseCursorPosition: r, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(8000)
  }
  CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: q, mouseButton: .left)?.post(tap: .cghidEventTap)
case "key":
  for name in a[2...] {
    // "cmd+a": modifiers before the key, joined with "+".
    var parts = name.split(separator: "+").map(String.init)
    let key = parts.removeLast()
    var flags = CGEventFlags()
    for m in parts { flags.insert(m == "cmd" ? .maskCommand : m == "ctrl" ? .maskControl : m == "shift" ? .maskShift : .maskAlternate) }
    guard let c = codes[key] else { FileHandle.standardError.write("unknown key \(name)\n".data(using: .utf8)!); exit(1) }
    let down = CGEvent(keyboardEventSource: src, virtualKey: c, keyDown: true)
    let up = CGEvent(keyboardEventSource: src, virtualKey: c, keyDown: false)
    down?.flags = flags
    up?.flags = flags
    down?.post(tap: .cghidEventTap)
    usleep(50_000)
    up?.post(tap: .cghidEventTap)
    usleep(60_000)
  }
case "scroll":
  glide(to: point(2), ms: 200)
  let n = Int32(a[4])!
  for _ in 0..<abs(n) {
    CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: n > 0 ? 1 : -1, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    usleep(40_000)
  }
default:
  exit(2)
}

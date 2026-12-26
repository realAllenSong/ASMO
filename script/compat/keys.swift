// Real input for script/compat/check.py on a test Mac: keys, clicks and the pinyin input method, sent as the
// keyboard and mouse send them. Never run on a Mac someone is using: it types into whatever is in front.
//   keys type "text" | keys key 36 [cmd|shift] | keys click X Y | keys pinyin | keys abc | keys sources
import AppKit
import Carbon

func post(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
        event.flags = flags
        event.post(tap: .cghidEventTap)
        usleep(12_000)
    }
}
let codes: [Character: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
    "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29,
    "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46, " ": 49, "\n": 36]
func source(_ id: String) {
    let all = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
    for each in all {
        let name = Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(each, kTISPropertyInputSourceID)).takeUnretainedValue() as String
        if name == id { print(id, "enable", TISEnableInputSource(each), "select", TISSelectInputSource(each)); return }
    }
    print("no source", id)
}
let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "type": for c in args[1] { if let code = codes[c] { post(code); usleep(40_000) } }
case "key": post(CGKeyCode(args[1])!, args.contains("cmd") ? .maskCommand : args.contains("shift") ? .maskShift : [])
case "click":
    let at = CGPoint(x: Double(args[1])!, y: Double(args[2])!)
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: at, mouseButton: .left)!.post(tap: .cghidEventTap); usleep(60_000)
    }
case "pinyin": source("com.apple.inputmethod.SCIM"); source("com.apple.inputmethod.SCIM.ITABC")
case "abc": source("com.apple.keylayout.ABC")
default: print("trusted", AXIsProcessTrusted(), "screens", NSScreen.screens.map { "\($0.frame) x\($0.backingScaleFactor)" })
}
RunLoop.current.run(until: Date().addingTimeInterval(0.05))

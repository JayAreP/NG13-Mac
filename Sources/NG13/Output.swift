import AppKit
import CoreGraphics

// turns a binding into CGEvents. down on press, up on release, so a held G key is a
// held keyboard key. needs the accessibility grant or macOS drops every post silently
enum Output {
    private static let gate = NSLock()
    private static var modCount: [Keymap.Mod: Int] = [:]
    private static var buttons = Set<MouseBtn>()

    private static let src: CGEventSource? = {
        let s = CGEventSource(stateID: .hidSystemState)
        // dont freeze the real mouse/keyboard for a beat after each post
        s?.localEventsSuppressionInterval = 0
        return s
    }()

    private static let modCode: [Keymap.Mod: UInt16] = [.ctrl: 0x3B, .shift: 0x38, .alt: 0x3A, .win: 0x37]
    private static let modFlag: [Keymap.Mod: CGEventFlags] = [.ctrl: .maskControl, .shift: .maskShift, .alt: .maskAlternate, .win: .maskCommand]
    private static let modMask: CGEventFlags = [.maskControl, .maskShift, .maskAlternate, .maskCommand]

    static var allowed: Bool { CGPreflightPostEventAccess() }

    // pops the "control this computer" prompt once, after that its the settings pane
    @discardableResult
    static func ask() -> Bool { CGRequestPostEventAccess() }

    static func send(_ b: KeyBinding, _ down: Bool) {
        switch b.kind {
        case .keys: keys(Keymap.parse(b.keys), down)
        case .mouse: mouse(b.button, down)
        // macros dont go through here, Runner plays them
        default: break
        }
    }

    // modifiers lead on the way down and trail on the way up
    static func keys(_ toks: [Keymap.Token], _ down: Bool) {
        if down {
            for t in toks { token(t, true) }
        } else {
            for t in toks.reversed() { token(t, false) }
        }
    }

    // LButton etc inside a combo or macro step go out as real clicks
    private static func token(_ t: Keymap.Token, _ down: Bool) {
        switch t {
        case .key(let k): key(k, down)
        case .mod(let m): mod(m, down)
        case .mouse(let b): mouse(b, down)
        }
    }

    // caller holds gate
    private static func flags() -> CGEventFlags {
        var f: CGEventFlags = []
        for (m, n) in modCount where n > 0 { f.insert(modFlag[m]!) }
        return f
    }

    // what a real board sets on these, some apps care
    private static func extra(_ code: UInt16) -> CGEventFlags {
        switch code {
        case 0x7B...0x7E: return [.maskNumericPad, .maskSecondaryFn]
        case 0x72, 0x73, 0x74, 0x75, 0x77, 0x79: return .maskSecondaryFn
        case 0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A: return .maskSecondaryFn
        case 0x41, 0x43, 0x45, 0x4B, 0x4E, 0x52...0x59, 0x5B, 0x5C: return .maskNumericPad
        default: return []
        }
    }

    private static func key(_ code: UInt16, _ down: Bool) {
        gate.lock()
        var f = flags()
        gate.unlock()

        // a real shift held while pressing a G key still counts
        f.formUnion(CGEventSource.flagsState(.hidSystemState).intersection(modMask))
        f.formUnion(extra(code))

        guard let e = CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: down) else { return }
        e.flags = f
        e.post(tap: .cghidEventTap)
    }

    // counted, so two things holding shift = one shift down and it only comes up
    // when the last one lets go
    private static func mod(_ m: Keymap.Mod, _ down: Bool) {
        gate.lock()
        let n = max((modCount[m] ?? 0) + (down ? 1 : -1), 0)
        modCount[m] = n
        let edge = down ? n == 1 : n == 0
        let f = flags()
        gate.unlock()

        guard edge, let e = CGEvent(keyboardEventSource: src, virtualKey: modCode[m]!, keyDown: down) else { return }
        // e.post(tap: .cghidEventTap)
        // ^ comes through as a plain keydown, apps never saw shift held
        e.type = .flagsChanged
        e.flags = f
        e.post(tap: .cghidEventTap)
    }

    static func mouse(_ b: MouseBtn, _ down: Bool) {
        switch b {
        // one notch per press, nothing on release
        case .wheelUp: if down { wheel(1) }
        case .wheelDown: if down { wheel(-1) }
        default: click(b, down)
        }
    }

    private static func cursor() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

    private static func click(_ b: MouseBtn, _ down: Bool) {
        gate.lock()
        if down { buttons.insert(b) } else { buttons.remove(b) }
        let f = flags()
        gate.unlock()

        let type: CGEventType
        let num: Int64
        switch b {
        case .left: type = down ? .leftMouseDown : .leftMouseUp; num = 0
        case .right: type = down ? .rightMouseDown : .rightMouseUp; num = 1
        case .middle: type = down ? .otherMouseDown : .otherMouseUp; num = 2
        case .back: type = down ? .otherMouseDown : .otherMouseUp; num = 3
        default: type = down ? .otherMouseDown : .otherMouseUp; num = 4
        }

        guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: cursor(), mouseButton: CGMouseButton(rawValue: UInt32(num)) ?? .center) else { return }
        e.setIntegerValueField(.mouseEventButtonNumber, value: num)
        e.setIntegerValueField(.mouseEventClickState, value: 1)
        e.flags = f
        e.post(tap: .cghidEventTap)
    }

    private static func wheel(_ n: Int32) {
        guard let e = CGEvent(scrollWheelEvent2Source: src, units: .line, wheelCount: 1, wheel1: n, wheel2: 0, wheel3: 0) else { return }
        e.post(tap: .cghidEventTap)
    }

    // stick mouse mode. dragged while a bound button is held, games read the deltas
    static func move(_ dx: Int, _ dy: Int) {
        if dx == 0 && dy == 0 { return }

        gate.lock()
        let held = buttons
        let f = flags()
        gate.unlock()

        let at = cursor()
        let to = onScreen(CGPoint(x: at.x + CGFloat(dx), y: at.y + CGFloat(dy)))

        let type: CGEventType
        let btn: CGMouseButton
        if held.contains(.left) {
            type = .leftMouseDragged; btn = .left
        } else if held.contains(.right) {
            type = .rightMouseDragged; btn = .right
        } else if held.contains(.middle) || held.contains(.back) || held.contains(.forward) {
            type = .otherMouseDragged; btn = .center
        } else {
            type = .mouseMoved; btn = .left
        }

        guard let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: to, mouseButton: btn) else { return }
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
        e.flags = f
        e.post(tap: .cghidEventTap)
    }

    // keep it inside the box all the screens make
    private static func onScreen(_ p: CGPoint) -> CGPoint {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var n: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &n) == .success, n > 0 else { return p }

        var box = CGDisplayBounds(ids[0])
        for i in 1..<Int(n) { box = box.union(CGDisplayBounds(ids[i])) }
        return CGPoint(x: min(max(p.x, box.minX), box.maxX - 1), y: min(max(p.y, box.minY), box.maxY - 1))
    }
}

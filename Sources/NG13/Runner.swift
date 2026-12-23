import Foundation

// something a G key started that has to be stopped later: a held key, a repeat, a macro
protocol Active: AnyObject {
    func stop()
}

// plain held keystroke or mouse button, stopping lets go of it
final class HeldKey: Active {
    private let b: KeyBinding

    init(_ b: KeyBinding) { self.b = b }

    func stop() { Output.send(b, false) }
}

// a repeat or a macro, on its own thread so waits dont hold up the next report
final class Runner: Active {
    private let cond = NSCondition()
    private var cancelled = false
    private var finished = false

    private init(_ name: String, _ body: @escaping (Runner) -> Void) {
        let t = Thread { [self] in
            body(self)
            cond.lock()
            finished = true
            cond.unlock()
        }
        t.name = name
        t.qualityOfService = .userInteractive
        t.start()
    }

    var done: Bool {
        cond.lock()
        defer { cond.unlock() }
        return finished
    }

    private var isCancelled: Bool {
        cond.lock()
        defer { cond.unlock() }
        return cancelled
    }

    func stop() {
        cond.lock()
        cancelled = true
        cond.broadcast()
        cond.unlock()
    }

    // true = cancelled, bail out
    private func wait(_ ms: Int) -> Bool {
        cond.lock()
        defer { cond.unlock() }
        if ms > 0 {
            let until = Date(timeIntervalSinceNow: Double(ms) / 1000)
            while !cancelled && cond.wait(until: until) {}
        }
        return cancelled
    }

    // tap now, tap again after the delay, then every rate ms till stopped
    static func repeating(_ b: KeyBinding) -> Runner {
        Runner("g13-repeat") { r in
            Output.send(b, true)
            Output.send(b, false)
            if r.wait(b.repeatDelay) { return }

            while true {
                Output.send(b, true)
                Output.send(b, false)
                if r.wait(b.repeatRate) { return }
            }
        }
    }

    // loop = keep going till stopped, otherwise once through
    static func macro(_ b: KeyBinding, loop: Bool) -> Runner {
        // a copy, so editing the binding mid-play cant pull a step out from under us
        let steps = b.macro
        let gap = b.loopGap

        return Runner("g13-macro") { r in
            // whatever the macro pressed and hasnt let go of yet. a cancel mid-macro
            // would leave shift stuck down otherwise
            var held: [[Keymap.Token]] = []
            defer {
                for h in held.reversed() { Output.keys(h, false) }
            }

            repeat {
                for s in steps {
                    if r.isCancelled { return }

                    switch s.kind {
                    case .wait:
                        if r.wait(s.ms) { return }

                    case .down:
                        let down = Keymap.parse(s.keys)
                        Output.keys(down, true)
                        held.append(down)

                    case .up:
                        let up = Keymap.parse(s.keys)
                        Output.keys(up, false)
                        held.removeAll { $0 == up }

                    case .tap:
                        let tap = Keymap.parse(s.keys)
                        Output.keys(tap, true)
                        Output.keys(tap, false)
                    }
                }

                // a loop with no waits in it would spin flat out
                if loop && r.wait(max(gap, 1)) { return }
            } while loop && !r.isCancelled
        }
    }
}

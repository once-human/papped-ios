import CoreHaptics
import SwiftUI

/// What things feel like. Each action has its own, shaped after the thing it looks like: paper is soft, film clicks, metal is sharp.
/// Nothing here makes a sound, and phones that can't do it simply don't.
@MainActor enum Feel {
    enum Kind: String, CaseIterable {
        /// A finger going down on something, and moving between choices.
        case press, tick
        /// A photo or sticker slapped onto paper, and pulled off again.
        case stick, peel
        /// The shutter, then the film winding on.
        case shutter
        /// The photo drawer landing open, and dropping shut.
        case open, shut
        /// Something leaving, and something arriving.
        case send, arrive
        /// Picked up by holding it.
        case lift
        /// It worked. It's gone. It can't.
        case done, gone, no
        /// Developing: a slow swell that ends in a clear click.
        case develop
        /// A focus lock: two light clicks close together.
        case focus
        /// A switch going over, and a sticker let go of over a photo.
        case snap, drop
        /// The end of a page, and something with weight in it bouncing twice.
        case edge, bounce
        /// Turning a print over, and drawing round something in grease pencil.
        case flip, scribble
        /// Another part of the app: a dial falling into its next stop. A page of an article going over.
        case tab, page
        /// The film winding on by itself, exactly as long as it takes on screen.
        case wind
        /// Paper coming apart, and the two halves landing.
        case tear
        /// The lights coming on.
        case light
        /// A print sliding out and lying still.
        case slide
        /// A printing press: three turns of the roller, and the sheet dropping into the tray.
        case print
        /// Two hearts, one after the other. Somebody is your friend now.
        case meet
        /// A flash going off: the whine, and the pop.
        case flash
        /// What it's called in Settings.
        var words: String {
            switch self {
            case .press: "Press";
            case .tick: "Next one";
            case .stick: "Stick";
            case .peel: "Peel";
            case .shutter: "Shutter";
            case .open: "Drawer open";
            case .shut: "Drawer shut"
            case .send: "Sent";
            case .arrive: "For you";
            case .lift: "Pick up";
            case .done: "It worked";
            case .gone: "Gone";
            case .no: "Can’t";
            case .develop: "Develop";
            case .focus: "Focus"
            case .snap: "Switch";
            case .drop: "Let go";
            case .edge: "The end";
            case .bounce: "Bounce";
            case .flip: "Turn over";
            case .scribble: "Pencil";
            case .tab: "Dial";
            case .page: "Page";
            case .wind: "Film";
            case .tear: "Tear";
            case .light: "Lights on";
            case .slide: "Slide";
            case .print: "Printing";
            case .meet: "New friend";
            case .flash: "Flash"
            }
        }
    }
    /// Set in Settings. One is how it was made, nothing is off.
    static var strength: Swift.Float = 1
    /// Whether pages have a grain to them as they go by.
    static var scrolling = true
    private static var engine: CHHapticEngine?
    private static let able = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private static var running = false

    /// Wakes the motor, so the first one isn't late.
    static func warm() {
        guard able, !running else { return }
        if engine == nil {
            engine = try? CHHapticEngine(); engine?.playsHapticsOnly = true; engine?.isAutoShutdownEnabled = true
            engine?.stoppedHandler = { _ in Task { @MainActor in running = false } }
            engine?.resetHandler = {
                Task { @MainActor in
                    running = false; warm()
                }
            }
        }
        running = (try? engine?.start()) != nil
    }
    private static func play(_ e: [CHHapticEvent], _ curves: [CHHapticParameterCurve] = []) {
        guard strength > 0.01 else { return }; warm();
        guard let engine, let p = try? CHHapticPattern(events: e, parameterCurves: curves) else { return }
        try? engine.makePlayer(with: p).start(atTime: CHHapticTimeImmediate)
    }
    /// One knock: when, how strong, and how sharp.
    private static func hit(_ t: Double, _ strong: Swift.Float, _ sharp: Swift.Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                .init(parameterID: .hapticIntensity, value: min(1, strong * strength)), .init(parameterID: .hapticSharpness, value: sharp),
            ],
            relativeTime: t)
    }
    private static func hum(_ t: Double, _ long: Double, _ strong: Swift.Float, _ sharp: Swift.Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                .init(parameterID: .hapticIntensity, value: min(1, strong * strength)), .init(parameterID: .hapticSharpness, value: sharp),
            ],
            relativeTime: t, duration: long)
    }
    private static func swell(_ p: [(Double, Swift.Float)]) -> CHHapticParameterCurve {
        CHHapticParameterCurve(
            parameterID: .hapticIntensityControl, controlPoints: p.map { .init(relativeTime: $0.0, value: $0.1) }, relativeTime: 0)
    }
    static func play(_ k: Kind) {
        guard able else { return }
        switch k {
        case .press: play([hit(0, 0.55, 0.45)])
        case .tick: play([hit(0, 0.6, 0.75)])
        case .stick: play([hit(0, 1, 0.22), hum(0.01, 0.07, 0.55, 0.1), hit(0.085, 0.45, 0.6)])
        case .peel: play([hum(0, 0.16, 0.6, 0.55), hit(0.17, 0.5, 0.8)], [swell([(0, 0.2), (0.15, 1)])])
        case .shutter:
            // Mirror up, mirror down. The film is on its own.
            play([hit(0, 1, 0.95), hit(0.055, 0.85, 0.35), hum(0.06, 0.05, 0.4, 0.2)])
        case .wind:
            // Quick at first, slowing the way a spring does, and home with a clunk.
            var e = [hum(0, 0.5, 0.22, 0.3)], t = 0.02
            for i in 0..<9 { e.append(hit(t, 0.62 - Swift.Float(i) * 0.03, 0.85)); t += 0.036 + Double(i) * 0.0065 }
            e.append(hit(0.585, 0.95, 0.25)); play(e, [swell([(0, 1), (0.5, 0.35)])])
        case .tab: play([hit(0, 0.35, 0.9), hum(0.01, 0.05, 0.3, 0.3), hit(0.062, 0.85, 0.5)], [swell([(0, 0.3), (0.06, 1)])])
        case .page: play([hum(0, 0.18, 0.42, 0.42), hit(0.2, 0.5, 0.2)], [swell([(0, 0.15), (0.12, 1), (0.18, 0.2)])])
        case .tear:
            // Fibres going one after another, unevenly, then two halves on the floor.
            let at = [0, 0.03, 0.075, 0.1, 0.15, 0.17, 0.21, 0.27, 0.29, 0.34, 0.37, 0.42]
            play(
                [hum(0, 0.45, 0.55, 0.75)] + at.enumerated().map { hit($1, [0.7, 0.45, 0.85, 0.5][$0 % 4], 0.9) }
                    + [hit(0.72, 0.5, 0.12), hit(0.84, 0.35, 0.1)], [swell([(0, 0.3), (0.3, 1), (0.45, 0.5)])])
        case .light: play([hit(0, 0.9, 0.8), hum(0.03, 0.5, 0.35, 0.05)], [swell([(0, 1), (0.03, 0.2), (0.25, 0.8), (0.53, 0)])])
        case .slide: play([hum(0, 0.2, 0.4, 0.25), hit(0.21, 0.55, 0.15)], [swell([(0, 1), (0.2, 0.15)])])
        case .print:
            play(
                (0..<3).flatMap { i -> [CHHapticEvent] in
                    let t = Double(i) * 0.24; return [hum(t, 0.17, 0.5, 0.2), hit(t + 0.17, 0.75, 0.35)]
                } + [hum(0.74, 0.3, 0.4, 0.1), hit(1.06, 1, 0.15), hit(1.15, 0.35, 0.3)],
                [swell([(0, 0.4), (0.17, 1), (0.24, 0.4), (0.41, 1), (0.48, 0.4), (0.65, 1), (0.8, 0.7), (1.04, 0.1)])])
        case .meet:
            play([
                hit(0, 0.6, 0.15), hit(0.13, 0.9, 0.1), hum(0.14, 0.1, 0.35, 0.05), hit(0.52, 0.7, 0.15), hit(0.65, 1, 0.1),
                hum(0.66, 0.16, 0.45, 0.05),
            ])
        case .flash:
            play(
                [hum(0, 0.14, 0.4, 0.9), hit(0.15, 1, 1), hum(0.16, 0.16, 0.35, 0.05)],
                [swell([(0, 0.05), (0.14, 1), (0.17, 0.7), (0.32, 0)])])
        case .open: play([hum(0, 0.1, 0.5, 0.15), hit(0.09, 1, 0.3), hit(0.17, 0.35, 0.5)], [swell([(0, 0.2), (0.09, 1)])])
        case .shut: play([hit(0, 0.75, 0.25), hit(0.07, 0.35, 0.2)])
        case .send: play([hum(0, 0.13, 0.7, 0.35), hit(0.14, 0.9, 0.7)], [swell([(0, 0.1), (0.13, 1)])])
        case .arrive: play([hit(0, 0.6, 0.35), hit(0.1, 0.9, 0.5)])
        case .lift: play([hum(0, 0.09, 0.5, 0.2), hit(0.085, 1, 0.45)], [swell([(0, 0.1), (0.085, 1)])])
        case .done: play([hit(0, 0.55, 0.4), hit(0.09, 0.75, 0.55), hit(0.2, 1, 0.75)])
        case .gone: play([hit(0, 0.9, 0.5), hum(0.02, 0.2, 0.6, 0.12)], [swell([(0, 1), (0.22, 0)])])
        case .no: play([hit(0, 0.9, 0.3), hit(0.1, 0.9, 0.3), hit(0.2, 0.9, 0.3)])
        case .develop: play([hum(0, 0.62, 0.65, 0.12), hit(0.64, 1, 0.8)], [swell([(0, 0.05), (0.6, 1)])])
        case .focus: play([hit(0, 0.45, 0.9), hit(0.07, 0.7, 0.9)])
        case .snap: play([hit(0, 0.35, 0.5), hit(0.045, 0.95, 0.65)])
        case .drop:
            play(
                [hum(0, 0.05, 0.3, 0.1), hit(0.05, 1, 0.18), hum(0.055, 0.1, 0.5, 0.08), hit(0.17, 0.3, 0.4)],
                [swell([(0, 0.4), (0.05, 1), (0.16, 0.2)])])
        case .edge: play([hit(0, 0.6, 0.08), hum(0.01, 0.06, 0.25, 0.05)])
        case .bounce: play([hum(0, 0.2, 0.35, 0.2), hit(0.52, 0.85, 0.2), hit(0.9, 0.4, 0.2)], [swell([(0, 0.1), (0.2, 1)])])
        case .flip: play([hum(0, 0.34, 0.5, 0.3), hit(0.4, 0.35, 0.7), hit(0.62, 0.75, 0.25)], [swell([(0, 0.1), (0.2, 1), (0.34, 0)])])
        case .scribble:
            // Wax on glossy paper: it drags, skips, and stops where it started.
            guard Date.now.timeIntervalSince(drew) > 0.12 else { return }; drew = .now
            play(
                [hum(0, 0.26, 0.42, 0.6)]
                    + [0.03, 0.08, 0.12, 0.17, 0.22].enumerated().map { hit($1, [0.35, 0.2, 0.4, 0.25, 0.3][$0], 0.9) } + [
                        hit(0.28, 0.6, 0.4)
                    ], [swell([(0, 0.5), (0.13, 1), (0.26, 0.4)])])
        }
    }
    /// One of several things arriving in turn, each a little lighter than the one before.
    static func patter(_ i: Int) {
        if able { play([hit(0, max(0.25, 0.7 - Swift.Float(i) * 0.07), 0.55 + Swift.Float(min(i, 5)) * 0.06)]) }
    }

    /// Something that lasts as long as your finger does: paper being pulled, a print coming apart, a glass dragged over film.
    /// How hard and how rough it is follows the finger, and it fades by itself when the finger rests.
    @MainActor final class Drag {
        private var player: CHHapticAdvancedPatternPlayer?
        private var level: Swift.Float = 0, quiet: DispatchWorkItem?
        func move(_ hard: Double, rough: Double = 0.4) {
            guard Feel.able, Feel.strength > 0.01 else { return }
            if player == nil {
                Feel.warm()
                guard let e = Feel.engine,
                    let p = try? CHHapticPattern(
                        events: [
                            CHHapticEvent(
                                eventType: .hapticContinuous,
                                parameters: [
                                    .init(parameterID: .hapticIntensity, value: 1), .init(parameterID: .hapticSharpness, value: 0.5),
                                ],
                                relativeTime: 0, duration: 30)
                        ], parameters: [.init(parameterID: .hapticIntensityControl, value: 0, relativeTime: 0)])
                else { return }
                player = try? e.makeAdvancedPlayer(with: p); player?.loopEnabled = true; try? player?.start(atTime: CHHapticTimeImmediate)
            }
            set(Swift.Float(min(1, max(0, hard))) * 0.8, Swift.Float(min(1, max(0, rough))))
            // A finger that has stopped isn't rubbing anything.
            quiet?.cancel(); let w = DispatchWorkItem { [weak self] in self?.set(0, 0.5) }; quiet = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07, execute: w)
        }
        private func set(_ i: Swift.Float, _ s: Swift.Float) {
            level = i
            try? player?.sendParameters(
                [
                    .init(parameterID: .hapticIntensityControl, value: min(1, i * Feel.strength), relativeTime: 0),
                    .init(parameterID: .hapticSharpnessControl, value: s - 0.5, relativeTime: 0),
                ], atTime: CHHapticTimeImmediate)
        }
        func stop() { quiet?.cancel(); try? player?.stop(atTime: CHHapticTimeImmediate); player = nil }
        deinit { quiet?.cancel(); try? player?.stop(atTime: 0) }
    }
    private static var drew = Date.distantPast, passed = Date.distantPast
    /// Three, two, one. Each has as many knocks as it says, and they get harder.
    static func count(_ n: Int) {
        if able { play((0..<max(1, min(3, n))).map { hit(Double($0) * 0.085, 1 - Swift.Float(n - 1) * 0.2, 0.55) }) }
    }
    /// The grain of the paper, very faint.
    static func rub() { if able { play([hit(0, 0.2, 0.35)]) } }
    /// A photo coming into view. Never two at once, so a fast scroll doesn't rattle.
    static func passing() {
        guard able, scrolling, Date.now.timeIntervalSince(passed) > 0.35 else { return }; passed = .now;
        play([hum(0, 0.05, 0.3, 0.1), hit(0.05, 0.45, 0.3)])
    }
    /// A click as a hole in the film goes by. The further you've pulled, the firmer it is.
    static func notch(_ how: Double) { if able { let s = Swift.Float(min(1, max(0, how))); play([hit(0, 0.3 + 0.5 * s, 0.85 - 0.4 * s)]) } }
}
extension View {
    /// Plays it whenever this changes.
    func feel<V: Equatable>(_ k: Feel.Kind, _ v: V) -> some View { onChange(of: v) { _, _ in Feel.play(k) } }
    /// Plays one when it becomes true, and another, or nothing, when it stops being.
    func feel(_ v: Bool, on: Feel.Kind, off: Feel.Kind? = nil) -> some View {
        onChange(of: v) { _, n in if n { Feel.play(on) } else if let off { Feel.play(off) } }
    }
}

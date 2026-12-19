import Foundation
import Observation

/// How long the pointer has been still, as far as the face cares.
enum FaceRest: Equatable {
    case awake, resting, asleep

    /// Without pointer movement for this long, the eyes look around by themselves.
    static let restsAfter: TimeInterval = 3
    /// Without pointer movement for this long, the closed face dozes off.
    static let sleepsAfter: TimeInterval = 60

    init(idleFor seconds: TimeInterval) {
        if seconds >= Self.sleepsAfter {
            self = .asleep
        } else if seconds >= Self.restsAfter {
            self = .resting
        } else {
            self = .awake
        }
    }
}

/// What one face does by itself: blinking, glancing around and dozing off.
///
/// The eye layers observe it directly (see `GazeView`), so a blink or a glance never lays out
/// the face. Only `rest` is meant for a SwiftUI body.
@MainActor
@Observable
final class FaceLife {
    private(set) var rest = FaceRest.awake
    /// Counts blinks; both eyes blink once each time it changes.
    private(set) var blinks = 0
    private(set) var glance: CGSize = .zero

    /// Where the eyes look while the pointer rests; nil while they follow it.
    var ownLook: CGSize? { rest == .awake ? nil : glance }

    /// The expression on the face, which decides whether it blinks and glances.
    @ObservationIgnored var mood = FaceMood.neutral

    @ObservationIgnored private let clock: () -> TimeInterval
    @ObservationIgnored private var lastMove: TimeInterval
    @ObservationIgnored private weak var model: NotchViewModel?
    /// Goes up when a run starts and ends, so a pointer observation left over from an earlier run stops.
    @ObservationIgnored private var runs = 0

    init(clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.clock = clock
        lastMove = clock()
    }

    /// Restarts the idle clock and looks ahead again.
    func pointerMoved() {
        lastMove = clock()
        if rest != .awake { rest = .awake }
        if glance != .zero { glance = .zero }
    }

    func updateRest() {
        let rest = FaceRest(idleFor: clock() - lastMove)
        if rest != self.rest { self.rest = rest }
    }

    /// Lives until the task is cancelled: blinks every few seconds and, while the pointer rests,
    /// glances around.
    func run(following model: NotchViewModel) async {
        runs += 1
        let run = runs
        // Unless a newer run has taken over: a cancelled one may end after the next has begun.
        defer { if runs == run { runs += 1 } }
        self.model = model
        followPointer(run: run)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 2.5...5)))
            guard !Task.isCancelled else { return }
            updateRest()
            if ![.sleepy, .tired, .wink, .upset].contains(mood) {
                await blink()
                if Int.random(in: 0..<4) == 0 { await blink() }
            }
            if mood == .neutral, rest != .awake {
                glance = Bool.random()
                    ? .zero
                    : CGSize(width: CGFloat.random(in: -2...2), height: CGFloat.random(in: -1...1))
            }
        }
    }

    private func blink() async {
        blinks += 1
        try? await Task.sleep(for: .milliseconds(300))
    }

    /// Hears about the next pointer move, and again after each one (observation reports one only).
    private func followPointer(run: Int) {
        withObservationTracking {
            _ = model?.pointerSecond
        } onChange: { [weak self] in
            // Called before the new value is set.
            DispatchQueue.main.async {
                guard let self, run == self.runs else { return }
                self.followPointer(run: run)
                self.pointerMoved()
            }
        }
    }
}

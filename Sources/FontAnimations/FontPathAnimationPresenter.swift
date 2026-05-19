//
//  FontPathAnimationPresenter.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import Combine
import Foundation

// MARK: - FontPathAnimationPresenter

/// Owns the animation state for an animated glyph line and translates a
/// boolean visibility intent into a smoothly running progress curve.
///
/// The presenter is a pure state machine. It exposes:
/// * ``setVisible(_:now:)``   — intent forwarded from the View.
/// * ``progress(at:)``        — derives the global 0…1 progress for a moment
///                              in time without mutating state.
/// * ``settle(at:)``          — collapses the phase when an animation has
///                              completed by the supplied moment.
///
/// Holding the timing model on the presenter rather than inside the View
/// keeps the View renderer pure and the state machine testable.
@MainActor
public final class FontPathAnimationPresenter: ObservableObject {

    // MARK: - Phase

    /// Discrete animation phases.
    ///
    /// `.hidden` and `.visible` are stable resting states. `.introducing`
    /// and `.dismissing` advance progress between them.
    public enum Phase: Equatable, Sendable {
        case hidden
        case introducing
        case visible
        case dismissing
    }

    // MARK: - State

    /// Snapshot of presenter state.
    ///
    /// Stored explicitly so callers can persist or replay state and so tests
    /// can assert against a single value.
    public struct State: Equatable, Sendable {

        public var phase:         Phase
        public var startTime:     Date?
        public var startProgress: Double

        /// Creates a state value.
        public init(
            phase:         Phase  = .hidden,
            startTime:     Date?  = nil,
            startProgress: Double = 0
        ) {
            self.phase         = phase
            self.startTime     = startTime
            self.startProgress = startProgress
        }
    }

    // MARK: - Published

    @Published public private(set) var state: State

    // MARK: - Stored

    public let style:      FontPathAnimationStyle
    public let glyphCount: Int

    // MARK: - Init

    /// Creates a presenter for an animation of `glyphCount` glyphs.
    ///
    /// - Parameters:
    ///   - style:           Style describing effect and timing.
    ///   - glyphCount:      Number of glyphs being animated. Drives total span.
    ///   - initiallyVisible: When `true`, starts at the `.visible` resting phase.
    /// - Precondition: `glyphCount >= 0`.
    public init(
        style:            FontPathAnimationStyle,
        glyphCount:       Int,
        initiallyVisible: Bool = false
    ) {
        precondition(glyphCount >= 0, "FontPathAnimationPresenter requires glyphCount >= 0")
        self.style      = style
        self.glyphCount = glyphCount
        self.state      = State(
            phase:         initiallyVisible ? .visible : .hidden,
            startTime:     nil,
            startProgress: initiallyVisible ? 1 : 0
        )
    }

    // MARK: - Derived

    /// Total wall-clock duration to animate from one resting phase to the
    /// other under the current style and glyph count, in seconds.
    public var totalDuration: TimeInterval {
        style.totalDuration(glyphCount: glyphCount)
    }

    // MARK: - Intent

    /// Forwards a visibility intent. Triggers an introducing or dismissing
    /// transition if the request differs from the current phase.
    ///
    /// Calling repeatedly with the same intent is a no-op. Calling with the
    /// opposite of an in-flight transition reverses smoothly from the
    /// current progress rather than snapping.
    ///
    /// - Parameters:
    ///   - visible: Desired terminal phase. `true` → `.visible`, `false` → `.hidden`.
    ///   - now:     Current moment, used to anchor the new transition.
    public func setVisible(_ visible: Bool, now: Date = Date()) {
        let current = progress(at: now)
        switch (visible, state.phase) {
        case (true,  .hidden),
             (true,  .dismissing):
            state = State(phase: .introducing, startTime: now, startProgress: current)
        case (false, .visible),
             (false, .introducing):
            state = State(phase: .dismissing, startTime: now, startProgress: current)
        case (true,  .visible),
             (true,  .introducing),
             (false, .hidden),
             (false, .dismissing):
            return
        }
    }

    // MARK: - Derivations

    /// Computes the global 0…1 progress at the supplied moment.
    ///
    /// Pure — does not mutate ``state``. Safe to call every frame from a
    /// SwiftUI `TimelineView` body without provoking layout cycles.
    ///
    /// - Parameter now: Moment to evaluate.
    /// - Returns: Progress clamped to `0…1`.
    public func progress(at now: Date) -> Double {
        guard let start = state.startTime else {
            switch state.phase {
            case .hidden, .dismissing:     return 0
            case .visible, .introducing:   return 1
            }
        }
        let elapsed = now.timeIntervalSince(start) / max(totalDuration, .ulpOfOne)
        switch state.phase {
        case .introducing: return clamp(state.startProgress + elapsed)
        case .dismissing:  return clamp(state.startProgress - elapsed)
        case .hidden:      return 0
        case .visible:     return 1
        }
    }

    /// Collapses the phase to its terminal resting state when the running
    /// transition has reached its target by `now`.
    ///
    /// - Parameter now: Moment to evaluate.
    public func settle(at now: Date) {
        let current = progress(at: now)
        switch state.phase {
        case .introducing where current >= 1:
            state = State(phase: .visible, startTime: nil, startProgress: 1)
        case .dismissing  where current <= 0:
            state = State(phase: .hidden,  startTime: nil, startProgress: 0)
        default:
            return
        }
    }

    // MARK: - Helpers

    /// Clamps a value to the closed interval `0…1`.
    ///
    /// - Parameter value: Value to clamp.
    /// - Returns: `value` constrained to `0…1`.
    private func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

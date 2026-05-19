//
//  FontPathAnimationPresenterTests.swift
//  Font AnimationsTests
//
//  Created by Tom Bastable on 19/05/2026.
//

import XCTest

@testable import FontAnimations

// MARK: - FontPathAnimationPresenterTests

/// Exercises the visibility-driven state machine without touching SwiftUI.
@MainActor
final class FontPathAnimationPresenterTests: XCTestCase {

    // MARK: - Fixtures

    private let style: FontPathAnimationStyle = .draw(duration: 1.0, stagger: 0.0)

    /// Returns a fresh presenter initially in the hidden phase.
    private func makePresenter(glyphCount: Int = 5) -> FontPathAnimationPresenter {
        FontPathAnimationPresenter(style: style, glyphCount: glyphCount, initiallyVisible: false)
    }

    // MARK: - Initial state

    /// A freshly constructed presenter rests in the hidden phase with zero
    /// progress.
    func test_initialState_isHiddenWithZeroProgress() {
        let presenter = makePresenter()
        XCTAssertEqual(presenter.state.phase,                        .hidden)
        XCTAssertEqual(presenter.progress(at: Date()),               0, accuracy: 0.0001)
        XCTAssertEqual(presenter.totalDuration,                      1.0, accuracy: 0.0001)
    }

    /// A presenter constructed as initially visible reports a stable progress
    /// of 1 regardless of the moment queried.
    func test_initiallyVisible_reportsFullProgress() {
        let presenter = FontPathAnimationPresenter(
            style:            style,
            glyphCount:       3,
            initiallyVisible: true
        )
        XCTAssertEqual(presenter.state.phase,                  .visible)
        XCTAssertEqual(presenter.progress(at: Date()),         1, accuracy: 0.0001)
    }

    // MARK: - Transitions

    /// setVisible(true) from .hidden enters the introducing phase and starts
    /// timing from zero progress.
    func test_setVisibleTrue_fromHidden_entersIntroducingPhase() {
        let presenter = makePresenter()
        let now       = Date()
        presenter.setVisible(true, now: now)
        XCTAssertEqual(presenter.state.phase,                  .introducing)
        XCTAssertEqual(presenter.state.startProgress,          0, accuracy: 0.0001)
        XCTAssertEqual(presenter.progress(at: now),            0, accuracy: 0.0001)
    }

    /// Progress increases linearly across the total duration while
    /// introducing.
    func test_progressDuringIntroduction_advancesLinearly() {
        let presenter = makePresenter()
        let start     = Date()
        presenter.setVisible(true, now: start)
        let halfway   = start.addingTimeInterval(presenter.totalDuration / 2)
        XCTAssertEqual(presenter.progress(at: halfway), 0.5, accuracy: 0.01)
    }

    /// Progress saturates at 1 once the total duration has elapsed.
    func test_progressAfterDuration_saturatesAtOne() {
        let presenter = makePresenter()
        let start     = Date()
        presenter.setVisible(true, now: start)
        let later     = start.addingTimeInterval(presenter.totalDuration * 2)
        XCTAssertEqual(presenter.progress(at: later), 1, accuracy: 0.0001)
    }

    /// settle() collapses the phase to .visible once introduction finishes.
    func test_settle_introducingComplete_transitionsToVisible() {
        let presenter = makePresenter()
        let start     = Date()
        presenter.setVisible(true, now: start)
        presenter.settle(at: start.addingTimeInterval(presenter.totalDuration + 0.5))
        XCTAssertEqual(presenter.state.phase,         .visible)
        XCTAssertNil(presenter.state.startTime)
    }

    /// setVisible(false) from .visible enters the dismissing phase preserving
    /// the prior full progress as the new start.
    func test_setVisibleFalse_fromVisible_entersDismissingPhase() {
        let presenter = FontPathAnimationPresenter(
            style:            style,
            glyphCount:       3,
            initiallyVisible: true
        )
        let now = Date()
        presenter.setVisible(false, now: now)
        XCTAssertEqual(presenter.state.phase,          .dismissing)
        XCTAssertEqual(presenter.state.startProgress,  1, accuracy: 0.0001)
        XCTAssertEqual(presenter.progress(at: now),    1, accuracy: 0.0001)
    }

    /// Reversing direction mid-animation re-anchors timing without snapping
    /// progress.
    func test_reverseMidAnimation_preservesProgress() {
        let presenter = makePresenter()
        let start     = Date()
        presenter.setVisible(true, now: start)
        let halfway   = start.addingTimeInterval(presenter.totalDuration / 2)
        let midPoint  = presenter.progress(at: halfway)
        presenter.setVisible(false, now: halfway)
        XCTAssertEqual(presenter.state.phase,           .dismissing)
        XCTAssertEqual(presenter.progress(at: halfway), midPoint, accuracy: 0.001)
    }

    /// Repeating the same visibility intent is a no-op.
    func test_setVisibleTrue_whileAlreadyVisible_doesNothing() {
        let presenter = FontPathAnimationPresenter(
            style:            style,
            glyphCount:       3,
            initiallyVisible: true
        )
        let before = presenter.state
        presenter.setVisible(true, now: Date())
        XCTAssertEqual(presenter.state, before)
    }

    // MARK: - Style totals

    /// Total duration adds the per-glyph window to the cumulative stagger
    /// span.
    func test_totalDuration_reflectsStaggerAndGlyphCount() {
        let staggered = FontPathAnimationStyle.draw(duration: 1.0, stagger: 0.1)
        let presenter = FontPathAnimationPresenter(
            style:            staggered,
            glyphCount:       6,
            initiallyVisible: false
        )
        XCTAssertEqual(presenter.totalDuration, 1.0 + 0.1 * 5, accuracy: 0.0001)
    }
}

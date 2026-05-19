//
//  FontPathAnimationStyle.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreGraphics
import Foundation

// MARK: - FontPathAnimationStyle

/// Describes how a glyph path animates between hidden and fully drawn states.
///
/// A style bundles a visual ``Effect`` with the timing parameters that drive
/// the per-glyph local progress. Construct values with the static factory
/// methods rather than the memberwise initialiser so that future cases can
/// be added without breaking call sites.
///
/// - Note: Durations are expressed in seconds. ``stagger`` is the offset
///         between consecutive glyphs; the total animation span is
///         `duration + stagger * (glyphCount - 1)`.
public struct FontPathAnimationStyle: Equatable, Sendable {

    // MARK: - Effect

    /// The path-level treatment applied to each glyph.
    ///
    /// Effects manipulate the glyph outline itself — they trim it, clip it,
    /// scatter it, or stage stroke-then-fill passes. They do not animate the
    /// hosting `View`.
    public enum Effect: Equatable, Sendable {

        /// Reveals the *filled* glyph progressively along its outline, as if
        /// a wide-tipped pen were tracing the contour.
        ///
        /// The trimmed outline is converted into a stroked area and used as a
        /// clip mask for the glyph fill. The result is the whole letter being
        /// drawn in — inner counters (the bowl of `A`, the eye of `e`) stay
        /// hollow because the fill itself respects them, while no spurious
        /// outline stroke is ever rendered.
        ///
        /// - Parameter penWidth: Diameter in points of the pen tip used to
        ///   sweep the fill into view. `nil` derives a width proportional to
        ///   the rendered font's ascent so the reveal looks right at any size.
        ///   Larger pens reveal the glyph faster; smaller pens feel more
        ///   like a literal pen following the contour.
        case draw(penWidth: CGFloat?)

        /// Scatters each glyph along a deterministic offset that decays as
        /// progress approaches 1. `scatter` is the maximum displacement in
        /// points.
        case dissolve(scatter: CGFloat)

        /// Clips each glyph to a rectangle that grows from the descender
        /// upward, producing a "filling up" reveal.
        case unfurl

        /// Strokes the outline in the first half of progress, then fades the
        /// fill in across the second half.
        case strokeToFill

        /// Scales each glyph from zero with a critically-damped spring,
        /// fading opacity in across the same span.
        case spring

        /// Rotates each glyph about its own vertical axis. At local progress
        /// 0 the glyph is edge-on and invisible; at 1 it faces the camera.
        /// The rotation pivots around the glyph centre — neighbouring glyphs
        /// are unaffected.
        case rotateY

        /// Slams each glyph down into place via a centre-pivoted scale that
        /// collapses from oversized to resting size with a back-out
        /// overshoot. No shader effects — the glyphs simply fall into shape.
        case foldIn

        /// Reveals the text as the residual disturbance of a stone dropped
        /// into a pond: glyph pixels start displaced by a strong radial
        /// ripple while their opacity is low, then the wave dissipates and
        /// opacity rises until the text resolves into its final form. The
        /// dismiss direction plays the same animation in reverse.
        case pondRipple
    }

    // MARK: - Stored

    public let effect:   Effect
    public let duration: TimeInterval
    public let stagger:  TimeInterval

    // MARK: - Init

    /// Creates a style with the given effect and timing.
    ///
    /// - Parameters:
    ///   - effect:   The path-level treatment to apply to each glyph.
    ///   - duration: Per-glyph animation length in seconds. Must be > 0.
    ///   - stagger:  Offset between consecutive glyphs in seconds. Must be ≥ 0.
    /// - Precondition: `duration > 0` and `stagger >= 0`.
    public init(
        effect:   Effect,
        duration: TimeInterval,
        stagger:  TimeInterval
    ) {
        precondition(duration > 0,  "FontPathAnimationStyle requires duration > 0")
        precondition(stagger  >= 0, "FontPathAnimationStyle requires stagger >= 0")
        self.effect   = effect
        self.duration = duration
        self.stagger  = stagger
    }

    // MARK: - Factories

    /// Returns the flagship handwriting-style filled-reveal animation.
    ///
    /// The trimmed outline of each glyph is used as a clip mask, sweeping the
    /// filled letter into view in the natural drawing order. Inner counters
    /// stay hollow; no outline stroke is rendered. The cubic ease-out trim
    /// makes the pen start deliberately and ease through its finish.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph reveal duration. Defaults to 1.1 s.
    ///   - stagger:  Offset between consecutive glyphs. Defaults to 0.08 s.
    ///   - penWidth: Diameter in points of the pen tip. `nil` derives a width
    ///               proportional to the rendered font's ascent.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func draw(
        duration: TimeInterval = 1.1,
        stagger:  TimeInterval = 0.08,
        penWidth: CGFloat?     = nil
    ) -> Self {
        .init(effect: .draw(penWidth: penWidth), duration: duration, stagger: stagger)
    }

    /// Returns a scattered-glyphs dissolve animation.
    ///
    /// Glyphs translate from a deterministic offset back to their final
    /// position while opacity fades in. The animation never changes the
    /// hosting view's frame, so the surrounding layout stays put — glyphs
    /// that travel beyond the canvas edge simply clip there.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph dissolve duration. Defaults to 0.9 s.
    ///   - scatter:  Maximum displacement in points. Defaults to 24.
    ///   - stagger:  Offset between consecutive glyphs. Defaults to 0.03 s.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func dissolve(
        duration: TimeInterval = 0.9,
        scatter:  CGFloat      = 24,
        stagger:  TimeInterval = 0.03
    ) -> Self {
        .init(effect: .dissolve(scatter: scatter), duration: duration, stagger: stagger)
    }

    /// Returns an upward unfurl animation that clips the glyph from baseline.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph unfurl duration. Defaults to 1.0 s.
    ///   - stagger:  Offset between consecutive glyphs. Defaults to 0.05 s.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func unfurl(
        duration: TimeInterval = 1.0,
        stagger:  TimeInterval = 0.05
    ) -> Self {
        .init(effect: .unfurl, duration: duration, stagger: stagger)
    }

    /// Returns a stroke-then-fill animation.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph total duration covering both phases. Defaults to 1.3 s.
    ///   - stagger:  Offset between consecutive glyphs. Defaults to 0.05 s.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func strokeToFill(
        duration: TimeInterval = 1.3,
        stagger:  TimeInterval = 0.05
    ) -> Self {
        .init(effect: .strokeToFill, duration: duration, stagger: stagger)
    }

    /// Returns a per-glyph spring-scale animation.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph spring duration. Defaults to 0.9 s.
    ///   - stagger:  Offset between consecutive glyphs. Defaults to 0.04 s.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func spring(
        duration: TimeInterval = 0.9,
        stagger:  TimeInterval = 0.04
    ) -> Self {
        .init(effect: .spring, duration: duration, stagger: stagger)
    }

    /// Returns a per-glyph in-place vertical-axis rotation.
    ///
    /// Each glyph rotates around its own centre. Edge-on (90°) reads as
    /// fully animated out; head-on (0°) reads as fully animated in. The
    /// rotation is simulated with an X-axis scale of `cos(angle)` plus a
    /// matching opacity fade — the glyph appears to flip without the
    /// hosting view itself rotating.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph rotation duration. Defaults to 0.8 s.
    ///   - stagger:  Offset between consecutive glyphs. Defaults to 0.08 s.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func rotateY(
        duration: TimeInterval = 0.8,
        stagger:  TimeInterval = 0.08
    ) -> Self {
        .init(effect: .rotateY, duration: duration, stagger: stagger)
    }

    /// Returns a centre-pivoted scale slam animation.
    ///
    /// Each glyph appears oversized and collapses to its resting size with
    /// a back-out overshoot, pivoted on its own bounding-box centre. No
    /// shader effects are involved — the glyph fill uses the caller's
    /// colour throughout.
    ///
    /// - Parameters:
    ///   - duration: Per-glyph slam duration. Defaults to 0.5 s.
    ///   - stagger:  Offset between consecutive glyph slams. Defaults to 0.06 s.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func foldIn(
        duration: TimeInterval = 0.5,
        stagger:  TimeInterval = 0.06
    ) -> Self {
        .init(effect: .foldIn, duration: duration, stagger: stagger)
    }

    /// Returns a "stone-into-pond" ripple-emerge animation.
    ///
    /// The text appears via a fade-in whose pixels are warped by a radial
    /// ripple emanating from the line's centre. Wave amplitude is at its
    /// peak at the start of the intro and decays linearly to zero as
    /// progress reaches 1, so the text appears to resolve out of the
    /// settling disturbance. The dismiss direction plays the same curve in
    /// reverse — the text dissolves into a ripple and disappears.
    ///
    /// - Parameters:
    ///   - duration: Total intro/dismiss duration. Defaults to 1.4 s.
    ///   - stagger:  Offset between consecutive glyph fades. Defaults to 0 —
    ///               every glyph fades in lock-step so the ripple reads as a
    ///               single event.
    /// - Returns: A configured ``FontPathAnimationStyle``.
    public static func pondRipple(
        duration: TimeInterval = 1.4,
        stagger:  TimeInterval = 0.0
    ) -> Self {
        .init(effect: .pondRipple, duration: duration, stagger: stagger)
    }

    // MARK: - Derived

    /// Trailing time appended after every glyph has finished its per-glyph
    /// animation, in seconds.
    ///
    /// No current effect uses a trailing phase, so this always returns 0.
    /// The property is retained to keep ``totalDuration(glyphCount:)`` and
    /// the model's ``FontPathAnimationModel/tailProgress(global:count:stagger:duration:tail:)``
    /// helper composable for future effects that might want one.
    public var tailDuration: TimeInterval { 0 }

    /// The total wall-clock span needed to animate a string of `glyphCount`
    /// glyphs using this style, in seconds.
    ///
    /// Includes the per-glyph window, the cumulative stagger, and any
    /// effect-specific trailing time.
    ///
    /// - Parameter glyphCount: Number of glyphs in the laid-out string.
    /// - Returns: `duration + stagger * max(glyphCount - 1, 0) + tailDuration`.
    public func totalDuration(glyphCount: Int) -> TimeInterval {
        let staggered = stagger * Double(max(glyphCount - 1, 0))
        return duration + staggered + tailDuration
    }

    /// The per-glyph wall-clock span — duration plus stagger between glyphs,
    /// without the trailing tail.
    ///
    /// Useful for renderers that need to know when the "intro" portion has
    /// finished and a tail phase begins.
    ///
    /// - Parameter glyphCount: Number of glyphs in the laid-out string.
    /// - Returns: `duration + stagger * max(glyphCount - 1, 0)`.
    public func bodyDuration(glyphCount: Int) -> TimeInterval {
        let staggered = stagger * Double(max(glyphCount - 1, 0))
        return duration + staggered
    }
}

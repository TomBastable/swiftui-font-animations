//
//  FontPathAnimationRenderer.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreGraphics
import Foundation
import SwiftUI

// MARK: - FontPathAnimationRenderer

/// Pure rendering helper that draws a ``GlyphLine`` into a SwiftUI
/// ``GraphicsContext`` under a given style and progress.
///
/// The renderer holds no state. The View owns the timeline; the presenter
/// owns the state; the renderer translates state into pixels. This split
/// keeps the renderer trivially testable through `GraphicsContext` and lets
/// the View body remain a pure function of state.
public enum FontPathAnimationRenderer {

    // MARK: - Public API

    /// Draws every glyph of the supplied line into `context` at the given
    /// global progress.
    ///
    /// The renderer flips the Y axis so that CoreText's y-up glyph outlines
    /// read correctly in SwiftUI's y-down space, places the baseline at the
    /// font's ascent below the top edge, and walks each glyph applying a
    /// per-effect treatment based on its local progress.
    ///
    /// - Parameters:
    ///   - context:  Mutable graphics context to draw into.
    ///   - size:     Pixel size of the canvas.
    ///   - line:     Glyph records and line metrics to render.
    ///   - style:    Animation style controlling effect and timing.
    ///   - progress: Global progress in `0…1`.
    ///   - color:    Glyph colour for fills and strokes.
    ///   - leading:  Horizontal padding from the canvas leading edge.
    public static func draw(
        into context: inout GraphicsContext,
        size:         CGSize,
        line:         GlyphLine,
        style:        FontPathAnimationStyle,
        progress:     Double,
        color:        Color,
        leading:      CGFloat = 0
    ) {
        guard !line.records.isEmpty else { return }
        let padding:   CGFloat = canvasPadding(for: style)
        let baselineY: CGFloat = line.metrics.ascent + padding
        context.translateBy(x: leading + padding, y: baselineY)
        context.scaleBy(x: 1, y: -1)

        let count    = line.records.count
        let duration = style.duration
        let stagger  = style.stagger
        let tail     = style.tailDuration
        let ascent   = line.metrics.ascent
        for record in line.records {
            let local = FontPathAnimationModel.localProgress(
                global:   progress,
                index:    record.index,
                count:    count,
                stagger:  stagger,
                duration: duration,
                tail:     tail
            )
            var glyphContext = context
            glyphContext.translateBy(x: record.origin.x, y: record.origin.y)
            apply(
                effect:  style.effect,
                in:      &glyphContext,
                record:  record,
                local:   local,
                color:   color,
                ascent:  ascent
            )
        }
    }

    // MARK: - Layout helpers

    /// Slack added on every side of the natural text bounds.
    ///
    /// Held constant across every style so that switching effects, or
    /// applying different styles within the same layout, never reflows the
    /// hosting view.
    private static let defaultCanvasPadding: CGFloat = 4

    /// Returns the canvas slack to use for the given style.
    ///
    /// - Parameter style: Animation style being rendered.
    /// - Returns: Padding in points to add on every side of the text bounds.
    public static func canvasPadding(for style: FontPathAnimationStyle) -> CGFloat {
        _ = style
        return defaultCanvasPadding
    }

    /// Returns the canvas size that fits the glyph line plus the uniform
    /// slack on every side.
    ///
    /// The returned size depends only on the laid-out text — never on the
    /// style — so style changes never reflow the surrounding layout.
    ///
    /// - Parameters:
    ///   - line:  Laid-out glyph line.
    ///   - style: Animation style.
    /// - Returns: Recommended canvas size in points.
    public static func canvasSize(
        for line:  GlyphLine,
        style:     FontPathAnimationStyle
    ) -> CGSize {
        guard !line.records.isEmpty else { return .zero }
        let padding = canvasPadding(for: style)
        let width   = line.metrics.width      + padding * 2
        let height  = line.metrics.lineHeight + padding * 2
        return CGSize(width: width, height: height)
    }

    /// Dispatches to the per-effect drawing routine.
    ///
    /// - Parameters:
    ///   - effect:  Effect to apply.
    ///   - context: Mutable per-glyph graphics context positioned at the
    ///              glyph origin in CT y-up space.
    ///   - record:  Glyph record to render.
    ///   - local:   Per-glyph local progress in `0…1`.
    ///   - color:   Glyph colour.
    ///   - ascent:  Font ascent in points, used to derive proportional weights.
    private static func apply(
        effect:  FontPathAnimationStyle.Effect,
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color,
        ascent:  CGFloat
    ) {
        switch effect {
        case let .draw(penWidth):         drawReveal(in: &context, record: record, local: local, color: color,
                                                     penWidth: penWidth ?? defaultPenWidth(ascent: ascent))
        case let .dissolve(scatter):      drawDissolve(in: &context, record: record, local: local,
                                                        color: color, scatter: scatter)
        case .unfurl:                     drawUnfurl(in: &context, record: record, local: local, color: color)
        case .strokeToFill:               drawStrokeToFill(in: &context, record: record, local: local, color: color)
        case .spring:                     drawSpring(in: &context, record: record, local: local, color: color)
        case .rotateY:                    drawRotateY(in: &context, record: record, local: local, color: color)
        case .foldIn:                     drawFoldIn(in: &context, record: record, local: local,
                                                      color: color, ascent: ascent)
        case .pondRipple:                 drawPondRipple(in: &context, record: record, local: local, color: color)
        }
    }

    /// Returns the default pen-tip diameter for the flagship draw effect.
    ///
    /// Derived as a fraction of the rendered font's ascent. The chosen ratio
    /// covers the stem widths of typical Latin glyphs from regular through
    /// black weights while remaining narrow enough that the pen looks like a
    /// pen — small enough that the reveal traces the contour rather than
    /// flashing the whole glyph at once.
    ///
    /// - Parameter ascent: Font ascent in points.
    /// - Returns: Pen diameter in points, clamped to a minimum of 2.
    private static func defaultPenWidth(ascent: CGFloat) -> CGFloat {
        max(ascent * 0.22, 2)
    }

    // MARK: - Effects

    /// Reveals the filled glyph by clipping the fill to the stroked area of
    /// the glyph's trimmed outline.
    ///
    /// Pipeline per frame:
    /// 1. Trim the glyph outline to the eased local progress.
    /// 2. Convert the trimmed outline into a fat stroked area using a
    ///    rounded pen of `penWidth` diameter.
    /// 3. Use that stroked area as a clip mask.
    /// 4. Fill the original glyph path through the mask.
    ///
    /// The result is the *filled letter* being drawn in along the natural
    /// outline order. Inner counters stay hollow because the glyph fill
    /// respects them, and no outline stroke is ever rendered — there is no
    /// inner-bar artefact on letters like `A`, `e`, or `o`.
    ///
    /// The cubic ease-out trim gives the pen the cadence a hand uses: a
    /// deliberate start and a lingering finish.
    private static func drawReveal(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color,
        penWidth: CGFloat
    ) {
        guard local > 0 else { return }
        let eased     = easeInOutCubic(local)
        let trimmed   = record.path.trimmedPath(from: 0, to: CGFloat(eased))
        let pen       = StrokeStyle(lineWidth: penWidth, lineCap: .round, lineJoin: .round)
        let revealing = trimmed.strokedPath(pen)
        context.clip(to: revealing)
        context.fill(record.path, with: .color(color))
    }

    /// Translates the glyph along a deterministic scatter vector that decays
    /// to zero as `local` approaches 1, fading opacity in over the same span.
    private static func drawDissolve(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color,
        scatter: CGFloat
    ) {
        guard local > 0 else { return }
        let angle = scatterAngle(for: record.index)
        let decay = CGFloat(1 - local)
        let dx    = cos(angle) * scatter * decay
        let dy    = sin(angle) * scatter * decay
        context.translateBy(x: dx, y: dy)
        context.opacity = local
        context.fill(record.path, with: .color(color))
    }

    /// Clips the glyph to a rectangle whose height grows from descender
    /// upward as `local` advances, then fills the glyph through that clip.
    private static func drawUnfurl(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color
    ) {
        guard local > 0 else { return }
        let bounds     = record.bounds
        let clipHeight = bounds.height * CGFloat(local)
        let clipRect   = CGRect(
            x:      bounds.minX,
            y:      bounds.minY,
            width:  bounds.width,
            height: clipHeight
        )
        context.clip(to: Path(clipRect))
        context.fill(record.path, with: .color(color))
    }

    /// Strokes the trimmed outline for the first half of progress, then
    /// fades a fill in over the second half.
    private static func drawStrokeToFill(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color
    ) {
        guard local > 0 else { return }
        let strokeT = min(local * 2.0, 1.0)
        let fillT   = max(local * 2.0 - 1.0, 0.0)
        let trimmed = record.path.trimmedPath(from: 0, to: CGFloat(strokeT))
        let style   = StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
        context.stroke(trimmed, with: .color(color), style: style)
        if fillT > 0 {
            var fillContext = context
            fillContext.opacity = fillT
            fillContext.fill(record.path, with: .color(color))
        }
    }

    /// Scales the glyph from zero with a critically-damped spring response
    /// around the glyph's centre and fades opacity in.
    private static func drawSpring(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color
    ) {
        guard local > 0 else { return }
        let scale = CGFloat(springEase(local))
        let mid   = CGPoint(x: record.bounds.midX, y: record.bounds.midY)
        context.translateBy(x:  mid.x, y:  mid.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -mid.x, y: -mid.y)
        context.opacity = local
        context.fill(record.path, with: .color(color))
    }

    /// Rotates the glyph in place about its own vertical axis by reducing
    /// the horizontal scale to `cos(angle)`, where `angle` ranges from 90°
    /// (edge-on, fully hidden) at `local = 0` to 0° (facing) at `local = 1`.
    ///
    /// Pivots around the glyph centre so the rotation does not displace
    /// neighbouring glyphs. Opacity is matched to the X scale so the glyph
    /// fades cleanly as it turns edge-on.
    private static func drawRotateY(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color
    ) {
        guard local > 0 else { return }
        let angle  = (1 - local) * .pi / 2
        let scaleX = CGFloat(cos(angle))
        let mid    = CGPoint(x: record.bounds.midX, y: record.bounds.midY)
        context.translateBy(x:  mid.x, y: mid.y)
        context.scaleBy(x: scaleX, y: 1)
        context.translateBy(x: -mid.x, y: -mid.y)
        context.opacity = scaleX
        context.fill(record.path, with: .color(color))
    }

    /// Slams the glyph into place via a centre-pivoted scale animation that
    /// collapses from oversized to resting size with a back-out overshoot.
    ///
    /// At `local = 0` the glyph is rendered at ``foldInStartScale`` × its
    /// natural size, pivoted on its own bounding-box centre. The scale
    /// decays through ``easeOutBack(_:)`` toward 1.0, briefly dipping below
    /// 1.0 (a momentary squash on landing) before settling at resting size.
    /// Opacity ramps in quickly so the glyph is fully visible by the time
    /// the slam force registers.
    private static func drawFoldIn(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color,
        ascent:  CGFloat
    ) {
        guard local > 0 else { return }
        _ = ascent
        let scale = foldInScale(local: local)
        let mid   = CGPoint(x: record.bounds.midX, y: record.bounds.midY)
        context.translateBy(x:  mid.x, y:  mid.y)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -mid.x, y: -mid.y)
        context.opacity = min(local * 3.0, 1.0)
        context.fill(record.path, with: .color(color))
    }

    /// Returns the foldIn scale factor at the supplied per-glyph local progress.
    ///
    /// Maps `0 → 2.5 (oversized)` through to `1 → 1.0 (resting)` along an
    /// `easeOutBack` curve, so the scale brushes momentarily below the
    /// resting size (a tiny squash) before settling.
    ///
    /// - Parameter local: Per-glyph local progress in `0…1`.
    /// - Returns: Uniform scale factor to apply to the glyph path, pivoted
    ///            on the glyph centre.
    private static func foldInScale(local: Double) -> CGFloat {
        guard local > 0 else { return CGFloat(foldInStartScale) }
        guard local < 1 else { return 1 }
        let eased = easeOutBack(local)
        return CGFloat(foldInStartScale - eased * (foldInStartScale - 1))
    }

    /// Initial scale factor used by ``drawFoldIn(in:record:local:color:ascent:)``.
    ///
    /// Picked so the glyph reads as visibly oversized at the start of the
    /// slam — large enough to feel like it is punching toward the viewer
    /// without clipping awkwardly against the canvas frame at typical body
    /// sizes.
    private static let foldInStartScale: Double = 2.5

    /// Fades the glyph in at `sqrt(local)` opacity and fills it with the
    /// caller's colour.
    ///
    /// Pairs with the View-level ripple layer effect to produce the
    /// pondRipple animation: while opacity ramps in quickly, the layer
    /// shader displaces the still-faded pixels with a strong radial wave,
    /// then both the opacity finishes and the wave dies out as `local`
    /// approaches 1.
    private static func drawPondRipple(
        in       context: inout GraphicsContext,
        record:  GlyphRecord,
        local:   Double,
        color:   Color
    ) {
        guard local > 0 else { return }
        context.opacity = sqrt(local)
        context.fill(record.path, with: .color(color))
    }

    // MARK: - Easing

    /// A cubic ease-in-out curve.
    ///
    /// Produces the cadence a hand actually uses when writing: a deliberate
    /// start, a quicker middle, a settled finish.
    ///
    /// - Parameter t: Normalised time in `0…1`.
    /// - Returns: Eased value, equal to 0 at `t=0` and 1 at `t=1`.
    private static func easeInOutCubic(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        if t < 0.5 {
            return 4 * t * t * t
        }
        let shifted = 2 * t - 2
        return 0.5 * shifted * shifted * shifted + 1
    }

    /// A back-out cubic ease that overshoots its target once before settling.
    ///
    /// Produces the cadence of a physical slam — fast approach, brief
    /// overshoot at the resting position, settle.
    ///
    /// - Parameter t: Normalised time in `0…1`.
    /// - Returns: Eased value, equal to 0 at `t=0` and 1 at `t=1`, exceeding 1
    ///   transiently between roughly `t=0.6` and `t=0.95`.
    private static func easeOutBack(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        let overshootStrength = 1.70158
        let shifted = t - 1
        let cube    = shifted * shifted * shifted
        let square  = shifted * shifted
        return 1 + (overshootStrength + 1) * cube + overshootStrength * square
    }

    /// A critically-damped spring ease that overshoots once and settles at 1.
    ///
    /// - Parameter t: Normalised time in `0…1`.
    /// - Returns: Eased value, equal to 0 at `t=0` and 1 at `t=1`.
    private static func springEase(_ t: Double) -> Double {
        guard t > 0 else { return 0 }
        guard t < 1 else { return 1 }
        let omega = 9.0
        let zeta  = 0.35
        let alpha = zeta * omega
        let beta  = sqrt(max(omega * omega - alpha * alpha, 0))
        return 1 - exp(-alpha * t) * (cos(beta * t) + (alpha / beta) * sin(beta * t))
    }

    /// Returns a deterministic scatter angle for the glyph at `index`.
    ///
    /// Uses a hash-style sine combination so neighbouring glyphs scatter in
    /// different directions without needing a seeded RNG.
    ///
    /// - Parameter index: Zero-based glyph index.
    /// - Returns: Angle in radians.
    private static func scatterAngle(for index: Int) -> CGFloat {
        let seed = sin(Double(index) * 78.233 + 12.9898) * 43758.5453
        let frac = seed - floor(seed)
        return CGFloat(frac * .pi * 2)
    }
}

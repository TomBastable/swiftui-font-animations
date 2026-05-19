//
//  FontPathAnimationView.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreText
import SwiftUI
import UIKit

// MARK: - FontPathAnimationView

/// A SwiftUI view that draws a string by animating the glyph paths
/// themselves rather than animating the hosting view.
///
/// The view is a thin resolver — it picks the font and colour from the
/// caller's explicit parameters or, when unset, from the environment, and
/// delegates the actual rendering work to a private ``FontPathAnimationCore``.
/// Splitting the work in two keeps glyph extraction off the hot
/// ``TimelineView`` path while still letting the resolved font drive a fresh
/// ``StateObject`` when it changes.
@MainActor
public struct FontPathAnimationView: View {

    // MARK: - Environment

    @Environment(\.fontPathFont)  private var envFont:  UIFont?
    @Environment(\.fontPathColor) private var envColor: Color?

    // MARK: - Stored

    private let text:          String
    private let style:         FontPathAnimationStyle
    private let explicitFont:  UIFont?
    private let explicitColor: Color?
    private let isVisible:     Bool

    // MARK: - Init

    /// Creates an animated glyph view.
    ///
    /// Every parameter beyond `text` and `style` is optional. The view
    /// resolves the font from `font` → ``SwiftUICore/EnvironmentValues/fontPathFont``
    /// → its built-in fallback, and the colour from `color` →
    /// ``SwiftUICore/EnvironmentValues/fontPathColor`` → `Color.primary`.
    ///
    /// - Parameters:
    ///   - text:      String to render. Empty strings produce an empty view.
    ///   - style:     Animation style.
    ///   - font:      Optional override for the rendering font. Falls back to
    ///                the environment value, then to the system Large Title.
    ///   - color:     Optional override for the glyph colour. Falls back to
    ///                the environment value, then to `Color.primary`.
    ///   - isVisible: Visibility intent. Toggling drives intro/dismiss.
    ///                Defaults to `true`.
    public init(
        text:      String,
        style:     FontPathAnimationStyle,
        font:      UIFont? = nil,
        color:     Color?  = nil,
        isVisible: Bool    = true
    ) {
        self.text          = text
        self.style         = style
        self.explicitFont  = font
        self.explicitColor = color
        self.isVisible     = isVisible
    }

    // MARK: - Body

    public var body: some View {
        let font  = explicitFont  ?? envFont  ?? Self.defaultFont
        let color = explicitColor ?? envColor ?? .primary
        return FontPathAnimationCore(
            text:      text,
            font:      font,
            style:     style,
            color:     color,
            isVisible: isVisible
        )
        .id(Self.fontIdentity(for: font))
    }

    // MARK: - Defaults

    /// The font used when neither the caller nor the environment specifies one.
    ///
    /// Resolved at runtime via Dynamic Type so the view inherits the user's
    /// preferred reading size rather than a hard-coded point size.
    private static let defaultFont: UIFont = .preferredFont(forTextStyle: .largeTitle)

    /// Returns an identifier that changes whenever the resolved font does.
    ///
    /// Used as the `.id(_:)` for the inner core view so swapping fonts at
    /// runtime forces a fresh CoreText layout pass and a fresh presenter
    /// state machine instead of carrying stale glyph metrics forward.
    ///
    /// - Parameter font: Resolved rendering font.
    /// - Returns: A `String` uniquely keyed off `fontName` and `pointSize`.
    private static func fontIdentity(for font: UIFont) -> String {
        "\(font.fontName)#\(font.pointSize)"
    }
}

// MARK: - FontPathAnimationCore

/// Internal worker view that actually lays out the glyphs and drives the
/// ``TimelineView`` + ``Canvas`` render path.
///
/// Created by ``FontPathAnimationView`` once the rendering font has been
/// resolved. Glyph outlines are extracted in ``init(text:font:style:color:isVisible:)``
/// so the work happens once per font change and not on every body update.
@MainActor
private struct FontPathAnimationCore: View {

    // MARK: - Stored

    @StateObject private var presenter: FontPathAnimationPresenter

    let text:      String
    let line:      GlyphLine
    let style:     FontPathAnimationStyle
    let color:     Color
    let isVisible: Bool

    // MARK: - Init

    /// Creates a core view.
    ///
    /// - Parameters:
    ///   - text:      String to render.
    ///   - font:      Resolved rendering font, bridged to CoreText for outline lookup.
    ///   - style:     Animation style.
    ///   - color:     Glyph colour.
    ///   - isVisible: Visibility intent.
    init(
        text:      String,
        font:      UIFont,
        style:     FontPathAnimationStyle,
        color:     Color,
        isVisible: Bool
    ) {
        let line = FontPathAnimationModel.glyphLine(for: text, font: font as CTFont)
        self.text      = text
        self.line      = line
        self.style     = style
        self.color     = color
        self.isVisible = isVisible
        _presenter     = StateObject(
            wrappedValue: FontPathAnimationPresenter(
                style:            style,
                glyphCount:       line.records.count,
                initiallyVisible: false
            )
        )
    }

    // MARK: - Body

    var body: some View {
        let size  = FontPathAnimationRenderer.canvasSize(for: line, style: style)
        let count = line.records.count
        return TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: false)) { timeline in
            let progress = presenter.progress(at: timeline.date)
            let ripple   = rippleSnapshot(progress: progress, count: count, size: size)
            Canvas { context, _ in
                var mutableContext = context
                FontPathAnimationRenderer.draw(
                    into:     &mutableContext,
                    size:     size,
                    line:     line,
                    style:    style,
                    progress: progress,
                    color:    color
                )
            }
            .frame(width: size.width, height: size.height)
            .layerEffect(
                ShaderLibrary.bundle(.module).ripple(
                    .float2(ripple.origin.x, ripple.origin.y),
                    .float(ripple.time),
                    .float(ripple.amplitude),
                    .float(Self.rippleFrequency),
                    .float(Self.rippleDecay),
                    .float(Self.rippleSpeed)
                ),
                maxSampleOffset: CGSize(
                    width:  CGFloat(Self.rippleAmplitude),
                    height: CGFloat(Self.rippleAmplitude)
                ),
                isEnabled: ripple.isActive
            )
            .onChange(of: timeline.date) { _, newDate in presenter.settle(at: newDate) }
        }
        .onAppear { presenter.setVisible(isVisible) }
        .onChange(of: isVisible) { _, newValue in presenter.setVisible(newValue) }
        .accessibilityRepresentation { Text(verbatim: text) }
    }

    // MARK: - Ripple constants

    /// Maximum pixel displacement applied to text pixels by the ripple
    /// shader at the wave's peak amplitude.
    ///
    /// All ripple parameters are expressed in progress-normalised units so
    /// the visual is independent of the chosen ``FontPathAnimationStyle/duration``
    /// — a 0.5 s ripple and a 5 s ripple show the same arc, just stretched
    /// in wall-clock time.
    private static let rippleAmplitude: Float = 52

    /// Radians of oscillation per unit of progress. Set high enough that the
    /// wave shows several visible crests across the animation.
    private static let rippleFrequency: Float = 18.0

    /// Exponential decay rate of the ripple amplitude per unit of progress.
    /// Kept low so the wave keeps swinging through most of the animation;
    /// the View-side `(1 - progress)` envelope is what guarantees the
    /// terminal zero, so heavy exponential decay isn't needed.
    private static let rippleDecay: Float = 0.6

    /// Wave-front propagation speed in pixels per unit of progress. Tuned
    /// so the ripple crosses a typical body-sized line in roughly half the
    /// animation.
    private static let rippleSpeed: Float = 300

    /// `true` when the current style's effect routes its rendering through
    /// the ripple layer shader.
    private var isPondRipple: Bool {
        if case .pondRipple = style.effect { return true }
        return false
    }

    /// Snapshot of the ripple state for the current frame.
    private struct RippleSnapshot {
        var origin:    CGPoint
        var time:      Float
        var amplitude: Float
        var isActive:  Bool
    }

    /// Computes the ripple origin, time, and amplitude for the supplied
    /// global progress.
    ///
    /// Active only for ``FontPathAnimationStyle/Effect/pondRipple``. The
    /// wave starts at its first sin peak — maximum amplitude at the line
    /// centre — and the amplitude envelope `(1 - progress)` forces a clean
    /// zero displacement at `progress = 1`, eliminating any residual
    /// warping after the animation settles.
    ///
    /// - Parameters:
    ///   - progress: Global animation progress in `0…1`.
    ///   - count:    Number of glyphs in the line.
    ///   - size:     Canvas size in points.
    /// - Returns: A ``RippleSnapshot`` describing the current frame.
    private func rippleSnapshot(
        progress: Double,
        count:    Int,
        size:     CGSize
    ) -> RippleSnapshot {
        let origin = CGPoint(x: size.width / 2, y: size.height / 2)
        guard isPondRipple, count > 0 else {
            return RippleSnapshot(origin: origin, time: 0, amplitude: 0, isActive: false)
        }
        let frequency  = Double(Self.rippleFrequency)
        let timeOffset = .pi / (2.0 * frequency)
        let timeSpan   = max(1.0 - timeOffset, .ulpOfOne)
        let time       = Float(timeOffset + progress * timeSpan)
        let envelope   = max(1.0 - progress, 0)
        let amplitude  = Float(envelope) * Self.rippleAmplitude
        return RippleSnapshot(origin: origin, time: time, amplitude: amplitude, isActive: amplitude > 0.01)
    }
}

//
//  FontPathAnimationModel.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreGraphics
import CoreText
import Foundation
import SwiftUI

// MARK: - GlyphRecord

/// A single glyph laid out for animated rendering.
///
/// Each record captures the SwiftUI ``Path`` for the glyph outline in
/// CoreText's y-up coordinate space, the glyph's bounding box, its origin
/// inside the parent line, and its zero-based index within that line.
public struct GlyphRecord: Equatable {

    // MARK: - Stored

    public let path:   Path
    public let bounds: CGRect
    public let origin: CGPoint
    public let index:  Int

    // MARK: - Init

    /// Creates a glyph record.
    ///
    /// - Parameters:
    ///   - path:   Outline as a SwiftUI ``Path`` in glyph-local y-up coords.
    ///   - bounds: Bounding box of `path`.
    ///   - origin: Position of the glyph origin within its CoreText line.
    ///   - index:  Zero-based glyph index within the line.
    public init(
        path:   Path,
        bounds: CGRect,
        origin: CGPoint,
        index:  Int
    ) {
        self.path   = path
        self.bounds = bounds
        self.origin = origin
        self.index  = index
    }
}

// MARK: - GlyphLineMetrics

/// Vertical and horizontal extents of a laid-out CoreText line.
///
/// Returned alongside the glyph records so renderers can size their canvas
/// and place the baseline without re-querying CoreText.
public struct GlyphLineMetrics: Equatable {

    // MARK: - Stored

    public let ascent:  CGFloat
    public let descent: CGFloat
    public let leading: CGFloat
    public let width:   CGFloat

    // MARK: - Init

    /// Creates a metrics record.
    ///
    /// - Parameters:
    ///   - ascent:  Distance from baseline to the highest ascender, in points.
    ///   - descent: Distance from baseline to the lowest descender, in points (positive).
    ///   - leading: Recommended line gap above the line, in points.
    ///   - width:   Typographic width of the line, in points.
    public init(
        ascent:  CGFloat,
        descent: CGFloat,
        leading: CGFloat,
        width:   CGFloat
    ) {
        self.ascent  = ascent
        self.descent = descent
        self.leading = leading
        self.width   = width
    }

    /// Combined vertical extent — ascent plus descent.
    public var lineHeight: CGFloat { ascent + descent }
}

// MARK: - GlyphLine

/// Glyphs plus the line metrics they were laid out against.
public struct GlyphLine: Equatable {

    public let records: [GlyphRecord]
    public let metrics: GlyphLineMetrics

    /// Creates a line from records and metrics.
    public init(
        records: [GlyphRecord],
        metrics: GlyphLineMetrics
    ) {
        self.records = records
        self.metrics = metrics
    }
}

// MARK: - FontPathAnimationModel

/// Pure data helpers backing the font-path animation feature.
///
/// The model has no UI dependencies and is safe to call from any thread.
/// It exposes two responsibilities:
/// 1. Laying out a string into per-glyph outlines using CoreText.
/// 2. Mapping a single global animation progress into per-glyph local
///    progress, factoring in the configured stagger.
public enum FontPathAnimationModel {

    // MARK: - Glyph extraction

    /// Lays out the supplied string against the given CoreText font and
    /// returns one ``GlyphRecord`` per rendered glyph along with line
    /// metrics.
    ///
    /// Glyph outlines are produced via `CTFontCreatePathForGlyph` and live in
    /// CoreText's y-up coordinate space. Callers wanting to draw into
    /// SwiftUI's y-down space should apply a `scaleBy(x: 1, y: -1)` transform
    /// to the rendering context.
    ///
    /// - Parameters:
    ///   - text: The string to lay out. Empty strings yield an empty line.
    ///   - font: CoreText font used both for shaping and for outline lookup.
    /// - Returns: A ``GlyphLine`` describing every glyph in render order.
    public static func glyphLine(for text: String, font: CTFont) -> GlyphLine {
        let metrics = lineMetrics(for: font)
        guard !text.isEmpty else {
            return GlyphLine(
                records: [],
                metrics: GlyphLineMetrics(ascent: metrics.ascent, descent: metrics.descent,
                                           leading: metrics.leading, width: 0)
            )
        }
        let attributed = NSAttributedString(
            string: text,
            attributes: [.font: font]
        )
        let line = CTLineCreateWithAttributedString(attributed)
        let width  = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let records = extractRecords(from: line, fallbackFont: font)
        return GlyphLine(
            records: records,
            metrics: GlyphLineMetrics(
                ascent:  metrics.ascent,
                descent: metrics.descent,
                leading: metrics.leading,
                width:   width
            )
        )
    }

    // MARK: - Local progress

    /// Maps a global 0…1 progress into a per-glyph 0…1 local progress.
    ///
    /// Each glyph occupies a window of length `duration` inside a total
    /// timeline of length `duration + stagger * (count - 1) + tail`. The
    /// glyph at `index` begins at `stagger * index` and finishes at
    /// `stagger * index + duration`. Any time after the last glyph finishes
    /// — the `tail` — leaves every glyph's local progress saturated at 1.
    ///
    /// - Parameters:
    ///   - global:   Global progress in `0…1`.
    ///   - index:    Zero-based glyph index.
    ///   - count:    Total number of glyphs.
    ///   - stagger:  Per-glyph offset in seconds.
    ///   - duration: Per-glyph window length in seconds.
    ///   - tail:     Trailing time appended after the last glyph completes.
    ///               Defaults to zero. Must be non-negative.
    /// - Returns: Local progress clamped to `0…1`.
    /// - Precondition: `duration > 0`, `count >= 0`, `tail >= 0`.
    public static func localProgress(
        global:   Double,
        index:    Int,
        count:    Int,
        stagger:  TimeInterval,
        duration: TimeInterval,
        tail:     TimeInterval = 0
    ) -> Double {
        precondition(duration > 0,  "localProgress requires duration > 0")
        precondition(count    >= 0, "localProgress requires count >= 0")
        precondition(tail     >= 0, "localProgress requires tail >= 0")
        guard count > 0 else { return 0 }
        let totalStagger = stagger * Double(max(count - 1, 0))
        let totalSpan    = duration + totalStagger + tail
        let elapsed      = global * totalSpan
        let glyphStart   = stagger * Double(index)
        let localElapsed = (elapsed - glyphStart) / duration
        return min(max(localElapsed, 0), 1)
    }

    /// Maps a global 0…1 progress into a 0…1 progress for the trailing tail
    /// phase, where the tail begins once every glyph has finished its
    /// per-glyph animation.
    ///
    /// Returns 0 throughout the body phase and rises linearly to 1 during
    /// the tail. Effects whose `tail` is 0 always receive 0.
    ///
    /// - Parameters:
    ///   - global:   Global progress in `0…1`.
    ///   - count:    Total number of glyphs.
    ///   - stagger:  Per-glyph offset in seconds.
    ///   - duration: Per-glyph window length in seconds.
    ///   - tail:     Trailing time after the last glyph completes.
    /// - Returns: Tail progress in `0…1`.
    /// - Precondition: `duration > 0`, `count >= 0`, `tail >= 0`.
    public static func tailProgress(
        global:   Double,
        count:    Int,
        stagger:  TimeInterval,
        duration: TimeInterval,
        tail:     TimeInterval
    ) -> Double {
        precondition(duration > 0,  "tailProgress requires duration > 0")
        precondition(count    >= 0, "tailProgress requires count >= 0")
        precondition(tail     >= 0, "tailProgress requires tail >= 0")
        guard tail > 0 else { return 0 }
        let totalStagger = stagger * Double(max(count - 1, 0))
        let bodySpan     = duration + totalStagger
        let totalSpan    = bodySpan + tail
        let elapsed      = global * totalSpan
        let tailElapsed  = (elapsed - bodySpan) / tail
        return min(max(tailElapsed, 0), 1)
    }

    // MARK: - Private

    /// Returns ascent, descent (positive), and leading for the supplied font.
    ///
    /// - Parameter font: Font to inspect.
    /// - Returns: Tuple of `ascent`, `descent`, `leading` in points.
    private static func lineMetrics(
        for font: CTFont
    ) -> (ascent: CGFloat, descent: CGFloat, leading: CGFloat) {
        let ascent  = CTFontGetAscent(font)
        let descent = CTFontGetDescent(font)
        let leading = CTFontGetLeading(font)
        return (ascent, descent, leading)
    }

    /// Walks a CoreText line's runs and produces a glyph record per glyph.
    ///
    /// - Parameters:
    ///   - line:         CoreText line to enumerate.
    ///   - fallbackFont: Font used when a run does not declare its own.
    /// - Returns: Ordered glyph records.
    private static func extractRecords(
        from line:    CTLine,
        fallbackFont: CTFont
    ) -> [GlyphRecord] {
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return [] }
        var records:      [GlyphRecord] = []
        var runningIndex: Int           = 0
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            let runFont   = font(for: run, fallback: fallbackFont)
            let glyphs    = glyphs(in: run,   count: count)
            let positions = positions(in: run, count: count)
            for glyphIndex in 0..<count {
                guard let record = makeRecord(
                    glyph:    glyphs[glyphIndex],
                    position: positions[glyphIndex],
                    font:     runFont,
                    index:    runningIndex
                ) else { continue }
                records.append(record)
                runningIndex += 1
            }
        }
        return records
    }

    /// Pulls the font attribute off a CoreText run, falling back when absent.
    ///
    /// - Parameters:
    ///   - run:      The CoreText run.
    ///   - fallback: Font to return when the run carries no font attribute.
    /// - Returns: The run's font, or `fallback`.
    private static func font(for run: CTRun, fallback: CTFont) -> CTFont {
        guard let attrs = CTRunGetAttributes(run) as? [CFString: Any],
              let raw   = attrs[kCTFontAttributeName] else { return fallback }
        return (raw as! CTFont)
    }

    /// Reads every glyph identifier out of a CoreText run.
    ///
    /// - Parameters:
    ///   - run:   The CoreText run.
    ///   - count: Expected glyph count.
    /// - Returns: Array of glyph identifiers in run order.
    private static func glyphs(in run: CTRun, count: Int) -> [CGGlyph] {
        var buffer = [CGGlyph](repeating: 0, count: count)
        CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &buffer)
        return buffer
    }

    /// Reads every glyph position out of a CoreText run.
    ///
    /// - Parameters:
    ///   - run:   The CoreText run.
    ///   - count: Expected glyph count.
    /// - Returns: Array of glyph positions in run order.
    private static func positions(in run: CTRun, count: Int) -> [CGPoint] {
        var buffer = [CGPoint](repeating: .zero, count: count)
        CTRunGetPositions(run, CFRange(location: 0, length: 0), &buffer)
        return buffer
    }

    /// Builds a ``GlyphRecord`` for a single glyph.
    ///
    /// - Parameters:
    ///   - glyph:    CoreText glyph identifier.
    ///   - position: Glyph origin within the line.
    ///   - font:     Font owning the glyph.
    ///   - index:    Zero-based glyph index in the line.
    /// - Returns: The record, or `nil` if the font does not provide an outline.
    private static func makeRecord(
        glyph:    CGGlyph,
        position: CGPoint,
        font:     CTFont,
        index:    Int
    ) -> GlyphRecord? {
        var transform = CGAffineTransform.identity
        guard let cgPath = CTFontCreatePathForGlyph(font, glyph, &transform) else { return nil }
        return GlyphRecord(
            path:   Path(cgPath),
            bounds: cgPath.boundingBoxOfPath,
            origin: position,
            index:  index
        )
    }
}

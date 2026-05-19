//
//  FontPathAnimationModelTests.swift
//  Font AnimationsTests
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreText
import UIKit
import XCTest

@testable import FontAnimations

// MARK: - FontPathAnimationModelTests

/// Verifies that the pure-data layer of the feature lays out CoreText glyphs
/// and maps global progress to per-glyph local progress correctly.
final class FontPathAnimationModelTests: XCTestCase {

    // MARK: - Fixtures

    /// A bold system font large enough to produce non-trivial outlines for
    /// every glyph used in the tests.
    private let font: CTFont = UIFont.systemFont(ofSize: 48, weight: .bold) as CTFont

    // MARK: - Glyph extraction

    /// An empty input produces an empty record list but still reports valid
    /// font metrics.
    func test_glyphLine_emptyString_returnsEmptyRecords_butValidMetrics() throws {
        let line = FontPathAnimationModel.glyphLine(for: "", font: font)
        XCTAssertTrue(line.records.isEmpty)
        XCTAssertEqual(line.metrics.width, 0, accuracy: 0.0001)
        XCTAssertGreaterThan(line.metrics.ascent,  0)
        XCTAssertGreaterThan(line.metrics.descent, 0)
    }

    /// A two-character input produces two glyph records in left-to-right
    /// rendering order with a positive line width.
    func test_glyphLine_twoCharacters_returnsTwoRecordsInOrder() throws {
        let line = FontPathAnimationModel.glyphLine(for: "Hi", font: font)
        XCTAssertEqual(line.records.count, 2)
        XCTAssertEqual(line.records[0].index, 0)
        XCTAssertEqual(line.records[1].index, 1)
        XCTAssertLessThan(line.records[0].origin.x, line.records[1].origin.x)
        XCTAssertGreaterThan(line.metrics.width, 0)
    }

    /// Each glyph record carries a non-empty bounding box.
    func test_glyphLine_recordsHaveNonEmptyBounds() throws {
        let line = FontPathAnimationModel.glyphLine(for: "Hi", font: font)
        for record in line.records {
            XCTAssertGreaterThan(record.bounds.width,  0, "Glyph \(record.index) has zero width")
            XCTAssertGreaterThan(record.bounds.height, 0, "Glyph \(record.index) has zero height")
        }
    }

    // MARK: - Local progress

    /// At global progress 0 every glyph reports local progress 0.
    func test_localProgress_atGlobalZero_isZeroForAllGlyphs() {
        for index in 0..<5 {
            let local = FontPathAnimationModel.localProgress(
                global:   0,
                index:    index,
                count:    5,
                stagger:  0.05,
                duration: 1.0
            )
            XCTAssertEqual(local, 0, accuracy: 0.0001, "Index \(index) should be 0 at global 0")
        }
    }

    /// At global progress 1 every glyph reports local progress 1.
    func test_localProgress_atGlobalOne_isOneForAllGlyphs() {
        for index in 0..<5 {
            let local = FontPathAnimationModel.localProgress(
                global:   1,
                index:    index,
                count:    5,
                stagger:  0.05,
                duration: 1.0
            )
            XCTAssertEqual(local, 1, accuracy: 0.0001, "Index \(index) should be 1 at global 1")
        }
    }

    /// With non-zero stagger the first glyph leads later glyphs at the same
    /// intermediate global progress.
    func test_localProgress_staggerOrdering_firstGlyphLeads() {
        let global   = 0.4
        let leading  = FontPathAnimationModel.localProgress(
            global:   global, index: 0, count: 5, stagger: 0.1, duration: 1.0
        )
        let trailing = FontPathAnimationModel.localProgress(
            global:   global, index: 4, count: 5, stagger: 0.1, duration: 1.0
        )
        XCTAssertGreaterThan(leading, trailing)
    }

    // MARK: - Draw style

    /// The flagship draw factory defaults to a nil pen-width sentinel so the
    /// renderer can derive a width from the rendered font's ascent.
    func test_drawStyle_defaultPenWidth_isNilSentinel() {
        let style = FontPathAnimationStyle.draw()
        guard case let .draw(penWidth) = style.effect else {
            return XCTFail("Expected .draw effect")
        }
        XCTAssertNil(penWidth)
    }

    /// An explicit pen width survives the factory unchanged.
    func test_drawStyle_explicitPenWidth_isPropagated() {
        let style = FontPathAnimationStyle.draw(penWidth: 24)
        guard case let .draw(penWidth) = style.effect else {
            return XCTFail("Expected .draw effect")
        }
        XCTAssertEqual(penWidth, 24)
    }

    // MARK: - rotateY style

    /// The rotateY factory reports zero trailing time — its motion is entirely
    /// per-glyph with no post-completion tail.
    func test_rotateY_tailDuration_isZero() {
        let style = FontPathAnimationStyle.rotateY()
        XCTAssertEqual(style.tailDuration, 0, accuracy: 0.0001)
    }

    // MARK: - foldIn / pondRipple styles

    /// foldIn reports zero trailing time — the slam scale is entirely
    /// per-glyph with no follow-on phase.
    func test_foldIn_tailDuration_isZero() {
        let style = FontPathAnimationStyle.foldIn()
        XCTAssertEqual(style.tailDuration, 0, accuracy: 0.0001)
    }

    /// pondRipple reports zero trailing time — the ripple runs during the
    /// fade-in, not in a tail phase.
    func test_pondRipple_tailDuration_isZero() {
        let style = FontPathAnimationStyle.pondRipple()
        XCTAssertEqual(style.tailDuration, 0, accuracy: 0.0001)
    }

    /// pondRipple's default factory uses zero stagger so the ripple reads
    /// as one coordinated event across the whole line.
    func test_pondRipple_defaultStagger_isZero() {
        let style = FontPathAnimationStyle.pondRipple()
        XCTAssertEqual(style.stagger, 0, accuracy: 0.0001)
    }

    // MARK: - Tail progress

    /// During the body phase (every glyph still animating), tail progress is
    /// always zero.
    func test_tailProgress_duringBody_isZero() {
        let progress = FontPathAnimationModel.tailProgress(
            global:   0.3,
            count:    5,
            stagger:  0.1,
            duration: 1.0,
            tail:     1.0
        )
        XCTAssertEqual(progress, 0, accuracy: 0.0001)
    }

    /// At global 1.0, tail progress saturates at 1.
    func test_tailProgress_atGlobalOne_isOne() {
        let progress = FontPathAnimationModel.tailProgress(
            global:   1.0,
            count:    5,
            stagger:  0.1,
            duration: 1.0,
            tail:     1.0
        )
        XCTAssertEqual(progress, 1, accuracy: 0.0001)
    }

    /// With no tail time, tail progress is constant zero.
    func test_tailProgress_withZeroTail_isAlwaysZero() {
        for global in [0.0, 0.5, 1.0] {
            let progress = FontPathAnimationModel.tailProgress(
                global:   global,
                count:    5,
                stagger:  0.1,
                duration: 1.0,
                tail:     0
            )
            XCTAssertEqual(progress, 0, accuracy: 0.0001)
        }
    }

    /// With zero stagger every glyph shares the global progress value.
    func test_localProgress_zeroStagger_allGlyphsTrackGlobal() {
        let global = 0.6
        for index in 0..<4 {
            let local = FontPathAnimationModel.localProgress(
                global:   global,
                index:    index,
                count:    4,
                stagger:  0,
                duration: 1.0
            )
            XCTAssertEqual(local, global, accuracy: 0.0001)
        }
    }
}

//
//  DemoFont.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreText
import UIKit

// MARK: - DemoFont

/// Curated set of typefaces exercised by the demo gallery.
///
/// Covers a spread of weights, designs, and personalities so the
/// path-animation effects can be sanity-checked against typography that
/// behaves differently under stroking — geometric sans, classical serif,
/// flowing script, handwritten marker, monospaced typewriter, and so on.
///
/// Each case returns a ``UIFont`` at the supplied size, falling back to a
/// system font if the named typeface fails to load. The enum is
/// ``Identifiable`` and ``Hashable`` for direct use with SwiftUI pickers.
enum DemoFont: String, CaseIterable, Identifiable, Hashable {

    case systemHeavy
    case systemRegular
    case systemRounded
    case systemSerif
    case systemMonospaced
    case georgiaBold
    case avenirBlack
    case helveticaNeueBold
    case americanTypewriterBold
    case markerFelt
    case snellRoundhand

    // MARK: - Identifiable

    /// Picker identity.
    var id: String { rawValue }

    // MARK: - Presentation

    /// Human-readable label shown in the picker.
    var label: String {
        switch self {
        case .systemHeavy:            return "System Heavy"
        case .systemRegular:          return "System Regular"
        case .systemRounded:          return "System Rounded"
        case .systemSerif:            return "System Serif"
        case .systemMonospaced:       return "System Mono"
        case .georgiaBold:            return "Georgia Bold"
        case .avenirBlack:            return "Avenir Black"
        case .helveticaNeueBold:      return "Helvetica Neue Bold"
        case .americanTypewriterBold: return "American Typewriter"
        case .markerFelt:             return "Marker Felt"
        case .snellRoundhand:         return "Snell Roundhand"
        }
    }

    // MARK: - Font

    /// Returns the UIFont for this option at the supplied point size.
    ///
    /// Named fonts fall back to a heavy system font if they are unavailable
    /// on the running OS, so the demo cannot accidentally render with a
    /// silent zero-glyph line.
    ///
    /// - Parameter size: Point size for the font.
    /// - Returns: A UIFont instance suitable for CoreText outline lookup.
    func uiFont(size: CGFloat) -> UIFont {
        switch self {
        case .systemHeavy:
            return .systemFont(ofSize: size, weight: .heavy)
        case .systemRegular:
            return .systemFont(ofSize: size, weight: .regular)
        case .systemRounded:
            return Self.systemFont(size: size, weight: .heavy, design: .rounded)
        case .systemSerif:
            return Self.systemFont(size: size, weight: .heavy, design: .serif)
        case .systemMonospaced:
            return Self.systemFont(size: size, weight: .heavy, design: .monospaced)
        case .georgiaBold:
            return Self.namedFont(name: "Georgia-Bold", size: size)
        case .avenirBlack:
            return Self.namedFont(name: "Avenir-Black", size: size)
        case .helveticaNeueBold:
            return Self.namedFont(name: "HelveticaNeue-Bold", size: size)
        case .americanTypewriterBold:
            return Self.namedFont(name: "AmericanTypewriter-Bold", size: size)
        case .markerFelt:
            return Self.namedFont(name: "MarkerFelt-Wide", size: size)
        case .snellRoundhand:
            return Self.namedFont(name: "SnellRoundhand-Bold", size: size)
        }
    }

    // MARK: - Private

    /// Returns a system font with the supplied weight and design family.
    ///
    /// - Parameters:
    ///   - size:   Point size.
    ///   - weight: Stroke weight.
    ///   - design: System design family (rounded / serif / monospaced / default).
    /// - Returns: A UIFont composed from the matching descriptor, falling
    ///            back to the plain system font if the descriptor cannot be
    ///            resolved.
    private static func systemFont(
        size:   CGFloat,
        weight: UIFont.Weight,
        design: UIFontDescriptor.SystemDesign
    ) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(design) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    /// Returns the named font, falling back to a heavy system font when the
    /// named typeface is not available on the running OS.
    ///
    /// - Parameters:
    ///   - name: PostScript name of the desired font.
    ///   - size: Point size.
    /// - Returns: A UIFont instance guaranteed to be non-nil.
    private static func namedFont(name: String, size: CGFloat) -> UIFont {
        UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
    }
}

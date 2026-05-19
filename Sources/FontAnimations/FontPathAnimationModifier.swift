//
//  FontPathAnimationModifier.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import SwiftUI
import UIKit

// MARK: - Text extension

public extension Text {

    /// Replaces the receiver with a path-animated rendering of its own
    /// string content.
    ///
    /// The receiver's string is extracted via reflection over `Text.Storage`.
    /// Both verbatim text — `Text(verbatim:)` — and localised-key text —
    /// `Text("literal")` — are supported. Font and colour both fall back to
    /// environment values (``SwiftUICore/EnvironmentValues/fontPathFont``
    /// and ``SwiftUICore/EnvironmentValues/fontPathColor``) when not given
    /// at the call site, so the simplest possible usage is just:
    ///
    /// ```swift
    /// Text("Hello").fontPathAnimation(.draw())
    /// ```
    ///
    /// - Parameters:
    ///   - style:     Animation style.
    ///   - font:      Optional override for the rendering font.
    ///   - color:     Optional override for the glyph colour.
    ///   - isVisible: Visibility intent. Defaults to `true`. Flip to `false`
    ///                to play the dismiss animation in reverse.
    /// - Returns: The path-animated view.
    @MainActor
    func fontAnimation(
        _ style:   FontPathAnimationStyle,
        font:      UIFont? = nil,
        color:     Color?  = nil,
        isVisible: Bool    = true
    ) -> some View {
        let extracted = FontPathTextStringExtractor.string(from: self) ?? ""
        return FontPathAnimationView(
            text:      extracted,
            style:     style,
            font:      font,
            color:     color,
            isVisible: isVisible
        )
    }
}

// MARK: - View extension

public extension View {

    /// Produces a path-animated rendering of `text` over the receiver.
    ///
    /// Use when the call site cannot supply a `Text` directly — for example
    /// when animating a label that is computed from view state and the
    /// receiver is just a placeholder.
    ///
    /// - Parameters:
    ///   - text:      Source string.
    ///   - style:     Animation style.
    ///   - font:      Optional override for the rendering font.
    ///   - color:     Optional override for the glyph colour.
    ///   - isVisible: Visibility intent.
    /// - Returns: The path-animated view, substituted in place of the receiver.
    @MainActor
    func fontPathAnimation(
        text:      String,
        style:     FontPathAnimationStyle,
        font:      UIFont? = nil,
        color:     Color?  = nil,
        isVisible: Bool    = true
    ) -> some View {
        let _ = self
        return FontPathAnimationView(
            text:      text,
            style:     style,
            font:      font,
            color:     color,
            isVisible: isVisible
        )
    }
}

// MARK: - FontPathTextStringExtractor

/// Reflects on a SwiftUI ``Text`` to recover the source string.
///
/// SwiftUI keeps `Text.Storage` private. The extractor walks the mirror tree
/// to handle the two well-known cases:
/// * `.verbatim(String)`   — produced by `Text(verbatim:)`.
/// * `.anyTextStorage(_)`  — produced by `Text("literal")`, which wraps a
///                            `LocalizedStringKey`.
///
/// Extraction is best-effort and tolerant of layout changes; on failure the
/// caller substitutes a fallback.
enum FontPathTextStringExtractor {

    /// Returns the source string for the supplied ``Text`` if it can be
    /// recovered via reflection.
    ///
    /// - Parameter text: The text view to inspect.
    /// - Returns: The recovered string, or `nil` when extraction fails.
    static func string(from text: Text) -> String? {
        let storageChild = Mirror(reflecting: text).descendant("storage")
        guard let storageValue = storageChild else { return nil }
        let storageMirror = Mirror(reflecting: storageValue)
        guard let first = storageMirror.children.first else { return nil }
        switch first.label {
        case "verbatim":
            return first.value as? String
        case "anyTextStorage":
            return extractFromAnyStorage(first.value)
        default:
            return nil
        }
    }

    // MARK: - Private

    /// Pulls a string out of a `LocalizedTextStorage`-shaped value.
    ///
    /// - Parameter storage: An opaque value wrapping a `LocalizedStringKey`.
    /// - Returns: The underlying literal key string, or `nil`.
    private static func extractFromAnyStorage(_ storage: Any) -> String? {
        let mirror = Mirror(reflecting: storage)
        for child in mirror.children {
            if let key = child.value as? LocalizedStringKey {
                return string(from: key)
            }
            if let nested = extractFromAnyStorage(child.value) {
                return nested
            }
        }
        return nil
    }

    /// Pulls the literal key string out of a `LocalizedStringKey`.
    ///
    /// - Parameter key: The localised key.
    /// - Returns: The literal key string when present, otherwise `nil`.
    private static func string(from key: LocalizedStringKey) -> String? {
        let mirror = Mirror(reflecting: key)
        for child in mirror.children where child.label == "key" {
            return child.value as? String
        }
        return nil
    }
}

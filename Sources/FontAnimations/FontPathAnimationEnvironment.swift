//
//  FontPathAnimationEnvironment.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import SwiftUI
import UIKit

// MARK: - Environment keys

/// Environment key carrying an optional ``UIFont`` for path-animation views.
///
/// When set, ``FontPathAnimationView`` uses this font for glyph outline
/// extraction unless the call site supplied an explicit one. The key
/// defaults to `nil` so the view's own fallback applies when nothing has
/// been configured.
private struct FontPathFontKey: EnvironmentKey {

    /// Inherited default — `nil` means "no caller-supplied font".
    static let defaultValue: UIFont? = nil
}

/// Environment key carrying an optional ``Color`` for path-animation views.
///
/// When set, ``FontPathAnimationView`` fills glyphs with this colour unless
/// the call site supplied an explicit one. Defaults to `nil`.
private struct FontPathColorKey: EnvironmentKey {

    /// Inherited default — `nil` means "no caller-supplied colour".
    static let defaultValue: Color? = nil
}

// MARK: - EnvironmentValues access

public extension EnvironmentValues {

    /// Caller-supplied font for any descendant ``FontPathAnimationView``.
    ///
    /// Set via ``SwiftUICore/View/fontPathFont(_:)``. When `nil` the view
    /// falls back to its built-in default (system Large Title).
    var fontPathFont: UIFont? {
        get { self[FontPathFontKey.self]  }
        set { self[FontPathFontKey.self] = newValue }
    }

    /// Caller-supplied glyph colour for any descendant ``FontPathAnimationView``.
    ///
    /// Set via ``SwiftUICore/View/fontPathColor(_:)``. When `nil` the view
    /// falls back to `Color.primary`.
    var fontPathColor: Color? {
        get { self[FontPathColorKey.self]  }
        set { self[FontPathColorKey.self] = newValue }
    }
}

// MARK: - View conveniences

public extension View {

    /// Sets the font used by every ``FontPathAnimationView`` in the
    /// receiver's subtree.
    ///
    /// Equivalent to writing
    /// ``SwiftUICore/View/environment(_:_:)`` against
    /// ``SwiftUICore/EnvironmentValues/fontPathFont``, but spelled like a
    /// regular SwiftUI font modifier so call sites read fluently.
    ///
    /// - Parameter font: The ``UIFont`` to apply, or `nil` to clear and
    ///                   defer to the view's built-in default.
    /// - Returns: The view with the font environment value set.
    func fontPathFont(_ font: UIFont?) -> some View {
        environment(\.fontPathFont, font)
    }

    /// Sets the glyph colour used by every ``FontPathAnimationView`` in the
    /// receiver's subtree.
    ///
    /// - Parameter color: The ``Color`` to apply, or `nil` to clear and
    ///                    defer to the view's default of `Color.primary`.
    /// - Returns: The view with the colour environment value set.
    func fontPathColor(_ color: Color?) -> some View {
        environment(\.fontPathColor, color)
    }
}

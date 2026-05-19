//
//  ContentView.swift
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

import CoreText
import FontAnimations
import SwiftUI
import UIKit

// MARK: - ContentView

/// Demo gallery exercising every animation style on the same string under
/// the currently-selected demo typeface.
///
/// A picker selects the ``DemoFont`` applied to every row, so the same word
/// can be inspected across diverse weights, designs, and personalities. The
/// Show/Hide button toggles the shared visibility intent that drives the
/// introducing and dismissing animations.
struct ContentView: View {

    // MARK: - State

    @State private var isVisible:    Bool     = false
    @State private var selectedFont: DemoFont = .systemHeavy

    // MARK: - Constants

    private let sampleText:   String  = "Animate"
    private let demoFontSize: CGFloat = 56

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            controls
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    row(title: "foldIn",       style: .foldIn())
                    row(title: "strokeToFill",   style: .strokeToFill())
                    row(title: "draw",         style: .draw())
                    row(title: "rotateY",      style: .rotateY())
                    row(title: "dissolve",     style: .dissolve())
                    row(title: "unfurl",       style: .unfurl())
                    row(title: "pondRipple", style: .pondRipple())
                    row(title: "spring",       style: .spring())
                }
            }
            .fontPathFont(selectedFont.uiFont(size: demoFontSize))
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: - Subviews

    /// The header section with the title, visibility toggle, and font picker.
    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Font Path Animations")
                    .font(.title.weight(.bold))
                Spacer()
                Button(isVisible ? "Hide" : "Show") {
                    isVisible.toggle()
                }
                .buttonStyle(.borderedProminent)
            }
            fontPicker
        }
    }

    /// Menu-style picker that selects which ``DemoFont`` every row uses.
    private var fontPicker: some View {
        HStack(spacing: 12) {
            Text("Font")
                .font(.caption.weight(.semibold).monospaced())
                .foregroundStyle(.secondary)
            Picker("Font", selection: $selectedFont) {
                ForEach(DemoFont.allCases) { font in
                    Text(font.label).tag(font)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            Spacer()
        }
    }

    /// A single titled row driving one style under the selected font.
    ///
    /// - Parameters:
    ///   - title: Short label shown above the animated text.
    ///   - style: Animation style to apply.
    /// - Returns: A view rendering the labelled row.
    private func row(
        title: String,
        style: FontPathAnimationStyle
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold).monospaced())
                .foregroundStyle(.secondary)
            Text(sampleText)
                .fontAnimation(style, isVisible: isVisible)
        }
    }
}

// MARK: - Preview

#Preview {
    ContentView()
}

# FontAnimations

Animate the **glyph paths themselves** when a piece of SwiftUI text appears or
disappears — not the view, the letters. Built on CoreText for outline
extraction, SwiftUI `Canvas` + `TimelineView` for the per-frame render, and a
Metal `layerEffect` shader for the pond-ripple distortion.

<p align="center">
  <img src="assets/demo.gif" alt="FontAnimations demo" width="320">
</p>

```swift
Text("Animate").fontAnimation(.draw())
```

## Requirements

- iOS 17 or later
- Swift 5.9 / Xcode 15 or later

## Installation

### Swift Package Manager (Xcode)

`File ▸ Add Package Dependencies…` and paste your repo URL, or add it to
`Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/TomBastable/swiftui-font-animations.git", from: "0.1.0")
]
```

Then add `FontAnimations` to the target whose code needs it.

## Quick start

```swift
import SwiftUI
import FontAnimations

struct Greeting: View {
    @State private var shown = false

    var body: some View {
        VStack {
            Text("Hello").fontAnimation(.draw(), isVisible: shown)
            Button("Toggle") { shown.toggle() }
        }
    }
}
```

`isVisible` defaults to `true` — if you only want a one-shot intro, you can
drop it entirely:

```swift
Text("Hello").fontAnimation(.draw())
```

## Animation styles

| Style                    | Visual                                                    |
| ------------------------ | --------------------------------------------------------- |
| `.draw()`                | Pen sweeps the filled letter into view along the outline. |
| `.dissolve()`            | Glyphs scatter from random offsets and fade in.           |
| `.unfurl()`              | Each glyph is clipped from the descender upward.          |
| `.strokeToFill()`        | Outline strokes in, then the fill fades in over it.       |
| `.spring()`              | Per-glyph spring scale from zero with overshoot.          |
| `.rotateY()`             | Each glyph rotates in place about its own vertical axis.  |
| `.foldIn()`              | Centre-pivoted scale slam from oversized to resting size. |
| `.pondRipple()`          | Fade-in distorted by a Metal radial ripple shader.        |

Every factory accepts a `duration` and `stagger`; some take additional
parameters such as `penWidth` (`.draw`) or `scatter` (`.dissolve`). See the
DocC comments on `FontPathAnimationStyle` for the full set.

### Defaults

All factories are zero-argument callable — the values below are what you get
when you write `.draw()`, `.dissolve()`, etc.

| Factory           | `duration` | `stagger` | Extra                |
| ----------------- | ---------- | --------- | -------------------- |
| `.draw()`         | `1.1`      | `0.08`    | `penWidth: nil`¹     |
| `.dissolve()`     | `0.9`      | `0.03`    | `scatter: 24` pt     |
| `.unfurl()`       | `1.0`      | `0.05`    | —                    |
| `.strokeToFill()` | `1.3`      | `0.05`    | —                    |
| `.spring()`       | `0.9`      | `0.04`    | —                    |
| `.rotateY()`      | `0.8`      | `0.08`    | —                    |
| `.foldIn()`       | `0.5`      | `0.06`    | —                    |
| `.pondRipple()`   | `1.4`      | `0.0`²    | —                    |

¹ When `penWidth` is `nil`, the pen tip is derived from the rendered font's
ascent so the reveal reads the same at any point size.
² `pondRipple` uses zero stagger by default so every glyph fades in lock-step
and the ripple reads as one event.

`duration` is the per-glyph window in seconds; `stagger` is the offset between
consecutive glyphs. The total span for a string of `n` glyphs is
`duration + stagger * (n - 1)` — exposed as
`style.totalDuration(glyphCount:)` if you need to drive a follow-up animation
off it.

## Configuring font and colour

Font and colour are both optional at the call site. Resolution order:

1. Explicit `font:` / `color:` parameter on `.fontAnimation(...)`.
2. Environment values set with `.fontPathFont(_:)` / `.fontPathColor(_:)`
   on any ancestor.
3. Defaults: `UIFont.preferredFont(forTextStyle: .largeTitle)` and
   `Color.primary`.

```swift
VStack {
    Text("Hi").fontAnimation(.draw(),    isVisible: a)
    Text("There").fontAnimation(.rotateY(), isVisible: b)
}
.fontPathFont(UIFont.systemFont(ofSize: 56, weight: .heavy))
.fontPathColor(.tint)
```

For one-off overrides:

```swift
Text("Custom")
    .fontAnimation(
        .pondRipple(),
        font:      UIFont(name: "SnellRoundhand-Bold", size: 72),
        color:     .pink,
        isVisible: shown
    )
```

## Animating into and out of a View hierarchy

`isVisible` drives both directions: flipping `false → true` plays the intro,
`true → false` plays the dismiss. Mid-flight reversals re-anchor from the
current progress without snapping.

```swift
Text("Hello")
    .fontAnimation(.pondRipple(), isVisible: shown)
```

A conditional `if shown { Text(...).fontAnimation(...) }` will play the
intro on appear, but the view is removed before the dismiss can run — use
the `isVisible:` toggle pattern when you want both directions to animate.

## Architecture (short version)

| Layer       | Responsibility                                                              |
| ----------- | --------------------------------------------------------------------------- |
| Model       | CoreText layout into `GlyphRecord`s + per-glyph local-progress math.        |
| Presenter   | `@MainActor` state machine for visibility intent → progress.                |
| Renderer    | Pure `GraphicsContext` drawing — one routine per style.                     |
| View        | `TimelineView` + `Canvas` + Metal `layerEffect`. Resolves font from env.    |

The Metal shader (`Sources/FontAnimations/MetalAnimations.metal`) is
loaded via `ShaderLibrary.bundle(.module)` so it resolves correctly from
the package's resource bundle.

## Demo

The `Demo/` folder contains an Xcode project that exercises every animation
style across a curated set of typefaces (System Heavy, Snell Roundhand,
Marker Felt, etc.). Open `Demo/Font Animations.xcodeproj`, ensure the local
package dependency points at the repo root, then build and run on an iOS
simulator.

## License

MIT — see [LICENSE](LICENSE).

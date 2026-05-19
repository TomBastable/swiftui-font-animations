//
//  MetalAnimations.metal
//  Font Animations
//
//  Created by Tom Bastable on 19/05/2026.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>

using namespace metal;

// MARK: - ripple

/// Displaces each pixel of the underlying layer along a radial wave
/// propagating outward from ``origin``, producing the classic
/// "stone-into-water" ripple effect on the rendered text.
///
/// Adapted from Apple's *Creating visual effects with SwiftUI* sample. The
/// shader runs as a ``View/layerEffect(_:maxSampleOffset:isEnabled:)`` so
/// it can sample neighbouring pixels of the rendered layer instead of just
/// recolouring the current pixel. A pixel at distance `d` from the origin
/// sees the wave with delay `d / speed`, so the disturbance appears to
/// spread outward at a finite velocity rather than affecting every pixel
/// at once.
///
/// - Parameters:
///   - position:  Pixel position supplied by SwiftUI.
///   - layer:     Layer the effect samples from.
///   - origin:    Wave origin in layer-pixel coordinates.
///   - time:      Wall-clock seconds since the ripple started.
///   - amplitude: Maximum radial displacement in pixels.
///   - frequency: Wave oscillation rate in radians per second of effective
///                (delay-adjusted) time.
///   - decay:     Exponential decay rate of the amplitude with effective
///                time.
///   - speed:     Wave front propagation speed in pixels per second.
/// - Returns: The sampled colour at the displaced position, lightly tinted
///            with a highlight that tracks the wave amplitude.
[[ stitchable ]] half4 ripple(
    float2          position,
    SwiftUI::Layer  layer,
    float2          origin,
    float           time,
    float           amplitude,
    float           frequency,
    float           decay,
    float           speed
) {
    float dist          = distance(position, origin);
    float delay         = dist / max(speed, 1.0);
    float effectiveTime = max(time - delay, 0.0);
    float rippleAmount  = amplitude * sin(frequency * effectiveTime) * exp(-decay * effectiveTime);

    float2 direction    = (dist > 0.001) ? (position - origin) / dist : float2(0.0, 0.0);
    float2 samplePos    = position + rippleAmount * direction;

    half4 sampled = layer.sample(samplePos);
    half  glow    = half(rippleAmount / max(amplitude, 0.001)) * half(0.35);
    sampled.rgb  += sampled.a * glow;
    return sampled;
}

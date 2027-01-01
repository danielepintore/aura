# Aura motion and navigation

Apply these principles to new features and changes to existing UI. On iOS, use Apple’s Human Interface Guidelines for motion and Apple Music as references. Preserve Aura’s visual design and each platform’s native conventions.

## Core principles

- **Spatial continuity:** Show where a destination came from. Reverse the transition on dismissal and preserve the original navigation and scroll state.
- **Direct manipulation:** Keep the interface under the user’s finger. During a drag, update progress directly; use displacement and velocity to settle or cancel on release.
- **Interruptibility:** Allow reversal from the current visual state. Use animation completions instead of timers, and ignore stale completions.
- **Physical realism:** Prefer system timing and restrained native springs. Avoid exaggerated bounce, arbitrary travel distances and rigid easing for gestures.
- **Consistency:** Reuse shared motion presets for equivalent interactions. Coordinate related elements with one transition or progress value.
- **Responsiveness:** Acknowledge input immediately. Never delay navigation for data loading or playback for an animation.
- **Purpose:** Use motion to communicate relationships, feedback or state changes. Avoid decorative movement and staggered animations that slow interaction.

## Choosing a transition

- Use native tabs for top-level destinations, pushes for hierarchy, sheets for contextual tasks and subtle crossfades for unrelated content changes. Preserve native back gestures and context menus.
- For artwork navigation, prefer `matchedTransitionSource` and `navigationTransition(.zoom)` with a stable identifier for the specific visible occurrence. Fall back to standard navigation for missing sources and deep links.
- Treat the mini-player and Now Playing as two states of one surface. Measure actual layout, respect safe areas, keep one visible artwork owner and preserve playback. Protect seeking, volume, track swipes and scrolling from competing gestures.
- Prefer native APIs. Keep custom coordination local to interactions that need it; avoid introducing animation dependencies or replacing navigation stacks.

## Accessibility, performance and verification

- Respect Reduce Motion. Replace large spatial transformations, scaling and parallax with restrained fades or immediate updates. Preserve control feedback, accessibility focus and readable contrast.
- Reserve artwork space, reuse cached images and discard stale loads. Avoid restarting transitions for unrelated metadata changes.
- Keep gesture updates local. Avoid repeated layout measurement, image decoding, heavy blur processing and broad view invalidation per frame.
- Test opening and closing, cancellation, rapid reversal, repeated taps, missing sources, slow loading, different screen sizes and Reduce Motion. Verify navigation, scroll position and playback survive.
- Profile on-device with Instruments, including high-refresh-rate displays and active playback. Report unverified behavior explicitly.

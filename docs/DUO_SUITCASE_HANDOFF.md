> Historical record. FlipMusic removed the pet room and its record crate on 2026-11-30. See [current Duo behavior](FOLDABLE_STATUS.md).

# Duo suitcase player — 2026-10-19

Implementation: `musicfind/ContentView.swift`, `FlexPlayerView`.

- System division region is required; regular orientation and the saved Duo home-layout toggle cannot activate this player.
- Settings entry is visible only with an active division region.
- Left/top: CD, track metadata, live existing playback progress, previous/play/next.
- Right/bottom: actual song artwork in four-sleeve overlapping groups, scrollable through the entire collection. Selection uses existing playback callbacks and does not alter queue ordering.
- Neutral fixed progress tint applies only to suitcase; other players retain artwork-derived colors.
- UI regression checks live in `musicfindUITests/FlexPlayerUITests.swift` and require Duo Book/tabletop mode.

Reference: approved UI concept from this chat. The artwork in `--flex-preview` is synthetic test art; production uses library artwork.

Validation: final simulator build succeeded; git diff --check passed. Manual Duo Book fixture verification confirmed pause/play label change, album selection, next, previous, and exit. Screenshot: docs/duo-validation/suitcase-book.png. XCTest completed but both tests skipped because its cloned Duo was closed; no automated interaction pass is claimed. Real-account audio playback was not exercised. No push or commit performed.

Latest reference revision: whole-screen mint/cream suitcase, collection on left and turntable on right matching supplied reference. Collection now browses horizontally with perspective sleeves; right has gold knob, speed markings, indicator, counterweight and metallic arm. Removed top label and transport bar; tap record toggles playback. Build passed; simulator screenshot checked. This remains a native recreation, not pixel-identical material rendering. Original source assets were not supplied.

> Historical record. FlipMusic removed the pet room and its record crate on 2026-11-30. See [current Duo behavior](FOLDABLE_STATUS.md).

# Duo video interaction implementation — 2026-10-19

Reference: Xiaohongshu note `6ac9b3af000000001b023f2d` by 念安_9. Downloaded 1280×720 H.264/AAC, full ffmpeg decode passed; reviewed frames every second.

Video observations:
- 5–6 s: virtual case latches.
- 7–9 s: opening angle maps to volume.
- 10–14 s: browse sleeves without changing the loaded record.
- 15–18 s: take a record from the sleeve and load the platter; tonearm parks during loading.
- 20–22 s: switch 33⅓ / 45 / 78 RPM.
- 23–24 s: scratch the record.
- 25–29 s: move the needle to a playback position.
- 30–31 s: throw/eject a record.
- 32–41 s: change physical posture and close without stopping music.

Implemented with flat UI, no leather/metal/stitch textures:
- Separate browsedID and actual nowPlaying. Horizontal snapping browse does not play.
- Long-press sleeve and drag to platter, or accessible load button. Loading has a removal/insertion animation.
- Active record rotates; pause and app background stop visual ticks. Reduce Motion disables automatic rotation.
- Drag rotates the record and seeks; fast upward fling ejects and pauses. Explicit eject action is also available.
- Drag the needle to seek, with accessibility incremental adjustment.
- RPM affects animation and requests systemMusicPlayer.currentPlaybackRate.
- Native system volume slider; actual hinge angle read from UIHingeInteraction.
- Closed cover keeps the user's previously requested home wall, without a stop-playback call.

Limits:
- The SDK explicitly makes MPMusicPlayerController.volume unavailable. Hinge-to-system-volume is NOT implemented; displayed hinge angle is genuine, volume is controlled through MPVolumeView.
- Scratch is seeking/visual rotation, not real-time reversed PCM audio; DRM Apple Music cannot be treated as a DJ audio buffer.
- Audible variable-speed behavior depends on the system music player and catalog permissions, not established by fixture testing.
- Virtual latches are omitted because the real device hinge controls screen posture.

UI regression fixture uses --flex-preview --duo-interaction-test. The synthetic division is DEBUG-only and local to FlexPlayerPreview; production device gating is unchanged.

Validation so far: simulator build passed. UI tests passed for browse-without-play, explicit load, drag/drop load, pause, eject/reload, speed-control state, and needle drag seeking. Test audio uses a fixture; this proves UI state and gesture routing, not audible music processing. Screenshot: docs/duo-validation/interaction-flat.png.
Fast upward fling test also passed. Four targeted UI tests total, zero failures across the runs. Final app switched back to normal library launch.

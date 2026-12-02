> Historical record. FlipMusic removed the pet room and its record crate on 2026-11-30. See [current Duo behavior](FOLDABLE_STATUS.md).

# Motionary original record crate — Duo integration

Purchased archive supplied by the user: `6c185b18-0a0e-4680-8a51-dd64b317f72c.zip` (2026-10-20).

## Source and runtime

- `Vendor/MotionaryCrate/src`: author's original source, retained without edits.
- `tools/motionary-crate`: platform adapters and reproducible asset/shader build.
- `musicfind/MotionaryCrate.bundle`: offline runtime, original generated artwork, fonts and shaders.
- `musicfind/MotionaryCrateView.swift`: SwiftUI/WKWebView and native drag/haptic bridge.
- `FlexPlayerView.collection`: the right pane, replacing the approximate card stack.

The original meshes, seeded offsets, physical material shader, camera, lighting, shadow pass, depth-of-field pass and spring/pull engine are reused. Original Skia art is rasterized with CanvasKit using the supplied drawing functions and fonts. The four room variants and original HUD are retained. Daylight is the initial room, matching the video.

The author's four-stage extraction timings are retained: 0.42 s lift, 0.62 s move to hero, 0.12 s hold, then 0.62 s sleeve slide / 0.72 s record extraction. Returning uses the original inverse sequence.

WebGPU is preferred where an adapter exists. The Duo simulator's WKWebView has no WebGPU adapter, so GLES 3 shaders are compiled from the same WGSL using Naga. The compatibility renderer preserves 4x MSAA, 2048² shadow map, HDR color, original depth-of-field and tone mapping. Its clip-space winding is converted explicitly. Film/scrim compositing is ported from the original Skia compositor. Different GPU backends and right-pane aspect ratios can produce pixel-level differences; this is source-based rendering, not a claim of bit-identical output.

All bundled textures are embedded as data URLs to avoid file-origin WebGL texture restrictions. No network, server, or Expo installation is required at runtime.

## Music integration

Production injects native song metadata and artwork. The physical crate retains 13 slots; continuing to drag past either end changes the library window. Native library artwork, the warmed image cache, and each song’s own artwork URL supply the sleeve and center label. Missing artwork uses a neutral blank texture, never the author’s sample cover. The native scene stays hidden until a catalog is received. Browsing and extracting never start playback. Long-press an extracted sleeve to drag its exact song ID to the existing left platter drop target. The label texture follows the actual artwork.

`--flex-preview` uses the author's original 13 albums and cover art so the supplied reference can be compared without a network/account. It is not a live music authorization test.

## Rebuild

In `tools/motionary-crate`, run `npm ci --ignore-scripts`, then from the repository root:

```
node tools/motionary-crate/generate-art.cjs
node tools/motionary-crate/compile-shaders.cjs
node tools/motionary-crate/build.cjs
```

`MOTIONARY_NODE_MODULES` can point to an existing tool-only dependency directory. The app bundles only built resources, not node_modules.

## Real artwork verification — 2026-10-20

- Native catalog injection and paging across 26 items passed the focused simulator UI test (10.126 seconds).
- Production no longer falls back to author sample covers; actual cached/media-library artwork or the same track's artwork URL supplies both textures.
- Normal launch on the current Duo simulator returned no playable songs during verification. Real-library visual verification is therefore pending; the source fixtures do not establish real-library loading or playback.

## Cold-start empty catalog fixed — 2026-10-20

The initial home feed returned early whenever a new installation had no seed songs. The delayed refresh ran at 1.3 seconds, before the 3-second loading timeout, so it also returned. The remaining recommendation request held all results behind serial image downloads. Removed the empty-seed early return, added a 12-song first catalog batch before the full chart mix, and parallelized the batch artwork downloads.

Verified a normal launch (no preview arguments) on Duo: 12 actual catalog songs appeared, including BLACKPINK — JUMP with its matching cover. Pull out reached Side A with the actual artwork. Build and diff checks passed. Screenshot: `duo-validation/real-library-pulled.png`. Playback audio was not part of this check.

## Continuous background and clean header — 2026-10-20

The single WK scene now extends under both native panes and through the safe-area edges. A clip-space camera adjustment preserves the crate's right-pane size and position while extending the room across the left platter. The left native platter remains above the scene. Removed the visible ellipsis, library heading, song status chip, and room swatches per the supplied crop. The underlying hidden status nodes still receive renderer state; UI tests use the native accessibility selection value.

Build and diff checks passed. A normal Duo launch visually confirmed actual covers, continuous wall/floor/shadows, no edge gutters, and no header controls. Screenshot: `duo-validation/unified-background-clean.png`.

## Left pane Meow port — 2026-10-20

Replaced the visible native platter/needle with the original Meow-Generator three-cat scene from thread 019fcf7e-6cfe-7630-b118-812ea03a56bd. Copied sources and license files into tools/meow-player without modifying the original checkout. Built offline resources into MeowPlayer.bundle. A transparent WKWebView keeps the continuous Motionary room visible. Native music controls and the existing queue drive playback/track-change messages; rendering pauses with scene phase. The original procedural interactions remain in the copied scene.

Focused drag-from-crate-to-left-player XCTest passed; it selected song ID 91002 in the deterministic fixture. The normal simulator app then displayed actual catalog covers beside the three cats. Screenshot: duo-validation/pet-left-real-library.png. This does not verify physical-device audio or port the separate editor/plaza/widget screens.

## Wall-mounted player — 2026-10-20

Added a wall-mounted turntable above the pets. The crate's completed extraction emits a song selection to SwiftUI. A real-artwork vinyl flies on an arced path to the wall in 0.8 seconds, then invokes the existing queue playback callback. During the transfer the source disc is hidden, and the sleeve returns to the crate. Reduced-motion uses a short transition. Further extraction is gated while a native transfer is active; leaving the view cancels pending playback. The wall record follows subsequent track changes and rotates during playback.

Focused XCTest `testRecordFliesToWallThenSelectsSong` passed (12.172 seconds), checking empty wall before selection and matching wall/player song IDs after landing. Normal simulator build installed for visual inspection.

## Shared room occlusion — 2026-10-21

Removed the left/right movement fence. Cats and physics props can cross the room. The transparent pet renderer now receives projected triangles from the actual crate and sleeve meshes through the native bridge. Its depth-only surface follows those silhouettes as the collection moves, instead of cutting pets with a fixed rectangular mask. Native hit testing uses the same triangles so visible pets beside the crate remain draggable while record gestures pass through. Toys keep the original Cannon gravity and ground; no cover acts as a resting surface.

Expanded the old Meow movement bounds for the full Duo room and fixed the first drag movement being discarded at the activation threshold. Simulator checks: dragged the orange cat from the left pane to behind the crate edge, then to the foreground; no rectangular strip appeared. In the deterministic fixture, tapping the crate produced pulled:2/out:1 and returned to pulled:-1 after the wall transfer. Both resource builds and the simulator Xcode build passed. Physical-device playback was not tested.

## Solid crate footprint — 2026-10-21

The renderer now exports the four projected base corners from the original CRATE dimensions and model transform. The pet camera maps these back onto its ground plane. Cats use swept circle/convex-polygon separation, including during drag, lift and animation; Cannon toys have static crate side walls plus a swept correction for fast constraint drags. The obstacle is confined to the crate footprint; front and rear routes remain open. There is no toy landing surface above the sleeves.

`node --test tools/meow-player/tests/roomCollision.test.mjs` passes seven cases (both winding orders, embedded/corner recovery, fast crossing, open front/rear routes, rotated footprint). Web resource and Xcode builds pass. In the normal Duo simulator, repeated orange-cat drags toward the crate stopped alongside the wood instead of crossing into it. Screenshot: duo-validation/solid-crate-collision.png.

## Original native pet editor — 2026-10-21

Copied the actual NativePetEditor.swift and PetStateStore.swift from the original “宠物播放器” app (thread 019fcf7e-6cfe-7630-b118-812ea03a56bd), namespaced as DuoNativePetEditor and DuoPetStateStore. The original preview-above-controls layout, cat/scene segmented picker, three-cat selector, visibility row, sections, sliders, color pickers and random/done controls are retained. The shirt button in the expanded Duo opens the full-screen editor. Its separate Meow preview renders the original room; the main Duo view retains the shared Motionary room.

The native bridge restores appearance/state, captures scene changes and routes randomize commands through the active canvas. State is saved under flipmusic.duo.pet-state.v1; the main canvas pauses while editing and receives the latest state when returning. The preview does not receive the crate's occlusion/obstacle data. Catalog playback and its queue are unchanged.

Build passed. Manual simulator checks confirmed the original layout, switching the main coat to black, per-companion visibility, scrolling the parameter list, returning changes to the main scene, and black-coat persistence after simulator/app restart. Test changes were restored to orange with both companions enabled. A focused DuoPetEditorUITests test was added, but the Xcode automated run never started the test case due to simulator launch/version errors and was interrupted; do not report it as passed. Screenshot: duo-validation/native-pet-editor.png.

## Parameters-only integration and wall layering — 2026-10-21

User clarified that only the cat parameter controls should be imported. The full original editor/room preview and scene navigation are removed from the visible UI. The left-bottom parameter panel edits the existing transparent pet scene; the existing room background and right record collection stay visible. The pet viewport uses 60% height while the panel is open and shares scaled crate projection data; closing restores its normal full-room viewport.

The wall turntable is now ordered immediately above the room renderer and below the pet/toy canvas. Foreground pets no longer disappear behind its native view. Empty wall-player pixels pass touches through the transparent pet canvas while pet hits retain priority, preserving both dragging and player interaction.

## Right operation rail and drawers — 2026-10-21

Supersedes the earlier left-bottom parameter panel: the shirt entry and new scene entry are native toolbar buttons in the right operation rail. Both open the same right-edge drawer host, with the original cat controls or original scene controls respectively. Only one drawer is open at a time; Done, the scrim, or the active entry closes it. Switching entries replaces the controls. The live pet viewport remains full size and the shared room/crate stays in place. The panel reserves the right system operation/status area and top/bottom safe space.

Scene sections retain weather, rug/light, floor and hatching groupings from the original editor, using the existing saved-state bridge. Simulator build succeeded; manual checks confirmed both native entries, scene controls and drawer dismissal. No physical-device verification.

## Visible autonomous roaming — 2026-10-21

Duo group play now steers all roles away from camera edges before they walk out of view. The boundary uses the actual off-axis camera projection instead of the tripled world movement limits. A slower inward turn begins within a comfort margin; a final foot-position boundary also covers pair-separation pushes. The full-room drag bounds and solid crate obstacle remain independent.

Ten Node checks pass (camera projection for normal/off-axis views, comfort margin containment, and seven crate collision cases). Vite resource build and simulator Xcode build succeeded.

Manual simulator playback observation over roughly 40 seconds kept all three cats visible while the chase continued. Screenshot: duo-validation/visible-cat-roaming.png.

## Switchable original album/queue player — 2026-10-21

Restored the actual HEAD FlexPlayerView implementation as ClassicDuoPlayerView: original FluidPlayerOverlay on the left and four staggered queue columns on the right in book mode, with the original playback pill and queue selection. The shared expanded-Duo host switches between this and the current cat/record room. A style button is aligned to the right operation/status rail below the status indicator, matching the user's marked location. The selected style persists under flipmusic.duo.classic-player. Cat/scene entries are visible in the room style.

Both styles receive the same live songs, current song, playback state and playback callbacks; switching styles does not call the music player. The pending visual record flight is cancelled on style change. Build passed. Manual simulator verification selected Ice Cream (1104721) from the classic queue, switched to the room (wall song 1104721), then back to classic (same track marked playing); native song selection and style persistence across relaunch were checked. Screenshot: duo-validation/classic-player-style.png. No physical-device audio validation.

## Full-screen magic-color background — 2026-10-21

Classic mode now uses the current song's existing magicColor across both panes and all safe areas, including the right system rail. Removed the queue's separate navy surface and black header gradient. Artwork is rendered outside the player and fades at its lower/inner edges into the shared color. FluidPlayerOverlay receives showsBackdrop=false and usesCardChrome=false here, disabling card outlines, aura, radius, spatial card transform and shadows while preserving the original lyric/metadata/control layout. Other player presentations retain their existing chrome and color mapping.

Simulator build passed; manual selection of invisible string (1105411) confirmed real cover artwork and the gray magic color filling the display without a card border or black margins. Screenshot: duo-validation/classic-magic-background.png.

## Book queue bottom edge — 2026-10-21

Removed the book-mode exception that set queueBottomInset to zero. The queue viewport now includes proxy.safeAreaInsets.bottom in both orientations, while the floating pill retains its bottom safe-area padding. This extends the scroll view's clipping boundary to the physical bottom edge instead of leaving a magic-color band below cut-off covers. Simulator build and diff whitespace check passed. A full local catalog fixture confirms covers continue to the bottom display edge (classic-queue-bottom-edge.png); restored the normal real-library app afterward.

## Automatically flowing book queue — 2026-10-21

Replaced the static book-mode scroll stack with a recycled four-column cover viewport. Alternating columns move in opposite directions at 11 and 9.02 points/sec and wrap by track index. Only visible rows plus overscan are built, so long libraries do not create a duplicated full catalog. The frame still extends to the physical bottom edge. Drag/touch pauses automatic motion; dragging browses all columns, and automatic motion resumes three seconds after release. Inactive scenes and Reduce Motion stop automatic movement. The tabletop rows retain their existing behavior.

Simulator build passed. Manual checks confirmed changed cover positions without input, selection of The Business updating the live player, and manual queue dragging. Screenshot: duo-validation/flowing-queue-a.png.

## Full pet player on standard screens — 2026-10-21

Read the original 宠物播放器 thread (019fcf7e-6cfe-7630-b118-812ea03a56bd) and the current Meow-Generator native sources. Added PhonePetPlayer with the original header/action chooser/player-card/seek-bar layout and PhoneNativePetEditor copied from the original complete editor, including its 365-point live preview, cat/scene scope switch, three-cat selector and all original parameter sections. Added the host app's settings button to return to its existing music/settings page.

Settings now offers classic/pet under 播放器样式 on non-expanded screens, saved as phonePlayerStyle. Expanded Duo rendering continues through the existing FlexPlayerView. The phone player reuses the host's current song, playback state, ordered queue actions and system seek; it does not create an independent music queue. Its artwork request is tied to the selected song ID and old artwork is cleared at track change. Original disco metadata/control colors are preserved. Native cat and scene state uses the existing versioned saved-state bridge. Foreground pet mode keeps the screen awake.

DuoPetPlayerView now distinguishes the shared transparent Duo room from a complete original room. The original ground, backdrop, weather and disco scene are rendered for the latter; Duo retains its continuous Motionary backdrop, depth mask and collisions. Original native/player widgets and cloud-plaza services are not registered in FlipMusic.

Build for iPhone 18 Pro simulator passed, web resources built, and all 10 movement/collision Node checks passed. Manual ordinary-iPhone checks: settings classic-to-pet and back, persistence after restart, full room and toys, original action chooser, original editor preview, scene controls, disco applied back to the player and restored sunny scene. No physical-device audio or cloud services were verified. Screenshots: duo-validation/phone-pet-player.png.

## Physical iPhone installation — 2026-10-21

User authorized installation on their phone. Verified one connected physical iPhone 15 Pro Max. Signed Debug device build succeeded using the existing automatic-signing team; devicectl confirmed installation of com.xiangchengjin.musicfind.red. Foreground launch was rejected by SpringBoard because the phone is locked (FBSOpenApplicationErrorDomain 7). Installed successfully; do not claim on-device rendering or audio validation from this installation.

## Phone pet header matches FlipMusic — 2026-10-21

Replaced the original orange bordered settings/action/editor controls with one shared headerAction helper: 40-point circular interactive glass surfaces using FlipMusic's existing liquidGlassSurface, white monochrome 20-point semibold SF Symbols, and 8-point spacing. Functions and accessibility labels are retained. Simulator and signed device builds passed; simulator verified the action menu still opens. Installed the updated build on the connected iPhone 15 Pro Max.

## Pet scene switch warmup — 2026-10-22

The standard-phone pet WKWebView previously lived inside the mutually exclusive home/settings/style branches, so returning from settings recreated the Three.js scene. Keep one prepared PhonePetPlayer as a stable root sibling, start warming it when settings opens, pause rendering while hidden, and switch visibility only after the web renderer reports firstFrameRendered. Saved pet state is restored during hidden warmup before signaling readiness. Cold entry keeps the existing home visible with a preparation indicator until the room has drawn.

Web resources, simulator build and signed physical-device build passed; all 10 movement/collision Node checks passed. Manually verified the simulator cold scene appears and classic → settings → pet returns with the room and cats visible. Installed and successfully launched this build on the connected iPhone 15 Pro Max; physical-device visual timing and audio were not measured.

## Phone pet playlist button — 2026-10-22

Added a trailing music.note.list menu to the phone pet header, using the existing HomePlaylistPicker with the same circular interactive glass surface. Pass the host selectedApplePlaylistID, applePlaylistOptions, loading state and selectApplePlaylist callback; selected playlist has a checkmark. Simulator and signed device builds passed; manually opened the menu in the ordinary-phone simulator and confirmed the selected all-playlists entry. Simulator has no authorized library playlists, so changing between actual populated playlists was not exercised. Installed updated build on the physical iPhone.

## Ordinary-phone pet landscape room — 2026-10-22

When phonePlayerStyle is pet and the non-Duo viewport is landscape, route to the existing FlexPlayerView using a virtual center division. Force the pet room independently of the saved Duo classic-player preference; retain existing Duo routing and ordinary-phone classic layout. Portrait and landscape use the same root-owned DuoPetStateStore, current track and host queue callbacks. Portrait player remains mounted and inactive behind the landscape room. Phone wall turntable size is capped for the shorter viewport; flight destination and touch pass-through use the same wall frame.

Simulator and generic signed iOS builds passed. Ordinary iPhone simulator manually verified cats left / real-cover record crate right / continuous room background, right-side cat-parameter drawer, both landscape orientations and restoration of the portrait player with its playlist button. Screenshot: duo-validation/phone-pet-landscape.png. Physical iPhone is currently unavailable according to devicectl, so this landscape build has not been installed on it.

## Physical-device crate catalog crash — 2026-10-22

Read musicfind-2026-10-22-141343.ips from the connected iPhone: main-thread SIGABRT after _CFRaiseMemoryException / __CFReallocationFailed in NSJSONSerialization called by MotionaryCrateView.Coordinator.sendCatalogIfNeeded. Previous code eagerly requested artwork for every song and embedded all JPEGs as base64 in a single JSON/JavaScript message. Simulator's small catalog did not reproduce the physical-library allocation failure.

Catalog messages now contain metadata and crateart cover URLs only. WKURLSchemeHandler resolves artwork only when the renderer requests its visible 13-record page, downscales to 768 pixels, and caches at most 8 MiB of encoded thumbnails. Local artwork providers are lazy; remote artwork no longer downloads the entire library or repeatedly retransmits all artwork. Both GPU adapters allow CORS and fall back per image on a failed cover, so one missing image does not reject the page. Web resource build, simulator and signed-device builds passed; ordinary simulator displayed real cover artwork using the new URL path. Installed on physical iPhone; initial launch rejected because locked, awaiting unlocked-device validation.

### Physical validation and larger phone cats

After user unlocked the phone, launched the patched app and captured /tmp/pet-fixed-device.png: landscape room, all three cats, native-library record covers, mounted record and active playback indicator visible. Process remained present during the validation interval. This validates real-device catalog rendering after replacing base64 catalog images; it is not a long-duration stability guarantee. User requested larger phone-landscape cats; added per-viewport sceneZoom, passed only for forcesPetRoom, initially 1.3 then increased to 1.8 after user feedback. Projection zoom also applies consistently to pet hit regions, crate depth and floor collisions; portrait/Duo/editor zoom stays 1 and persisted cat parameters remain unchanged.

### Phone landscape island clearance and record feedback

Added phone-only sceneOffsetX=0.065 to the same projection used for enlarged cats; camera view offset shifts pets and their hit/depth projection right while leaving native crate and wall-player frames fixed. Added persistent prepared native selection/rigid impact generators to MotionaryCrateView, selection-change fallback ticks and minimum 45–55 ms spacing; impact intensity has a 0.65 floor. Signed build and 10 collision/roaming tests passed. Installed and launched latest build on physical iPhone. Immediate capture showed portrait pet UI; subsequent landscape capture showed lock screen, so final landscape placement and physical haptic feel were not visually/tactually verified.

## Rotation fade instead of stretched snapshots — 2026-10-22

Orientation previously changed the native pet/crate viewport identities and the crate page also scheduled a second location.reload. Native crate hosts now disable that redundant web resize reload (standalone browser resize behavior remains). Pet and crate adapters report presented viewport dimensions after rendering; an ordinary-phone pet rotation controller waits for the target-size pet frame and, in landscape, the crate frame, then fades its full-window cover out. A six-second fallback prevents a stuck cover.

Initial snapshot-based cover was rejected by the user because old content stretched and black patches remained. Replaced snapshot content with an opaque cream-to-peach CAGradientLayer that resizes with the window and fades out over 0.3 seconds. No outgoing artwork/cat bitmap is scaled. Earlier snapshot build was installed; final gradient build pending verification and device update.

Final gradient variant signed build passed and devicectl confirmed installation on the physical iPhone. Rotation timing and tactile behavior still require current-device observation; do not present build or installation as visual proof.

### Remaining right-side black drawable

User still saw right-side black blocks after the first gradient build. Added a SwiftUI viewport-size-change trigger in addition to UIKit viewWillTransition, because embedded controller rotation forwarding alone can miss the transition. The crate WKWebView now starts transparent, immediately hides when its bounds change, and fades in only after its render-ready bridge message. WebGPU readiness waits for queue.onSubmittedWorkDone plus two animation frames, rather than only one RAF after submission. Simulator and signed-device builds passed; installed and launched on iPhone. Simulator rotation recording /tmp/pet-rotation-final.mov shows the full cream gradient during the portrait-to-landscape layout change, followed by the complete pet/crate room. Current final recording includes no half-screen black block in the inspected transition samples; not a real-device high-frame-rate guarantee. Physical remote screen recording is unsupported; initial 16 screenshot sequence caught lock screen, then user completed rotations and a later screenshot confirmed portrait pet UI.

## Rotation root cause confirmed; supersedes prior rotation attempts

User repeatedly reported the remaining rotation flash. Full-frame simulator video analysis reproduced it: /tmp/pet-root-blackactual.png (20.4 s in /tmp/pet-rootrotation.mov) shows an entire rectangular native window rotating through the physical display with exposed black compositor triangles. This is not the crate artwork allocation crash and not evidence of a black crate texture. Earlier viewport-ready, snapshot, root-host and separate-window covers reduced but did not eliminate these frames. UIView.setAnimationsEnabled(false) did not disable the system compositor rotation. Prior claims based only on sampled contact sheets were insufficient.

Final strategy is ordinary-phone PET MODE ONLY: UIApplication orientation mask remains portrait while UIDevice physical-orientation changes drive the ContentView logical width/height and a nonanimated quarter-turn inside a fixed full-window container. A fixed gradient covers content re-layout, waits for the target-aspect pet/crate frame messages and then fades out. No rectangular native window is animated by the system. The same ContentView identity retains playback and pet state. Classic mode returns to native orientation handling; Duo and iPad still use their existing ContentView entry path. Status bar is hidden for immersive ordinary-phone pet mode. The old rotation-cover controllers/windows and global animation toggles were removed.

/pet-layout-fade.mov under /tmp was checked at 60 samples/sec: 614 samples, zero frames exceeding 15 percent near-black pixels; peak black fraction 0.0096. Both portrait and landscape completed with cats/real-cover crate visible. Final safe-area/status-bar refinement and physical-device install follow this validation. This visual proof is simulator evidence, not a guarantee of tactile or long-duration real-device behavior.

Final full-window/status-bar refinement compiled for simulator and physical iPhone. devicectl confirmed install and successful launch of app product at /tmp/musicfind-device-1021/Build/Products/Debug-iphoneos/musicfind.app; /tmp/pet-final-phone.png shows real-device landscape logical room with cats/real record artwork, while the native screenshot remains portrait as intended by the fixed-window approach. Simulator classic-mode regression checked via actual settings selector: native landscape cover wall works (/tmp/classic-rotation-regression.png), then settings restored to pet. No long-duration physical audio or tactile test is implied.

### 2026-10-23 Saved phone mode at cold launch
- `phonePlayerStyle` already persisted with AppStorage. Removed scene readiness from surface selection: saved pet mode now mounts the pet surface immediately, with its matching background and an in-mode loading indicator until the first scene frame. Classic content is never used as the loading fallback.
- Simulator cold-launch recording `/tmp/pet-saved-mode-launch.mov` shows pet loading shell followed by cats, with no classic cover wall. Simulator and device builds passed. Device installed (sequence 2588), launched and screenshot `/tmp/pet-saved-mode-phone.png` confirms pet scene.

### 2026-11-02 Duo pet region lower
- Added a shared-room camera vertical inset, set to 0.075 only for Duo (ordinary phone landscape keeps its current placement). Cats, rug and toys move down together. Room background, crate and wall player remain fixed. Projection-based hit tests and room collision use the same adjusted camera.
- Meow bundle rebuilt; collision/roaming tests 10/10 passed.
- Native Duo build passed and installed/launched on 1E472CF7-18CB-4750-B500-B54B9268360E. Expanded-display screenshot `docs/duo-validation/pets-lowered.png` confirms lower pet region with real covers and continuous room background.

### 2026-11-02 Duo control icon refinement
- Replaced the three heavy filled glyphs with a shared custom 24-point outline family (1.55pt round strokes): album/queue layout, garment with collar and hem, landscape with sun and mountain ridgeline. Existing controls, placement, material surfaces and accessibility labels remain intact.
- Kept the edit actions in an explicit vertical material capsule aligned with the style control, avoiding the system toolbar's horizontal/text adaptation for custom vector icons. Duo build passed, installed and launched; parameter drawer open/close verified. Screenshot: `docs/duo-validation/refined-control-icons.png`.

### 2026-11-02 Settings above player switch
- Replaced the classic Duo close action with a shared upper-right settings button, followed immediately by the player-style button (48pt circles, 8pt gap). Both classic and pet modes use the same stack. Removed the separate classic close button.
- Build passed and installed on Duo. CUA verified settings opens the existing settings page, returning restores the player, and the button below switches pet/classic in both directions. Left simulator in classic mode matching the user's reference. Screenshot `docs/duo-validation/settings-player-switch.png`.

### 2026-11-02 Safe-area control layout (supersedes percentage placement)
- Consulted Apple's HIG Layout and Buttons. Removed proportional screen-height placement. The settings/style stack now aligns to the GeometryReader's safe-area top/trailing with 8pt/16pt margins, 44pt targets, 20pt glyphs and an 8pt inter-button gap.
- Reserved 72pt for controls beside the portrait player content and landscape queue, so lyrics and moving covers no longer run beneath the controls. Background remains full bleed.
- Simulator build and install passed. Inspected both Duo orientations: `docs/duo-validation/safe-controls-portrait.png`, `safe-controls-landscape.png`.

### 2026-11-02 Portrait bottom queue scroll axis
- Replaced the outer vertical ScrollView / nested six-cover rows with a horizontal version of the existing flowing queue renderer. Cover rows stay fixed in Y, fill the entire bottom pane and cycle horizontally; horizontal drag browses both directions. Vertical drags do not move the pane. Book-layout right-side vertical flow is unchanged.
- Recycles visible tiles only and pauses automatic drift during drag, resuming after 3 seconds; respects Reduce Motion. Build passed, installed and launched on Duo; CUA checked left/right browsing and vertical drag rejection. Screenshot `docs/duo-validation/horizontal-bottom-queue.png`.

### 2026-11-02 Right queue width correction (supersedes landscape 72pt lane)
- Removed the full-height 72pt queue exclusion and extended the book queue through the trailing safe-area background region. Four columns now fill the right display below a 112pt header instead of leaving a large blank right strip.
- Song title and artist occupy the header, reserving space for settings/style controls and system status, rather than overlaying the moving covers. The cover flow remains vertical in book layout; portrait bottom flow remains horizontal.
- Build passed; installed and visually checked in landscape Duo. Screenshot `docs/duo-validation/full-width-right-queue.png`.

### 2026-11-02 Status rail alignment correction
- In the Duo's trailing status-rail layout, settings and player switch now share the system status column's horizontal axis and follow below it, rather than sitting alongside it. Portrait keeps the compact top-safe-area stack.
- A local top-right cover clearance protects these actions; the rest of the queue keeps its full width. Build/install passed; visually verified in landscape and settings click/return verified. Screenshot `docs/duo-validation/status-aligned-controls.png`.

### 2026-11-02 Covers behind status-rail actions
- User requested covers in the local control clearance too. Removed that cutout mask: covers continue behind the floating settings/style buttons without changing button alignment or the header. Build passed, installed and visually checked on expanded Duo. Screenshot `docs/duo-validation/covers-behind-controls.png`.

### 2026-11-02 Larger queue heading
- Enlarged the right-pane song title to 32pt bold and artist to 20pt, with 6pt spacing. Preserved placement and control clearance. Build/install passed; screenshot verified on Duo: `docs/duo-validation/larger-queue-heading.png`.

### 2026-11-02 Queue heading alignment
- Kept 32pt/20pt typography; changed heading leading inset to the cover column's 8pt and top inset to 6pt, raising the larger title baseline to the system time row. Build/install passed and visually verified on expanded Duo. Screenshot `docs/duo-validation/aligned-queue-heading.png`.

### 2026-11-02 Heading aligned with action rows
- User clarified alignment target is the right controls, not system time. Moved the heading group to 116pt from the queue origin, with two 44pt rows and an 8pt gap matching the settings/style stack. Title aligns with settings; artist with player switch. Preserved 32pt/20pt sizes.
- Covers behind the text are locally cleared while the last cover column continues behind the floating buttons as requested. Portrait bottom queue is unchanged. Build/install and expanded-Duo visual check passed; screenshot `docs/duo-validation/heading-aligned-to-controls.png`.

### 2026-11-02 Heading alignment target clarified by cropped system status
- Supersedes the prior action-row alignment. The heading now aligns with the time/status group: title row center at 40pt, artist row center at 78pt, keeping the same leading inset and 32pt/20pt sizes. Settings/style remain below system status.
- Removed the temporary title-area cover cutout; cover flow is continuous again beneath the header. Build/install passed; visual check on Duo. Screenshot `docs/duo-validation/heading-aligned-to-system-status.png`.

### 2026-11-02 Covers softly visible through heading
- Removed the book queue's 112pt top offset and extended cover motion behind the heading/status region. A gradient keeps covers at 14-22 percent opacity beneath the header, transitioning to full opacity by 152pt. Text and controls retain their current alignment; portrait horizontal queue unchanged.
- Build/install passed and visually checked on Duo. Screenshot `docs/duo-validation/translucent-queue-header.png`.

### 2026-11-02 Fully flat portrait classic layout
- ClassicDuoPlayerView now chooses a horizontal middle division whenever the viewport is portrait, including the fully flat posture where the system reports no hinge region. This avoids the generic Duo fallback creating a left/right split in portrait.
- Portrait shows player above horizontal cover rows; landscape retains book layout. Build/install and fully flat portrait visual check passed. Screenshot `docs/duo-validation/flat-portrait-stacked.png`.

### 2026-11-02 Uniform parameter drawer corners
- Replaced the asymmetric 15pt-left/0pt-right editor clip with a continuous RoundedRectangle using 15pt on all four corners. Cat and scene drawers share this component.
- Build/install passed; cat drawer opened and all corners visually checked on expanded Duo. Left it open for review. Screenshot `docs/duo-validation/uniform-drawer-corners.png`.

### 2026-11-02 Native design for Duo parameter drawers
- Consulted Apple HIG Materials, Sheets and Adopting Liquid Glass. Replaced yellow custom cards with native grouped Form/Section content and semantic grouped background colors. Native segmented picker, sliders, toggles and all existing parameter bindings remain.
- Local header keeps title and random/done actions contained within the right drawer. Uses system glass/glassProminent buttons on iOS 26+, semantic fallbacks on older systems; outer continuous radius 28pt, 16pt form margins. The scene editor shares the same shell.
- A nested NavigationStack let the Duo runtime hoist title/actions into whole-window chrome, so the final drawer uses a contained header rather than an escaping native navigation bar. Section margins are scoped to this compact panel.
- Final build/install passed. CUA visually checked complete corners and inner group margins and verified scrolling reveals eye parameters; no parameter values changed. User began interacting during final review, so no further UI actions were taken. Screenshot `docs/duo-validation/native-grouped-pet-drawer.png`.

### 2026-11-02 Shared playback in the pet room
- Wall turntable adopts the current song on appearance and when entering pet mode, and follows current-song metadata changes even when the song is outside the crate's browsed playlist. Mode switching does not start playback or replace the queue.
- An external track change cancels an unfinished mount of a different song, preventing its delayed callback from overriding the new track.
- Build/install and diff checks passed. Duo UI verification: classic mode showed 100 Roses by FKJ, song ID 1188554, as playing; switching immediately to pet mode showed the wall player with the same ID. Real artwork and green playing indicator are visible; subsequent queue tracks also updated the wall artwork. Screenshot `docs/duo-validation/shared-now-playing-turntable.png`. This checks shared state and UI, not physical-device audio output.

### 2026-11-03 Portrait pet room without record crate
- Portrait viewport renders the room background without crate, sleeves, record shadows or collision footprint. Cats use the full room width; wall player and room controls remain. Hidden crate cannot receive touch input. Landscape preserves the crate and existing shared room layout.
- Native host supplies room-only configuration to both renderer backends; original vendor files unchanged. Rebuilt bundled runtime and simulator app. Build and diff checks passed; visually verified portrait without crate and rotation back to landscape with crate restored. Screenshot `docs/duo-validation/portrait-pets-without-crate.png`.

### 2026-11-03 Portrait playback controls
- Added a bottom material playback panel only in portrait pet mode: real artwork, song title/artist, previous, play/pause and next. Real hosts use existing queue navigation and shared playback callbacks; horizontal layout unchanged.
- Build/install and diff checks passed. Duo UI: Next selected Like Gold and updated wall artwork; pause changed control label to Play, resume changed it back to Pause. Screenshot `docs/duo-validation/portrait-pet-playback-controls.png`.

### 2026-11-03 Expanded portrait transport layout
- Reworked portrait transport with a wide progress/time row above centered previous/play/next controls. Keeps current title/artist and real cover, adds a menu for the existing song collection; pet/scene controls sit above the transport to avoid overlap. No copied repeat button.
- Progress snapshot and seek callbacks use MusicConnectionManager, including its AVPlayer preview backend and system player. Scrubbing suspends polling updates until release; unknown duration disables the slider.
- Build/install and diff checks passed. Duo UI confirmed real time/duration updating, queue menu showing songs, next-track and pause states syncing with wall player. Direct drag/AX seek verification was inconclusive because live AX IDs changed; seek wiring is compiled but not independently confirmed. Screenshot `docs/duo-validation/portrait-expanded-transport.png`.

### 2026-11-03 Clear transport and grouped song metadata
- Moved the real cover beside the title/artist above the progress row. Removed the transport's material background; all controls sit directly on the room. Kept centered transport and queue button.
- Build/install and diff checks passed. Duo portrait visual check with BIRDS OF A FEATHER confirmed cover and title together and no white panel. Screenshot `docs/duo-validation/portrait-clear-transport.png`.

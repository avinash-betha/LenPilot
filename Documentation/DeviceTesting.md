# Physical device verification checklist

No entries below have been verified on an iPhone. Record device, iOS build, Xcode build, app commit, lens, format, dimensions and thermal state for each run. Start with manual capture/export before auto capture. Use consenting subjects and synthetic/owned scenes. Never use private user photographs in automated tests.

## Build and system integration

- [ ] Build Debug and Release app, secure capture and controls with the actual Apple SDK; fix errors and meaningful warnings.
- [ ] Run portable XCTest, Apple integration and UI suites on a simulator.
- [ ] Provision all three shipping targets with one Apple team and nested bundle identifiers; install on iPhone.
- [ ] First launch, camera permission grant/deny/restrict, Settings recovery and Photos add-only deny/retry.
- [ ] Lock Screen control, Control Center, Action Button and Camera Control launch on compatible hardware.
- [ ] Native shutter hardware event fires once per press and restores system behavior when inactive.
- [ ] Capture multiple photos while locked, authenticate into app, verify import, idempotency and retained files after relaunch.
- [ ] Swipe away the extension; verify handoff lifetime on the actual OS. Attempt app-open cancellation and retry.

## Camera correctness

- [ ] Front/rear and every physical lens: discover, switch, preview, tap focus, focus lock, exposure lock, return to auto.
- [ ] Portrait/landscape left/landscape right, orientation lock and device rotation mid-session; preview, frame analysis, focus points, captured EXIF and exported orientation agree.
- [ ] Mirrored front preview overlays and horizontal movement instructions; captured original remains upright/unmirrored as documented.
- [ ] Aspect-fill top/bottom/side crop and off-center taps produce the expected sensor focus point.
- [ ] Pinch zoom respects bounds; physical lens labels describe observed FOV, not hardcoded model values.
- [ ] Exposure bias, supported ISO/shutter ranges, white balance gain clamps, flash and torch; user overrides persist until reset.
- [ ] Good light vs dim/moving resolution policy: inspect real pixel dimensions and original byte container.
- [ ] JPEG/HEIF, RAW/processed and ProRAW/processed, native DNG export and decoder fallback.
- [ ] Depth-supported configuration, no-depth fallback, unavailable format/lens errors and bracket compatibility.
- [ ] Session interruption by phone call/other camera use; background/foreground and memory warning; no hidden capture.

## Intelligence and advanced workflows

- [ ] Single/full-body portraits, two people, group, selfie, headshot, landscape/nature/beach/sunset, indoor/night, food/product, architecture/documents, pets and moving subjects.
- [ ] Auto scene stability; unknown scenes stay uncertain; manual modes apply without pretending automatic recognition.
- [ ] Tap selection persists for the chosen person, including short loss/reacquisition. No face identity persists after session reset.
- [ ] At least 20 annotated left/right/up/down corrections per orientation and camera; measure sign errors and target improvement.
- [ ] Backlighting, extreme highlights/shadows, plain low-texture scene, clutter and tilted horizon: conservative messages and correct blockers.
- [ ] Auto capture opt-in, ≥700 ms readiness, quality drop during countdown, stale analysis, subject departure, disable/cancel, review/background and cooldown. No premature/duplicate capture.
- [ ] Manual shutter works below recommended quality. Manual timer cancels immediately and does not bypass visible-camera gating.
- [ ] Solo palm hold vs ordinary hand movement, incomplete hand, false detections, voice/haptic confirmation and exit. Test seated/full-body distances and multiple skin tones without appearance scoring.
- [ ] 3/5-shot sequences: preserve alternatives, cancellation after first exposure, ranking and delete one candidate without affecting others.
- [ ] Reference selection, missing pose, portrait/landscape aspect changes, mirrored overlay, local-only memory and removal.
- [ ] Angle scan bounds (24 views), thumbnails, best observed view, wrapped yaw near ±π, pitch return and drift limitations.
- [ ] All pose templates and shot themes; progress persistence, resuming a shot, completed steps and ending a shoot.
- [ ] English and installed Telugu voice behavior; mute, repetition rate, VoiceOver and large Dynamic Type; Reduce Motion.

## Processing, storage and export

- [ ] Full-resolution save with edits, metadata orientation/dimensions and color appearance; original bytes unchanged.
- [ ] Crop/straighten changes dimensions intentionally and avoids empty corners. Document correction requires a confident boundary.
- [ ] Portrait person-mask blur across hair, glasses, occlusion and multiple people; no-mask error allows retry.
- [ ] Natural skin tones under indoor/mixed/daylight; avoid aggressive sharpening, excessive saturation and plastic noise reduction.
- [ ] RAW development uses an installed decoder; original DNG independent of edits and PhotoKit alternate-resource export.
- [ ] Registered low-light/bracket sequences: moving subject rejects merge; static alignment accepts only low residual. Inspect ghosts/edges manually.
- [ ] Low storage preflight, failed render, denied export, repeated save and share; recover original files after failed record commit.
- [ ] History retention affects only exported local captures; unsaved originals survive; explicit history deletion never deletes Photos assets.
- [ ] Preference learning on/off, learned defaults application, reset and local-history deletion are understandable and independent.

## Performance and endurance

- [ ] Instruments: preview FPS, basic/heavy latency p50/p95, camera start, capture latency, processing duration, resident memory/peak and dropped frames.
- [ ] At least a 20-minute session on battery, low-power mode and warm device; 3/5 high-resolution RAW sequences.
- [ ] Memory/thermal adaptations reduce work without blocking preview; high-resolution rendering does not terminate the app.
- [ ] Measure targets rather than assuming 30–60 FPS or <150 ms guidance from design intent.
- [ ] Complete the controlled Camera comparison in ProfessionalBenchmark.md before claiming any quality improvement.

## Additional source-completion tests

- [ ] Smile vs neutral expression, blinks, occluded eyes, one unreliable person in a group, stale inference and cancellation: no premature capture.
- [ ] Leading-line overlays, reflective-label hints and group-overlap corrections against annotated scenes; confirm abstention in unknown scenes.
- [ ] Spatial scan starts only after AVFoundation stops; no photo shutter during AR ownership; resume full-resolution AV capture after AR pause.
- [ ] LiDAR high-confidence depth vs measured distances, portrait/landscape maps, unsupported-depth fallback and foreground warnings.
- [ ] 6DoF return direction in a valid AR coordinate frame, tracking loss and new-session invalidation; no persisted world maps.
- [ ] Identical-reference feature distance, reference replacement/removal, and no persistent biometric data.
- [ ] Weighted exposure fusion operand/brightness test, actual EXIF normalization, motion rejection and embedded-depth mask boundaries.
- [ ] Subject-preserving crop retains all people and abstains for uncertain detections; original files remain intact.
- [ ] Generated plans reject invalid modes/styles, duplicates and unsafe/unbounded text; deterministic fallback remains usable.

# Build and test report

## Windows completion

### Automatic capture and repeated horizon guidance

Clear & steady is now the default automatic goal: it checks reliable essential measurements instead of demanding an uncalibrated aesthetic score of 85. The optional Quality score target retains a configurable threshold. Quality estimates are unchanged. The viewfinder and voice prioritize actual capture waiting conditions, with optional composition tips kept out of the armed capture banner. Focus, exposure, subject visibility/motion, freshness, stability, expression/reference gates and a cancellable countdown remain enforced. Legacy policies decode without losing timing values or customized score targets.

Horizon advice now requires a persistent, confident landscape horizon corroborated by projected gravity. Portrait/indoor/product scenes abstain. Live Vision inference is bounded to a 960-pixel long edge; original source timestamps remain the freshness reference and native photo output is unchanged. Cache expiry and the quality gate share a bounded 0.8-second observation limit; expression/palm triggers retain their stricter 0.5-second limit. Native face-quality values remain ranking estimates rather than a universal 0.55 probability cutoff.

Sixteen additional portable regressions cover measured usable photos below 85, both goals, cancellation, missing/stale measurements, expression/reference requirements, legacy settings, and horizon confidence, gravity and persistence. See [AutoCapture.md](AutoCapture.md) for usage and update instructions. Device latency and capture behavior still require a rebuilt iPhone binary.

### Settings binding correction

A user-supplied Xcode diagnostic identified a SwiftUI type-checking error that syntax-only checks could not detect: `$model.settings.values...` projects a writable binding through the immutable `CameraViewModel.settings` reference. All 26 occurrences across Settings, Personalization, Privacy and Photography Tools now use a local `@Bindable` for the `AppSettings` object and `$settings.values...`. The dependency remains `let`.

The actual AppSettings source and 25 distinct ReferenceWritableKeyPaths compile in the Linux Swift regression harness; settings mutations persist correctly through an immutable owner. Eleven Python project contracts pass, including the invalid-projection guard. A direct SwiftUI binding/persistence integration test is authored for the next Mac run; native integration tests now total ten, plus five UI tests. This correction is not a claim of a completed iOS build.

```powershell
python Tools/check_settings_bindings.py --wsl Ubuntu --swift /home/avinash/.local/share/swiftly/toolchains/6.4.4/usr/bin/swift
```

The remaining source-level modules from the first handoff now have implementation paths, controls and capability fallbacks. See [WindowsCompletion.md](WindowsCompletion.md), [FeatureMatrix.md](FeatureMatrix.md) and the exact [Mac installation guide](MacInstall.md).

| Check | Actual outcome |
|---|---|
| Portable PhotographyCore | Compiled with Linux Swift 6.4.4 in existing WSL Ubuntu; **75 XCTest cases passed, zero failures**, including capture-readiness/horizon regressions, line detection, expression gates, spatial camera-basis geometry, exposure normalization, crop preservation and backward-compatible settings/edits |
| Project contracts | **11 Python tests passed**: settings binding projection, target/intent/source membership, extension embedding, permissions/manifests, fixture pixels and icon |
| Swift syntax | **38 native/extension/test files** parsed by the real Swift frontend; **54 total Swift files** parsed by tree-sitter |
| Mac build script | Bash syntax check passed; actual macOS execution remains pending |
| Project/resources | Five targets and 175 Xcode objects parsed; references, resources, plist/JSON, localization and offline boundaries checked |
| Native tests | Ten Apple integration/performance tests and five UI tests authored; **not executed** |
| Xcode Debug/Release | **Not executed: no Apple SDK or macOS on this host** |
| iPhone camera, Vision/Core Image/ARKit, image quality, latency and battery | **Not verified: physical device required** |
| GitHub Actions | Manual-only workflow supplied; no automatic dispatch or paid compute enabled |

Source completion does not establish Apple SDK type correctness, native filter output correctness or device accuracy. Expressions, semantic geometry, spatial tracking, depth and multi-frame enhancement require annotated device evaluation and threshold tuning. No default-Camera superiority, proprietary Night Mode parity or guaranteed professional result is claimed.

## Reproduce portable checks

The official Swiftly installer downloaded and signature-verified Linux Swift 6.4.4 in the existing Ubuntu distro. It did not modify shell profiles. The compiler is outside the app/repository:

```powershell
wsl.exe -d Ubuntu -- /home/avinash/.local/share/swiftly/toolchains/6.4.4/usr/bin/swift test --package-path /mnt/c/Projects/ai_photographer/Packages/PhotographyCore --scratch-path /home/avinash/.cache/lenspilot-build
python Tools/validate_project.py
python -m unittest discover -s Tools/tests -v
```

Raw portable results are in PortableTestResults.txt. The Linux measurement test is a desktop microbenchmark, not an iPhone latency claim. Python dev dependencies and the Linux toolchain are not embedded in iOS.

## Remaining verification gates

1. On a compatible Mac, run `bash Tools/mac_build.sh --test`; resolve actual Apple SDK/compiler diagnostics and native test failures, then build Release.
2. Sign the app and both extensions with one Apple team, install on iPhone and follow DeviceTesting.md.
3. Check exclusive AVFoundation/ARKit ownership, every lens/format, physical guidance direction, focus/mirroring, interruptions, Lock Screen handoff and cancellation.
4. Calibrate expression/gesture/guidance accuracy, depth masks and exposure fusion with real fixtures. Measure high-resolution memory, thermal load, preview FPS and battery.
5. Perform language/accessibility and release privacy-manifest review, then complete ProfessionalBenchmark.md before making quality comparisons.

The app contains no external AI client, required key, server, account, tracking SDK, user-photo upload or screenshot-based final capture. Original files remain independent of edits. Publishing this source does not certify a production release.

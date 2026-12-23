# Build and test report

## Windows completion

The remaining source-level modules from the first handoff now have implementation paths, controls and capability fallbacks. See [WindowsCompletion.md](WindowsCompletion.md), [FeatureMatrix.md](FeatureMatrix.md) and the exact [Mac installation guide](MacInstall.md).

| Check | Actual outcome |
|---|---|
| Portable PhotographyCore | Compiled with Linux Swift 6.4.4 in existing WSL Ubuntu; **59 XCTest cases passed, zero failures**, including line detection, expression gates, spatial camera-basis geometry, exposure normalization, crop preservation and backward-compatible edits |
| Project contracts | **10 Python tests passed**: target/intent/source membership, extension embedding, permissions/manifests, fixture pixels and icon |
| Swift syntax | **38 native/extension/test files** parsed by the real Swift frontend; **52 total Swift files** parsed by tree-sitter |
| Mac build script | Bash syntax check passed; actual macOS execution remains pending |
| Project/resources | Five targets and 175 Xcode objects parsed; references, resources, plist/JSON, localization and offline boundaries checked |
| Native tests | Nine Apple integration/performance tests and five UI tests authored; **not executed** |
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

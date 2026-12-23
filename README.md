# LensPilot AI

Your Personal AI Photographer. A native, iPhone-only photography application built with SwiftUI, AVFoundation, Vision, Core Motion, Core Image and SwiftData. Minimum deployment target: iOS 18. No backend, accounts, cloud AI, API keys, ads, analytics, paid packages or required model downloads.

The repository contains the application, a portable photography package, a secure Lock Screen camera extension, a Control Center control, tests and original assets. **The iOS binaries have not been compiled on this Windows host. This is an implementation awaiting Apple SDK and physical-device verification, not a certified production release.** See [BuildStatus](Documentation/BuildStatus.md) and the detailed [feature matrix](Documentation/FeatureMatrix.md).

## What is implemented

- Real AVFoundation preview and full-resolution photo output; front/rear physical-lens discovery, focus/AE lock, zoom, exposure bias, manual ISO/shutter/white balance, flash and torch.
- Capability-gated HEIF, JPEG, RAW/ProRAW companion capture, native dimensions, depth delivery and exposure brackets. Camera Control zoom/exposure controls and hardware shutter events.
- Bounded live Vision analysis of people, faces, face quality, body/hand landmarks, animals, saliency, horizon and scene classification. Session-only subject tracking, measured luminance/histograms/detail/clutter, device motion and throttled guidance.
- Explicit auto capture with Clear & steady and optional quality-target goals, an actual waiting-reason banner, continuous readiness checks, stable interval, visible countdown, stale-observation rejection, cancellation and cooldown. Manual timers, bounded 3/5-shot sequences and ranked alternatives. See [Auto capture help](Documentation/AutoCapture.md).
- Reference overlays with measured framing/pose/color similarity, observed-angle sampling with thumbnails and orientation return guidance, pose templates, solo open-palm capture and persistent guided shot lists.
- Original-preserving local capture history; conservative registered frame blending; Core Image editing, optional RAW development, person-mask background blur, document perspective correction, crop and straighten. Before/after, zoom, full-resolution save/share and add-only PhotoKit access.
- Local SwiftData preference statistics and privacy controls; English UI keys and primary Telugu guidance. Optional on-device Foundation Models pose wording, with deterministic templates on all supported devices.

The additional source modules now include bounded line/framing analysis, native smile/open-eye confirmation, feature-print matching, exclusive ARKit/LiDAR spatial scans, depth-assisted masks, weighted exposure fusion, subject-preserving crops and validated creative shot plans. These are confidence-gated implementations awaiting native/device accuracy tests, not universal scene understanding. No quality or performance advantage over Apple's Camera is claimed. See [Windows completion notes](Documentation/WindowsCompletion.md).

For the exact clone, build, signing and installation sequence, use [MacInstall.md](Documentation/MacInstall.md). The repository is [avinash-betha/LenPilot](https://github.com/avinash-betha/LenPilot).

## Open and build on a Mac

Use Xcode with the iOS 18 SDK or newer (Xcode 16+). Use a current stable Xcode that supports the iOS version installed on your iPhone. The source conditionally compiles Foundation Models only when that framework exists in the SDK; it also checks iOS 26 and model availability at runtime. Xcode project format is compatible with Xcode 16. There are no third-party iOS dependencies to fetch.

1. Copy this entire repository to your Mac.
2. Open `LensPilotAI.xcodeproj` and choose the **LensPilotAI** scheme.
3. Allow Xcode to resolve the local `Packages/PhotographyCore` package.
4. Build first for an iPhone Simulator to discover any Apple SDK/compiler diagnostics that cannot be checked on Windows.

```sh
swift test --package-path Packages/PhotographyCore
xcodebuild -project LensPilotAI.xcodeproj -scheme LensPilotAI \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project LensPilotAI.xcodeproj -scheme LensPilotAI \
  -destination 'platform=iOS Simulator,name=YOUR_INSTALLED_IPHONE_SIMULATOR' \
  CODE_SIGNING_ALLOWED=NO test
```

Use `xcrun simctl list devices available` to find an installed simulator. The simulator presents an explicitly labeled synthetic fixture and runs real image analysis on it. It cannot take photographs or verify camera hardware; pressing the shutter explains that requirement.

The manually dispatched `.github/workflows/macos-build.yml` runs portable tests, builds all targets and runs Apple integration/UI tests on a compatible macOS runner. It has **not** been uploaded or executed. It starts only through `workflow_dispatch`; using it is subject to your own GitHub plan and available runner quota. No paid compute was enabled.

## Install on your iPhone

1. In Xcode > Settings > Accounts, add your Apple Account.
2. Copy `Configuration/Local.xcconfig.example` to `Configuration/Local.xcconfig`. Set a unique `LENSPILOT_BUNDLE_PREFIX` and your `DEVELOPMENT_TEAM`. Alternatively configure Signing & Capabilities for **all three shipping targets**. Extension identifiers must keep the main app's prefix.
3. Connect and trust the iPhone. If prompted, enable Settings > Privacy & Security > Developer Mode, restart and confirm.
4. Choose the connected iPhone as the run destination. Press Run and resolve signing prompts in Xcode. A Personal Team may permit local development; Apple controls provisioning limits, expiration and distribution eligibility.
5. Open LensPilot and allow camera access. Photos permission is requested only when saving. No microphone or location permissions are requested.
6. Verify manual capture and export before enabling auto capture. Work through [DeviceTesting](Documentation/DeviceTesting.md).

For Lock Screen/Control Center: first launch the app and grant camera permission, then add the LensPilot camera control using the system's customization UI. Where supported, assign the control/shortcut to the Action Button or select LensPilot in Camera Control launch settings. The secure extension uses its own native camera and session content directory; opening the main app imports captures after authentication. No invented capture entitlement or App Group is required. System registration and signing need physical verification.

## Photography workflow

Open the camera, choose Auto or a manual scene, and follow one instruction at a time. Tap the subject to select/focus; touch and hold to lock focus/exposure. Pinch for digital zoom, or use physical lens buttons to avoid unnecessary digital crop. Tools exposes all scene/composition modes, reference, poses, angles, photoshoots, solo mode, timers, sequences and optional registered blending. Settings includes readiness thresholds and privacy controls.

Automatic capture starts only after an explicit viewfinder opt-in. It turns off on launch, when the camera is hidden, on review or when cancelled. Manual capture is independent of the quality threshold. Solo mode uses an intentional open-palm hold to arm the same guarded countdown; it never silently captures in the background.

Review preserves the original and, where captured, its DNG. Edits are parameters in SwiftData. Small previews render while editing; saving/sharing renders from the original or accepted registered blend at native resolution. Choose RAW development to use the installed Core Image decoder; no decoder resources are downloaded. Crop, straighten and perspective correction intentionally change dimensions. Exports are high-quality JPEG derivatives; captured originals retain their HEIF/JPEG/DNG bytes. Choose Save original / Save enhanced / Save both. Saving an original RAW capture attaches the DNG as an alternate PhotoKit resource.

## Storage and privacy

Captures live under the app's Application Support/Captures directory with file protection and backup exclusion. SwiftData stores small records, edits and preference statistics, never full-resolution images. Temporary references are local. You can delete local history and reset learning from Settings; exported Photos assets are never deleted by this app. Automatic retention removes only already-exported local captures. Unsaved captures remain until explicitly deleted. Failed PhotoKit saves retain local files, and orphaned originals can be recovered into history on launch.

There is no Gemini implementation or API configuration. The final offline architecture override intentionally removes those requirements. No external Core ML weights are necessary: Vision supplies the native models. See [ModelStrategy](Documentation/ModelStrategy.md) before adding any optional model. Foundation Models suggestions are optional, availability-gated and cannot control camera settings.

## Host validation and project regeneration

The generated Xcode project and assets are committed source deliverables; regeneration is not required to build on a Mac. If adding/removing source files, regenerate the project:

```powershell
python -m pip install -r Tools/requirements-dev.txt
python Tools/generate_resources.py
python Tools/generate_localizations.py
python Tools/generate_project.py
python Tools/validate_project.py
python -m unittest discover -s Tools/tests -v
```

These Python checks parse Swift syntax and project configuration, validate target references, permissions, fixture annotations and offline source boundaries. They **do not** compile Swift against Apple SDKs. Generators are deterministic; regenerating bundle plists does not touch private `Local.xcconfig` signing values.

## Troubleshooting

- **Missing local package:** copy the entire `Packages/PhotographyCore` directory with the project. No remote package URL is involved.
- **Missing simulator/runtime:** install an iOS simulator runtime in Xcode Settings and choose a device listed by `simctl`.
- **Compilation error on Mac:** preserve the build log and resolve it before device distribution. The Windows validation is syntax/resource verification only.
- **Signing fails:** verify the same Apple team on the app and both extensions; use a unique bundle prefix and let Xcode manage provisioning. Never commit certificates or provisioning profiles.
- **Permission denied:** enable camera / Add Photos access in iOS Settings and retry. Photo browsing permission is unnecessary for PhotosPicker reference selection.
- **RAW/depth/bracket unavailable:** switch lenses and inspect Debug Settings > Camera diagnostics. Capabilities come from the current session, not the phone's marketing name.
- **Auto capture waits:** inspect Quality measurements. Missing motion, focus/detail, visibility or stale Vision observations block capture. Try better light, stabilize the phone or capture manually.
- **Blur/perspective render fails:** no reliable person mask/document boundary was found. Set blur to zero / turn document correction off and retry.
- **Multi-frame blend rejected:** motion or registration residual was too large. The original is retained; no Night Mode/HDR parity is implied.
- **Local storage fails:** free space, restart and retry. The app does not delete originals to repair a database.

Architecture, algorithms, benchmarking methodology, capability limitations, privacy and outstanding verification are in [Documentation](Documentation/Architecture.md).

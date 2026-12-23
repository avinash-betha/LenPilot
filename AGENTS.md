# LensPilot AI development

Native iPhone-only, iOS 18+, SwiftUI / AVFoundation. The final offline architecture override takes precedence: no cloud inference, networking, accounts, API keys or paid dependencies. Do not substitute a web app.

## Repository contracts
- `Packages/PhotographyCore` owns portable, deterministic algorithms and tests.
- `LensPilotAI` owns Apple-framework integrations and UI. Camera hardware mutations run on its serial queue; Vision and rendering never run on MainActor.
- Never fabricate observations, distance, quality, model outputs or hardware capabilities. Missing metrics stay missing. Simulator fixtures are explicitly labeled.
- Preserve original captures. Render derivatives from original plus adjustment parameters. Do not remove Photos assets.
- Camera runs only in a visible, active scene. Automatic capture requires fresh, sufficiently confident measurements and a cancellable countdown.
- No persistent biometric identifiers; subject IDs exist only within a live session.
- Do not claim a build or hardware test passed without actual execution.

## Commands
- Windows: `python Tools/validate_project.py`; `python -m unittest discover -s Tools/tests -v`.
- macOS: `swift test --package-path Packages/PhotographyCore`; `xcodebuild -project LensPilotAI.xcodeproj -scheme LensPilotAI -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`.
- See Documentation/BuildStatus.md for actual validation and remaining work.

No external models or third-party packages are required. Use public Apple APIs and capability checks. Keep Documentation/FeatureMatrix.md synchronized with real limitations.

## Current handoff
Native source/resources and the five-target Xcode project are generated. PhotographyCore compiled with Linux Swift 6.4.4 in WSL Ubuntu: 75 XCTest cases passed at the completion checkpoint. Eleven Python project contracts passed. Native Swift source syntax parses, but Xcode/native integration/UI/hardware tests remain unrun. Previously missing source modules now include line/group geometry, expression triggers, ARKit/LiDAR scan ownership, feature prints, depth masks, weighted exposure fusion, crop suggestions and structured creative plans. See Documentation/WindowsCompletion.md and MacInstall.md. Do not market source verification as a production/hardware certification.

WSL compiler: `/home/avinash/.local/share/swiftly/toolchains/6.4.4/usr/bin/swift`; use `--scratch-path /home/avinash/.cache/lenspilot-build`. It is not on Windows PATH. Regenerate project source membership after additions with `python Tools/generate_project.py`.

Settings binding rule: never use `$model.settings` because `CameraViewModel.settings` is an immutable dependency. In views, create `@Bindable var settings = model.settings` and bind through `$settings.values`. The settings key-path/persistence regression compiles the real AppSettings source via `Tools/check_settings_bindings.py`; 11 Python project contracts currently pass. Actual SwiftUI integration remains a Mac test.

Automatic capture defaults to Clear & steady with measured essential gates; Quality score target remains optional. Never inflate scores or force capture after a timeout. Preserve explicit expression/reference gates and countdown cancellation. The armed viewfinder/voice must show actual capture status. Horizon advice is landscape-only, confidence/gravity corroborated and persistent. Keep cache/quality observation freshness consistent through AnalysisLimits; expression/palm gates intentionally stay stricter. See Documentation/AutoCapture.md.

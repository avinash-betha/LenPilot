# Architecture

The final offline override is authoritative. There is no networking layer, credential store, authentication, external inference or server. `PhotographyCore` is a local Swift package with Foundation-only value types and deterministic algorithms; it can compile on macOS, Linux and Windows with an appropriate Swift toolchain. SwiftUI and all Apple-specific services live in the app target.

## Execution ownership

| Pipeline | Owner | Work / bounds |
|---|---|---|
| Live preview | AVCaptureVideoPreviewLayer | Native preview independent of inference |
| Camera/device | CameraService serial DispatchQueue | Session transactions, control changes, one retained capture delegate |
| Lightweight measurements | FrameAnalyzer.queue | At most one frame processing; AVFoundation discards late frames; normally 10 Hz |
| Heavy observations | Separate serial Vision queue | At most one in-flight job; no unbounded Task per frame; normally 3.3 Hz, classification 0.83 Hz |
| Motion | Core Motion OperationQueue + locked snapshot | 30 Hz; bounded 21-sample stability window; 500 ms freshness |
| UI/decisions/capture state | MainActor CameraViewModel | Synchronous decision/state transitions; timer rechecks readiness at 10 Hz |
| High-resolution render | ImageProcessingPipeline actor | Serial GPU-backed Core Image rendering and post-capture analysis |
| Filesystem | CaptureFileStore actor | Atomic writes, storage checks, source preservation, orphan discovery |
| Structured records | MainActor ModelContext | SwiftData capture/adjustment/shot/preference records |

Frame callbacks pass Sendable measurement values. AVFoundation services use a narrow `@unchecked Sendable` boundary with serial mutation and locked observation state. Swift 5 language mode with targeted concurrency checking is intentional for Xcode 16 interoperability. A future strict Swift 6 migration must review this boundary; passing a syntax parser is not concurrency verification.

`CameraServicing` exposes startup/stop/capture and native preview session. The production implementation uses AVFoundation. SimulatorFrameSource is compile-time simulator-only, uses an annotated fixture, runs the actual analysis worker and cannot capture a photo. Its missing hardware motion/focus signals are never replaced with perfect readiness values.

Camera capture retains its delegate until the final AVFoundation callback and resumes its continuation once. RAW plus processed callbacks are combined only at final completion. An in-flight exposed image is saved even if cancellation requests arrive; cancellation prevents remaining sequence exposures. The processing actor never replaces the original file.

## Geometry and observations

Domain coordinates use the upright, unmirrored image with a top-left origin. Vision conversion flips the Y axis. The video-data connection physically rotates buffers to the current interface orientation; Vision therefore receives `.up`. The preview applies the same interface rotation and mirrors only the front preview. Overlays and hit testing use an aspect-fill transform and its inverse; focus taps use AVFoundation's own layer-to-device conversion. Adaptive tracking focus converts the upright subject point to sensor coordinates.

Session IDs are box-overlap matches with a short lost-track grace period and Vision object-tracking fallback. They are neither face recognition nor persistent identity. Lost selected subjects are not silently replaced. The original master request's calibrated 3D position tracking is not inferred from this 2D tracker.

## Lifecycle and availability

Inactive scenes, sheets, review, interruptions and cancellation disarm auto capture. Starting, stopping and lens replacement run on the camera queue; replacement restores the old input if a new one cannot be added. Hardware capabilities are republished after configuration. Manual overrides inhibit adaptive exposure until return-to-auto. The extension declares ExtensionKit's secure capture point, uses hardware capture event interaction and writes exclusively to the system session-content directory. The containing app imports idempotently and invalidates a handoff directory only after durable records exist.

Thermal/low-power sampling reduces analysis rate; sustained device performance, UI orientation, focus coordinates and all camera format combinations need physical testing. Photos use add-only authorization. No video output is recorded, and no microphone input is configured.

## Resources and dependencies

There are no third-party Swift packages. Vision internally uses Apple's installed models; no synthetic model weights are bundled. Optional Foundation Models is conditionally compiled for SDK compatibility, available only on eligible iOS 26+ devices, and used for pose text on request. Generated text is bounded and filtered and cannot issue device commands. Native deterministic templates always exist.

The project generator writes all five targets and their explicit source membership, local Swift package linkage, debug/release configurations, resources, scheme, test host and extension embedding. Secure capture embeds in `Extensions`, the WidgetKit control in `PlugIns`. Signing is user configuration in an ignored xcconfig, not a repository secret.

## Spatial scan and creative-plan additions
SpatialScanService is a separate rear-camera owner. CameraViewModel stops AVFoundation before ARSession.run and pauses AR before restarting photo capture; AR pixels are analysis-only and cannot be saved through the shutter. Reliable AR camera transforms and confidence-filtered LiDAR measurements enrich the bounded angle descriptors. NativeDepthMask reads preserved auxiliary depth for optional portrait processing. FeaturePrintHandle holds only an immutable, session-local reference descriptor. Structured generated plans pass mode/style and text validation before deterministic camera profiles are selected.

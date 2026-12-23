# Algorithms and uncertainty

## Measurements

Basic images are sampled to a longest edge of 160 pixels, measured in normalized sRGB luminance (`0.2126 R + 0.7152 G + 0.0722 B`). A 256-bin histogram supplies mean, standard-deviation contrast, 250–255 highlight fraction and 0–5 shadow fraction. A detected subject region supplies subject and surrounding luminance. A bright surround and dark subject produces a backlighting recommendation, not a physical light-direction estimate.

Laplacian variance, normalized as `clamp(sqrt(variance) * 5)`, is a **thumbnail detail proxy**, not focus certainty or MTF. Smooth surfaces, texture, resizing and noise confound it. Flat images cannot satisfy automatic focus confidence. Absolute Laplacian in low-gradient areas estimates a noise proxy. Edge fraction outside a subject estimates clutter; it does not identify objects or reflections. Mirror pixel differences and luminance mass provide symmetry/balance estimates. These are measurable heuristics with explicitly lower confidence.

Vision supplies human and face rectangles, face landmarks and capture quality, body/hand pose, recognized animals, saliency objects, horizons, native scene labels and object tracking. Only confident points enter skeletons. Classification maps known labels to modes with an unknown fallback and three-observation scene hysteresis. Specialized modes are also manually selectable; choosing a mode is not evidence that the automatic classifier supports that distinction.

## Composition and movement

The selected composition chooses target points, never all rules at once. Thirds, golden, center, symmetry, negative space and diagonal point layouts use measured subject centers; symmetry includes the pixel symmetry signal. Frame-edge crops, full-body clipping and horizon angle affect confidence/blockers. These point-layout styles do not assert semantic understanding of leading lines, natural framing or architectural perspective.

In an unmirrored rear preview, panning right moves a stationary subject left. Recommendations use that inverse relationship; front preview mirroring reverses the horizontal display arrow. Coordinate round trips, mirrored mappings and the pinhole direction model have regression tests. **Physical front/rear camera movement and every interface orientation remain unverified.** Targets/overlays account for aspect-fill cropping. Guidance changes need consistency for 350 ms and an 800 ms display interval unless a priority-90 safety/lighting issue takes precedence. Recommendations expire after 1.2 seconds.

## Quality and capture

Portrait weights: composition 0.2, light 0.2, detail 0.2, stability 0.1, visibility 0.1, background 0.1, face readiness 0.1. Missing metrics are omitted and weights redistributed for the numeric score, but measurement confidence is penalized for incomplete coverage. Non-person scenes do not require facial readiness. A short exponential filter stabilizes the displayed score; **capture uses unsmoothed current measurements and immediate blockers**.

Automatic capture checks active visible camera, fresh basic frame (400 ms default), non-stale relevant Vision observations (500 ms), score >=85, confidence >=0.7, stability >=0.8 for 700 ms, focus/detail, exposure, applicable visibility and subject-motion blockers. Conditions are checked throughout the default one-second countdown. Capturing/processing states prevent duplicates; cooldown defaults to three seconds. Disabling or hiding the camera cancels pending capture. All values are provisional until device calibration. Manual captures bypass quality gating and support optional timers.

Core Motion combines angular velocity and user acceleration into a bounded 21-sample stability estimate. Subject speed uses changes between fresh tracked observations, not repeated boxes on every basic frame. Sports permits subject motion and favors a fast supported exposure duration while preserving ISO/device limits. Device stability remains necessary for auto capture.

Best-shot ranking uses available post-capture Vision/geometry/detail measurements and native iOS 18 image aesthetics where available. It cannot measure capture-time motion from a single still; it does not award missing motion a perfect score. Confidence and blockers affect ranking. Every alternative remains locally available until explicitly deleted or exported-retention cleanup.

## Advanced tools

Reference similarity compares real normalized subject centers, extents, per-subject normalized skeletons (at least four shared joints), mean RGB and brightness. Each mode includes only applicable observations and redistributes missing terms. Results are similarity estimates, not identical lighting, identity transfer or physical perspective recovery.

Angle scans retain at most 24 observed descriptors and 320-pixel thumbnails at >=600 ms intervals, with yaw/pitch and measured quality. Return guidance uses wrapped relative orientation plus a sampled visual overlay. Gyroscope yaw drifts and does not locate a previous camera position. An optional six-degree-of-freedom ARKit scan runs only after AVFoundation releases the camera. Saved poses and reliable camera-basis return guidance are valid only within that AR session. The motion-only fallback still cannot recover position.

Open-palm detection requires four extended fingertips relative to their PIP joints and a confidently detected wrist. It requires a one-second hold and five-second cooldown, then arms guarded capture with a visible countdown. It is an intentional gesture heuristic, not a validated sign-language recognizer. Smile and group-open-eye triggers now use native Core Image face features matched to confident Vision faces, with a 700 ms confirmation interval and reset on blink, missing or stale observations. Confidence is a conservative heuristic bound, not calibrated accuracy. Device evaluation remains mandatory.

Pose correction uses confident shoulder/subject geometry; template suggestions are labeled creative instructions. Face shape, attractiveness, skin color and identity are not scored. Native absolute depth can supply a scene-wide median after capture; relative/uncalibrated data does not produce exact meters. An exclusive ARKit scan now samples high-confidence LiDAR pixels and compares subject/background medians where supported. Normal photo mode retains its native AVFoundation pipeline.

## Enhancement

Core Image uses conservative exposure/highlight/shadow, color, vibrance, noise, luminance sharpening and tone-curve adjustments. Portrait saturation is limited to protect natural tones. Person segmentation supplies an optional softened mask for background blur. No face or body reshaping is performed. A confident detected quadrilateral permits explicit document perspective correction. RAW development uses CIRAWFilter and its installed decoder; no decoder download occurs.

Registered blending uses bounded 3/5-frame sequences or exposure brackets, translational registration on 800-pixel samples, a translation limit of eight sample pixels, exposure normalization for brackets and a normalized difference residual below 0.045. Uncertain alignment/motion rejects the merge and retains originals. Accepted frames receive exposure-metadata normalization and clipping-aware per-pixel weighted fusion with tone adjustment. A numerical radiance preflight rejects fully clipped or invalid samples. This is **not a calibrated radiometric HDR reconstruction, optical-flow merger or Apple's Night Mode**, and its quality remains unbenchmarked. Full-resolution buffers are processed serially; 48 MP memory/thermal limits must be measured on device.

Reference matching additionally uses session-only native Vision feature-print distance; lower is closer. The exp(-distance) UI similarity scale is heuristic and not a probability. Hough line/convergence and border-edge measurements provide bounded structure evidence; reflective-surface hints appear only for actual high-confidence native classification labels. Native embedded depth may supplement the person mask when absolute depth quality, focus separation and image alignment are sufficient. Subject-preserving crop suggestions abstain when any subject is uncertain.

Reference framing guidance overrides the ordinary composition target only for compatible image aspect ratios. Incompatible aspect ratios abstain from framing scores/arrows and block automatic reference-framing capture; manual capture and pose/color/visual comparisons remain available. Dedicated regression tests cover this distinction.

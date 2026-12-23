# Professional photography benchmark protocol

**No comparative results have been collected. There is no supported claim that LensPilot produces better photographs than the default iPhone Camera.** This document is a reproducible evaluation plan.

Use the same physical iPhone, iOS version, lens/FOV, framing, capture distance, scene illumination and output dimensions. Record battery, temperature, stabilizing support and compression. Compare default Apple Camera, LensPilot original and LensPilot enhanced separately; RAW comparisons require matching development and tone mapping. Randomize capture order to reduce lighting/thermal bias. Obtain consent from human subjects. Keep benchmark originals local unless separately authorized.

## Scene matrix

For daylight portraits, indoor portraits, low light, night, moving subjects, landscape, groups, backlighting, macro, food and architecture, collect at least 10 matched capture sets across at least three lighting conditions where applicable. Use a tripod/static chart for objective metrics and a second handheld set for realistic capture success. Do not pool motion and static scene results. Add multiple subject positions/orientations, plain textures, patterned backgrounds and deliberate highlight/shadow challenges.

| Metric | Method | Report |
|---|---|---|
| Sharpness | Controlled slanted-edge chart / MTF50 with equal native crop, no upscaling | Median and distribution by lens/scene |
| Noise | Repeated flat gray patches at fixed exposure, luminance/chroma standard deviation | Signal/noise vs tone, not just global image variance |
| Exposure | Matched gray target and clipped-pixel fractions in comparable color space | Mean patch error, highlights and shadows |
| Shadow detail | Step wedge / fine details in dark patches | Resolvable steps and noise |
| Color accuracy | Calibrated color chart under documented illuminant and white balance | Delta E with conversion/calibration described |
| Motion blur | Repeatable moving target, known capture timing and matching crop | Edge spread, successful sharp captures / attempts |
| Focus | Repeated near/far target transitions | In-focus success rate and settle latency |
| Composition/guidance | Annotated target boxes/horizon before and after each instruction | Target error reduction, sign-error rate, uncertainty/abstention |
| Auto capture | Labeled ready/not-ready intervals and visible opt-in | Precision, recall, premature and duplicate capture counts |
| Processing | Instruments signposts or monotonic event timestamps | p50/p95/p99, first-frame/start/export latency |
| Battery/thermal | Matched 20-minute workload, battery state and ambient temperature | Energy log, battery delta and thermal transitions |

## Human evaluation

Use blinded, randomized pairs at matched display size on a calibrated or consistently configured display. Ask photographers and ordinary users to rate natural color/skin, detail, noise, highlight/shadow handling, halos, ghosting, background blur edges, composition and overall preference. Do not label the app/processing method until after scoring. Report rater counts, scene counts, agreement, confidence intervals and unfavorable cases as well as wins.

## Acceptance criteria and records

Before setting thresholds, collect a pilot dataset and preregister the chosen thresholds. A movement instruction must reduce annotated target error without contradictory direction. Auto capture must not fire in any background/permission-denied/cancelled/processing interval. No single headline quality score should conceal a worse motion-blur or skin-tone result. Archive raw logs, scene annotations, capture settings, originals/derivatives and evaluation scripts with the run's commit. A failed or rejected merge is a fallback event, not an improved HDR result.

Use `Documentation/benchmark-template.csv` for result inventory; leave measurement fields blank until observed. Synthetic unit fixtures validate math and file paths, not professional photographic quality.

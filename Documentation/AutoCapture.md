# Taking a photograph with automatic capture

In Settings > Capture readiness, select **Clear & steady**. Return to the viewfinder, choose Portrait for a person or Landscape for scenery, then enable **AUTO CAPTURE**. Keep the subject visible, use even light, tap the subject to focus if needed, and hold the phone still. The default requires 0.7 seconds of continuous readiness, then a visible one-second countdown. Press **Cancel capture** to stop it. Opening another screen or backgrounding the app disarms automatic capture.

The banner and spoken instructions report the actual waiting condition while automatic capture is armed. Aesthetic composition, background and pose suggestions do not conceal that condition. A usable photograph can capture below 85 points in Clear & steady; the displayed quality estimate is never increased to make this happen. This mode still requires reliable measurements, sufficient visible detail, usable light, subject framing, motion stability and fresh observations. A focus, motion, exposure, lost-subject or stale-frame failure resets the stable interval and countdown. There is no timeout that forces a photograph.

**Quality score target** additionally waits for the quality threshold selected in Settings. It can keep waiting when aesthetic estimates remain below that target. Existing customized thresholds are preserved in this mode during migration; the previous default of 85 migrates to Clear & steady. Other saved timing and confidence values are retained. Group/couple capture requires a native face-readiness observation for every person. Smile/open-eye triggers and reference compatibility remain additional requirements when selected.

Horizon advice is optional. It applies only to Landscape, Nature, Beach and Sunset, needs a confident Vision horizon that agrees with gravity-based device level, and requires a persistent tilt greater than about 3.4 degrees. Portraits, food, products and indoor scenes do not receive horizon instructions. Pointing the phone almost straight down or up makes the gravity level undefined; the app abstains. Clear & steady does not require a detected horizon or saliency box for a whole-scene photograph.

If the app waits:

- **Focus is adjusting / tap your subject:** tap a detailed part of the subject, add light and let autofocus settle.
- **Find more even light / turn toward the light:** move out of strong backlight or dark areas.
- **Hold steady:** brace your elbows or use a stable support; allow the subject to settle.
- **Camera updates:** hold the framing while observations refresh. If persistent, stop/reopen the camera. Debug builds expose actual Vision latency, capture state and waiting reason under Settings > Camera diagnostics.
- **Face or expression readiness:** keep faces large and unobstructed. Select the normal quality trigger if you do not need a confirmed smile/open-eye trigger.
- **Below your target:** adjust framing, change the selected threshold, or choose Clear & steady.

Manual shutter capture remains available. It uses the native photo output and bypasses the automatic quality gate.

## Install the update on an existing Mac checkout

```sh
cd /path/to/LenPilot
git pull --ff-only origin main
open LensPilotAI.xcodeproj
```

Select the LensPilotAI scheme and your connected iPhone, then choose Product > Run (Command-R). For first-time build, signing and installation, follow [MacInstall.md](MacInstall.md).

## Verification boundary

The regression suite exercises real quality-engine output from labeled synthetic pixels, both capture goals, countdown cancellation and duplicate prevention, stale observations, missing measurements, legacy settings, horizon confidence/persistence and gravity level geometry. Live Vision analysis now bounds inference input to a 960-pixel long edge while preserving aspect ratio and the original source timestamp. Photo output remains full resolution. This Windows/WSL verification does not establish native iPhone performance or image quality; the updated binary needs Xcode and physical-device testing.

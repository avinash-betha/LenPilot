# Camera capabilities

All values come from the active capture device/output. iPhone 17 Pro Max is the intended primary test device, not a condition used to manufacture specifications.

| Capability | Discovery / implementation | Fallback |
|---|---|---|
| Physical lenses | AVCaptureDevice.DiscoverySession, position, device type and field of view | Present only discovered devices |
| Native dimensions | activeFormat.supportedMaxPhotoDimensions | Use available native dimension; no upscaling |
| Quality | AVCapturePhotoOutput + quality prioritization | Brackets use balanced quality |
| HEIF | availablePhotoCodecTypes contains HEVC | JPEG |
| RAW / ProRAW | availableRawPhotoPixelFormatTypes and AppleProRAW support | Formats omitted / typed unsupported-format error |
| Processed RAW companion | Raw photo settings plus processed JPEG | DNG stays independent of edits |
| RAW development | Installed CIRAWFilter decoder | Edit processed companion; no remote decoder fetch |
| Depth | isDepthDataDeliverySupported and enablement | Person segmentation for optional blur; no exact distance |
| Exposure bracket | maxBracketedCapturePhotoCount >=3 | Ordinary single capture |
| Manual exposure/WB | Supported mode checks, active-format min/max ISO/durations/gains | Native continuous auto |
| Zoom | min/max available zoom factors, bounded to <=8 for UI | Native lens selector |
| Camera Control | supportsControls + canAddControl, zoom and exposure system sliders | Onscreen controls |
| Hardware shutter | AVCaptureEventInteraction | Onscreen shutter |
| Lock Screen / Action Button | CameraCaptureIntent in all three targets, secure capture extension + WidgetKit control | App and Shortcuts launch |

The lens advisor recommends a physical field of view for portrait/wide group framing only when evidence is sufficient. It does not infer sensor sensitivity from lens names and does not oscillate automatically between lenses. Switching is explicit. Native automatic exposure/white balance remain preferred unless the user overrides them or a measured sports/highlight profile applies.

Capture resolution chooses a discovered suitable smaller native maximum in dim/moving scenes; the maximum-resolution option uses the largest supported dimension in favorable scenes. The active photo format may expose fewer dimensions than hardware marketing specifications. The app does not force an undocumented high-megapixel pipeline. Resolution, RAW + processed, flash, depth and bracket combinations must be validated per lens/OS on a physical iPhone.

The secure extension is a separate, limited quick-capture experience using the same camera implementation. It does not expose the full editor, gallery or pose workflow while locked; authentication and handoff open those features in the main app. Apple's private Camera processing, proprietary Night Mode, persistent system-camera overlays and invisible background capture are not available or represented as implemented.

Optional spatial scan mode now runs an exclusive ARWorldTrackingConfiguration after stopping AVFoundation. Native scene-depth support is queried before requesting LiDAR; high-confidence samples supply subject/background estimates. Full-resolution photo capture is disabled until AR pauses and AVFoundation resumes. Embedded native depth can also assist editor masks; uncertain or incompatible maps fall back to person segmentation.

# API references consulted

Implementation is based on public APIs. Apple SDK compilation remains necessary; documentation review is not an SDK build.

- [AVCam architecture, preview, session/capture lifecycle](https://developer.apple.com/documentation/avfoundation/avcam-building-a-camera-app)
- [Camera device formats and native photo dimensions](https://developer.apple.com/documentation/avfoundation/avcapturedevice/format/supportedmaxphotodimensions)
- [Swift supported flash modes](https://developer.apple.com/documentation/avfoundation/avcapturephotooutput/supportedflashmodes-1n6nm)
- [Bracket capture](https://developer.apple.com/documentation/avfoundation/capturing-a-bracketed-photo-sequence)
- [Camera Control zoom slider](https://developer.apple.com/documentation/avfoundation/avcapturesystemzoomslider)
- [Camera Control exposure slider](https://developer.apple.com/documentation/avfoundation/avcapturesystemexposurebiasslider)
- [Hardware capture event interaction](https://developer.apple.com/documentation/avkit/avcaptureeventinteraction)
- [Vision classification](https://developer.apple.com/documentation/vision/vnclassifyimagerequest)
- [Body pose joint names](https://developer.apple.com/documentation/vision/vnhumanbodyposeobservation/jointname)
- [Object tracking](https://developer.apple.com/documentation/vision/vntrackobjectrequest)
- [Horizon detection](https://developer.apple.com/documentation/vision/vndetecthorizonrequest)
- [Native image aesthetics](https://developer.apple.com/documentation/vision/calculateimageaestheticsscoresrequest)
- [Native aesthetics score range](https://developer.apple.com/documentation/vision/imageaestheticsscoresobservation/overallscore)
- [Luminance sharpening](https://developer.apple.com/documentation/coreimage/cisharpenluminance)
- [Installed RAW decoder](https://developer.apple.com/documentation/coreimage/cirawfilter)
- [Creating a camera experience for the Lock Screen](https://developer.apple.com/documentation/lockedcameracapture/creating-a-camera-experience-for-the-lock-screen)
- [Locked capture session content and authenticated app launch](https://developer.apple.com/documentation/lockedcameracapture/lockedcameracapturesession)
- [Capture handoff updates](https://developer.apple.com/documentation/lockedcameracapture/lockedcameracapturemanager)
- [CameraCaptureIntent](https://developer.apple.com/documentation/appintents/cameracaptureintent)
- [ControlWidgetButton](https://developer.apple.com/documentation/widgetkit/controlwidgetbutton)
- [Foundation Models availability and on-device generation](https://developer.apple.com/documentation/foundationmodels/generating-content-and-performing-tasks-with-foundation-models)
- [Swift Linux toolchain installation](https://www.swift.org/install/linux/)

Additional integration cross-check: [secure capture ExtensionKit registration and embedding](https://naturalcam.solutionforest.net/tutorials/camera-control-lock-screen-ios). Source snippets are not copied wholesale; symbol names, bundle keys and standard API usage inform the native implementation.

Additional source-completion references:
- [Native smile/eye features](https://developer.apple.com/documentation/coreimage/cifacefeature)
- [ARKit native scene depth and capability checks](https://developer.apple.com/documentation/arkit/arframe/scenedepth)
- [Vision feature-print distance](https://developer.apple.com/documentation/vision/vnfeatureprintobservation/computedistance(_:to:))
- [Embedding native photo depth](https://developer.apple.com/documentation/avfoundation/avcapturephotosettings/embedsdepthdatainphoto)
- [Orienting native depth](https://developer.apple.com/documentation/avfoundation/avdepthdata/applyingexiforientation(_:))
- [Core Image divide blend operand order](https://developer.apple.com/documentation/coreimage/cifilter-swift.class/divideblendmode())
- [Current Xcode/macOS/device compatibility](https://developer.apple.com/xcode/system-requirements)
- [Developer Mode on iPhone](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)

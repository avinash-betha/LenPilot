# Build and install LensPilot AI on your iPhone

The repository is [avinash-betha/LenPilot](https://github.com/avinash-betha/LenPilot). **Windows checks do not establish an iOS build.** The first Mac build is an essential verification step; do not skip compiler diagnostics or assume hardware tests passed.

## 1. Prepare the Mac

Install full **Xcode** from the Mac App Store or Apple's developer downloads. Launch it once, accept the license, and install the iOS platform when prompted. Choose a stable Xcode that supports your Mac's macOS and your iPhone's installed iOS. Check [Apple's current compatibility table](https://developer.apple.com/xcode/system-requirements) instead of assuming an old Xcode can install to a newer iPhone.

For an iPhone 17 Pro Max running iOS 26, use Xcode 26 or a newer compatible stable version. If the phone has been upgraded beyond that, use the corresponding supported Xcode. The app deployment target remains iOS 18; that does not make an old Xcode compatible with every newer device OS.

Open Terminal and select the full Xcode installation (change the path only if you installed Xcode elsewhere):

```sh
sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -runFirstLaunch
xcodebuild -version
```

## 2. Clone and build without signing

```sh
mkdir -p ~/Projects
cd ~/Projects
git clone https://github.com/avinash-betha/LenPilot.git
cd LenPilot
bash Tools/mac_build.sh
```

The script runs portable Swift tests, resolves the **local** Swift package and builds the application plus both extensions for an iPhone simulator. It uses no CocoaPods, Homebrew packages, paid services or external model downloads.

To run native integration and UI tests, first install an iPhone simulator runtime from Xcode > Settings > Components (called Platforms in some versions), then run:

```sh
bash Tools/mac_build.sh --test
```

The test script selects an installed iPhone automatically and writes results under `build/`. If it reports a compiler or test failure, resolve it before installation; Windows has not type-checked Apple framework code. For additional Release coverage:

```sh
xcodebuild -project LensPilotAI.xcodeproj -scheme LensPilotAI \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath build/ReleaseDerivedData CODE_SIGNING_ALLOWED=NO build
```

## 3. Configure your Apple signing account

```sh
open LensPilotAI.xcodeproj
```

1. In Xcode > Settings > Accounts, press **+**, choose Apple Account and sign in.
2. In the project navigator, select the blue **LensPilotAI** project.
3. Select target **LensPilotAI** > Signing & Capabilities. Check **Automatically manage signing** and choose your team (your Personal Team is sufficient when Apple permits this local development configuration).
4. Set a unique bundle ID, for example `com.avinashbetha.lenspilot`. The bundle identifier is a signing identifier, not the GitHub repo name.
5. Repeat for **LensPilotCapture** and **LensPilotControl**, using the **same team** and identifiers `com.avinashbetha.lenspilot.capture` and `com.avinashbetha.lenspilot.control`.
6. For a repeatable local configuration, create `Configuration/Local.xcconfig` from the example and put your actual Team ID in it:

```sh
cp Configuration/Local.xcconfig.example Configuration/Local.xcconfig
open -a TextEdit Configuration/Local.xcconfig
```

Its contents should be:

```xcconfig
LENSPILOT_BUNDLE_PREFIX = com.avinashbetha.lenspilot
DEVELOPMENT_TEAM = YOUR_ACTUAL_APPLE_TEAM_ID
```

Find/copy the Team ID from your selected signing team in Xcode or your Apple developer account. Do not literally leave the placeholder in the file. If you use the xcconfig, clear conflicting per-target bundle/team overrides in Xcode so the configuration controls all targets. This file is Git-ignored. No certificates, private keys, passwords or provisioning profiles belong in Git.

Apple controls Personal Team limits, provisioning expiration and extension eligibility. If Xcode reports a provisioning restriction, read that diagnostic rather than purchasing a subscription automatically. Local development and App Store/TestFlight distribution have different account requirements.

## 4. Connect the iPhone and enable Developer Mode

1. Connect the iPhone to the Mac with a data-capable cable and unlock it.
2. Tap **Trust This Computer** on the iPhone and enter its passcode if requested.
3. Open Xcode > Window > Devices and Simulators. Select the iPhone and wait for preparation to finish.
4. On the iPhone, open Settings > Privacy & Security > **Developer Mode**, switch it on, restart, then confirm **Turn On** after restart. If the switch is absent, connect through Xcode first and check again. See [Apple's Developer Mode instructions](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device).

## 5. Build and run on the phone

1. In Xcode's toolbar choose scheme **LensPilotAI**, and choose your connected iPhone as the run destination. Do not choose an extension scheme or generic “Any iOS Device”.
2. Press **Cmd+B** to build. Fix any signing/compiler errors shown in the Issue navigator.
3. Press **Cmd+R** to install and launch. Allow any Xcode permission/developer prompts. If iOS explicitly requests developer trust, follow the named developer entry under Settings > General > VPN & Device Management.
4. In LensPilot, press **Open my camera** and allow camera access.
5. Take a manual JPEG/HEIF photograph, review it, and save it. Allow **Add Photos** access when prompted. Confirm the original and enhanced image in Photos before trying RAW or automatic capture.

There is no app login, Gemini key, backend URL, microphone permission or location permission to configure.

## 6. Enable optional launch shortcuts

After the first unlocked launch and camera permission grant:

- **Control Center:** open Control Center's editing UI, choose Add a Control and find LensPilot camera.
- **Lock Screen:** customize the Lock Screen and replace a supported bottom control with LensPilot's camera control.
- **Action Button:** choose LensPilot's Open Camera shortcut/control through the system Action Button settings where supported.
- **Camera Control:** in Settings > Camera > Camera Control, select LensPilot in the launch-camera selector when the OS registers it. Inside LensPilot the supported system zoom/exposure sliders and hardware shutter are available.

These integrations require actual device/OS verification. The secure extension captures locally while locked; **Open app** authenticates and imports its photos for review. No special invented capture entitlement or App Group is required.

## 7. Verify the remaining physical behavior

Follow [DeviceTesting.md](DeviceTesting.md). Prioritize front/rear focus and arrow directions, every lens/format, interrupted/background sessions, auto countdown cancellation, smile/gesture false triggers, spatial scan camera ownership and low-light blends. ARKit scan mode is a separate camera owner: finish it and return to photo mode before using the full-resolution shutter. Spatial tracking works only while the same AR session remains valid; LiDAR distance is unavailable on unsupported devices.

The optional creative plan generator needs an available **on-device** Apple Intelligence model on a supported iOS version. Deterministic templates remain available without it. Installed Telugu voices vary by device; English fallback text does not mean a Telugu voice has been installed.

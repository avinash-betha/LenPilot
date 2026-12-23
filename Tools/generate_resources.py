"""Generate original project-owned icon and annotated synthetic fixtures. Requires Pillow."""
from pathlib import Path
import json
import math
import plistlib
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]

def write(path, value):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(value, bytes):
        path.write_bytes(value)
    else:
        path.write_text(value, encoding="utf-8")

def plist(path, value):
    write(path, plistlib.dumps(value, sort_keys=False))

def generate():
    assets = ROOT / "LensPilotAI/Resources/Assets.xcassets"
    write("LensPilotAI/Resources/Assets.xcassets/Contents.json", json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2))
    icon_dir = assets / "AppIcon.appiconset"
    icon_dir.mkdir(parents=True, exist_ok=True)
    icon = Image.new("RGB", (1024, 1024), (13, 19, 21))
    d = ImageDraw.Draw(icon)
    d.ellipse((205, 205, 819, 819), outline=(159, 218, 178), width=9)
    d.ellipse((244, 244, 780, 780), outline=(54, 84, 69), width=3)
    for i in range(6):
        angle = i * math.pi / 3 - math.pi / 6
        def polar(radius, theta):
            return (512 + radius * math.cos(theta), 512 + radius * math.sin(theta))
        points = [polar(235, angle), polar(235, angle + math.pi / 3), polar(105, angle + math.pi * 0.8), polar(105, angle + math.pi / 3)]
        d.polygon(points, fill=(165 + i * 6, 226 + i * 4, 181 + i * 5))
    for x, y, sx, sy in [(110,110,1,1), (914,110,-1,1), (110,914,1,-1), (914,914,-1,-1)]:
        d.line([(x, y + sy*75), (x,y), (x+sx*75,y)], fill=(205,237,217), width=11)
    icon.save(icon_dir / "AppIcon.png")
    (icon_dir / "Contents.json").write_text(json.dumps({"images": [{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}, indent=2), encoding="utf-8")

    scene = Image.new("RGB", (600, 800), (66, 85, 83))
    p = ImageDraw.Draw(scene)
    for y in range(800):
        p.line((0,y,600,y), fill=(int(48+y/40), int(66+y/35), int(72+y/50)))
    p.rectangle((40,60,270,500), fill=(151,180,172))
    p.line((155,60,155,500), fill=(70,91,87), width=8)
    p.line((40,260,270,260), fill=(70,91,87), width=8)
    p.polygon([(0,580),(600,530),(600,800),(0,800)], fill=(94,77,59))
    p.rounded_rectangle((295,365,480,640), radius=60, fill=(135,151,130))
    p.ellipse((320,240,450,370), fill=(213,186,150))
    p.arc((312,228,458,365), 175, 365, fill=(40,39,36), width=18)
    p.line((310,630,300,780), fill=(44,48,51), width=52)
    p.line((442,630,465,780), fill=(44,48,51), width=52)
    p.rectangle((15,15,585,50), fill=(12,18,18))
    p.text((30,25), "SYNTHETIC TEST FIXTURE / NOT A CAMERA", fill=(198,239,206))
    fixture_dir = ROOT / "Tests/TestFixtures"
    fixture_dir.mkdir(parents=True, exist_ok=True)
    scene.save(fixture_dir / "portrait-geometry.png")
    resource_dir = ROOT / "LensPilotAI/Resources"
    scene.save(resource_dir / "SimulatorScene.png")
    image_set = assets / "SimulatorScene.imageset"
    image_set.mkdir(parents=True, exist_ok=True)
    scene.save(image_set / "SimulatorScene.png")
    (image_set / "Contents.json").write_text(json.dumps({"images":[{"idiom":"universal","filename":"SimulatorScene.png"}],"info":{"author":"xcode","version":1}}), encoding="utf-8")
    for name, color in [("highlight-clipping",(255,255,255)),("shadow-clipping",(0,0,0)),("flat-midgray",(118,118,118))]:
        Image.new("RGB", (160,160), color).save(fixture_dir / (name + ".png"))
    sharp = Image.new("RGB", (160,160)); q = ImageDraw.Draw(sharp)
    for y in range(0,160,8):
        for x in range(0,160,8):
            q.rectangle((x,y,x+7,y+7), fill=(220,220,220) if (x+y)//8%2 else (30,30,30))
    sharp.save(fixture_dir / "sharp-checkerboard.png")
    write("Tests/TestFixtures/annotations.json", json.dumps({"license":"CC0-1.0; generated specifically for LensPilot", "fixtures":[
        {"file":"portrait-geometry.png","purpose":"Synthetic viewfinder and geometry; native Vision person detection is not guaranteed", "orientation":"upright", "subjectBox":[0.48,0.29,0.34,0.69]},
        {"file":"highlight-clipping.png","expectedHighlightFraction":1},
        {"file":"shadow-clipping.png","expectedShadowFraction":1},
        {"file":"flat-midgray.png","expectedSharpness":0},
        {"file":"sharp-checkerboard.png","expected":"Greater detail than flat-midgray"}
    ]}, indent=2))

    base = {"CFBundleDevelopmentRegion":"en", "CFBundleExecutable":"$(EXECUTABLE_NAME)", "CFBundleIdentifier":"$(PRODUCT_BUNDLE_IDENTIFIER)",
            "CFBundleInfoDictionaryVersion":"6.0", "CFBundleName":"$(PRODUCT_NAME)", "CFBundleShortVersionString":"$(MARKETING_VERSION)", "CFBundleVersion":"$(CURRENT_PROJECT_VERSION)"}
    camera_reason = "LensPilot uses your camera while the viewfinder is visible to guide and capture photographs on this iPhone."
    orientations = ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
    plist("Configuration/App-Info.plist", base | {"CFBundlePackageType":"APPL", "CFBundleDisplayName":"LensPilot AI", "LSRequiresIPhoneOS":True,
        "NSCameraUsageDescription":camera_reason, "NSPhotoLibraryAddUsageDescription":"Save only the photographs you choose to your Photos library.",
        "UISupportedInterfaceOrientations":orientations, "UILaunchScreen":{}, "UIUserInterfaceStyle":"Dark",
        "UIApplicationSceneManifest":{"UIApplicationSupportsMultipleScenes":False},
        "NSUserActivityTypes":["ai.lenspilot.camera"]})
    plist("Configuration/Capture-Info.plist", base | {"CFBundlePackageType":"XPC!", "CFBundleDisplayName":"LensPilot Camera", "NSCameraUsageDescription":camera_reason,
        "EXAppExtensionAttributes":{"EXExtensionPointIdentifier":"com.apple.securecapture"}, "UISupportedInterfaceOrientations":orientations})
    plist("Configuration/Control-Info.plist", base | {"CFBundlePackageType":"XPC!", "CFBundleDisplayName":"LensPilot Controls", "NSExtension":{"NSExtensionPointIdentifier":"com.apple.widgetkit-extension"}})
    for name in ["LensPilotAI", "LockedCameraCapture", "CameraControl"]:
        path = "LensPilotAI/Resources/PrivacyInfo.xcprivacy" if name == "LensPilotAI" else f"Extensions/{name}/PrivacyInfo.xcprivacy"
        categories = [("SystemBootTime", "35F9.1")]
        if name == "LensPilotAI": categories += [("UserDefaults", "CA92.1"), ("DiskSpace", "E174.1")]
        if name == "CameraControl": categories = []
        plist(path, {"NSPrivacyTracking":False, "NSPrivacyTrackingDomains":[], "NSPrivacyCollectedDataTypes":[],
            "NSPrivacyAccessedAPITypes":[{"NSPrivacyAccessedAPIType":"NSPrivacyAccessedAPICategory"+c, "NSPrivacyAccessedAPITypeReasons":[r]} for c,r in categories]})

if __name__ == "__main__":
    generate()
    print("Generated original icon, synthetic fixtures, bundle plists and privacy manifests.")

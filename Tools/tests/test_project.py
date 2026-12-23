from pathlib import Path
import importlib.util
import json
import plistlib
import unittest
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("validate_project", ROOT/"Tools/validate_project.py")
validator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validator)

class ProjectContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.objects = validator.load_project()["objects"]
        cls.targets = {o["name"]:o for o in cls.objects.values() if o["isa"] == "PBXNativeTarget"}

    def sources(self, target):
        result=[]
        for phase_id in self.targets[target]["buildPhases"]:
            phase=self.objects[phase_id]
            if phase["isa"]=="PBXSourcesBuildPhase":
                result.extend(self.objects[self.objects[b]["fileRef"]]["path"] for b in phase["files"])
        return result

    def test_intent_has_all_three_required_memberships(self):
        for name in ["LensPilotAI","LensPilotCapture","LensPilotControl"]:
            self.assertIn("Extensions/Shared/OpenLensPilotIntent.swift", self.sources(name))

    def test_shortcuts_are_only_in_app(self):
        self.assertIn("LensPilotAI/Application/LensPilotShortcuts.swift", self.sources("LensPilotAI"))
        for name in ["LensPilotCapture","LensPilotControl"]:
            self.assertNotIn("LensPilotAI/Application/LensPilotShortcuts.swift",self.sources(name))

    def test_secure_capture_uses_extensionkit(self):
        self.assertEqual(self.targets["LensPilotCapture"]["productType"],"com.apple.product-type.extensionkit-extension")
        data=plistlib.loads((ROOT/"Configuration/Capture-Info.plist").read_bytes())
        self.assertEqual(data["EXAppExtensionAttributes"]["EXExtensionPointIdentifier"],"com.apple.securecapture")
        self.assertNotIn("NSExtension",data)

    def test_extensions_embed_in_correct_locations(self):
        phases=[self.objects[p] for p in self.targets["LensPilotAI"]["buildPhases"] if self.objects[p]["isa"]=="PBXCopyFilesBuildPhase"]
        by_name={p["name"]:p for p in phases}
        self.assertEqual(by_name["Embed LensPilotCapture"]["dstPath"],"$(CONTENTS_FOLDER_PATH)/Extensions")
        self.assertEqual(int(by_name["Embed LensPilotControl"]["dstSubfolderSpec"]),13)

    def test_widget_has_no_camera_source_dependency(self):
        self.assertFalse(any("/Core/" in source for source in self.sources("LensPilotControl")))

    def test_privacy_manifest_matches_implemented_permissions(self):
        manifest=plistlib.loads((ROOT/"LensPilotAI/Resources/PrivacyInfo.xcprivacy").read_bytes())
        self.assertFalse(manifest["NSPrivacyTracking"])
        self.assertEqual(manifest["NSPrivacyCollectedDataTypes"],[])
        categories={i["NSPrivacyAccessedAPIType"] for i in manifest["NSPrivacyAccessedAPITypes"]}
        self.assertIn("NSPrivacyAccessedAPICategoryUserDefaults",categories)
        self.assertIn("NSPrivacyAccessedAPICategoryDiskSpace",categories)

    def test_icon_is_opaque_1024(self):
        with Image.open(ROOT/"LensPilotAI/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png") as icon:
            self.assertEqual(icon.size,(1024,1024)); self.assertEqual(icon.mode,"RGB")

    def test_fixture_annotations_match_actual_pixels(self):
        fixtures=ROOT/"Tests/TestFixtures"
        data=json.loads((fixtures/"annotations.json").read_text())
        for fixture in data["fixtures"]:
            with Image.open(fixtures/fixture["file"]) as image:
                extrema=image.getextrema()
                if "expectedHighlightFraction" in fixture: self.assertEqual(extrema,((255,255),(255,255),(255,255)))
                if "expectedShadowFraction" in fixture: self.assertEqual(extrema,((0,0),(0,0),(0,0)))
        self.assertEqual((ROOT/"LensPilotAI/Resources/SimulatorScene.png").read_bytes(),(fixtures/"portrait-geometry.png").read_bytes())

    def test_portable_package_does_not_import_apple_only_frameworks(self):
        forbidden=["import SwiftUI","import UIKit","import AVFoundation","import Vision","import CoreImage"]
        for path in ROOT.glob("Packages/PhotographyCore/Sources/**/*.swift"):
            text=path.read_text()
            for module in forbidden: self.assertNotIn(module,text)

    def test_settings_bindings_do_not_project_through_immutable_dependency(self):
        for path in ROOT.glob("LensPilotAI/Features/**/*.swift"):
            text=path.read_text(encoding="utf-8")
            self.assertNotIn("$model.settings",text,str(path))
            if "$settings.values" in text:
                self.assertIn("@Bindable var settings = model.settings",text,str(path))

    def test_all_project_contracts(self):
        self.assertTrue(validator.validate())

if __name__ == "__main__": unittest.main()

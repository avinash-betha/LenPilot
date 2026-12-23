"""Host-available structure/resource/syntax checks. This is NOT an Apple SDK compiler."""
from pathlib import Path
import json
import plistlib
import re
import sys
import xml.etree.ElementTree as ET
from openstep_parser import OpenStepDecoder

ROOT = Path(__file__).resolve().parents[1]

def load_project():
    return OpenStepDecoder.ParseFromString((ROOT/"LensPilotAI.xcodeproj/project.pbxproj").read_text(encoding="utf-8"))

def validate():
    errors = []
    project = load_project()
    objects = project["objects"]
    assert project["rootObject"] in objects
    targets = [o for o in objects.values() if o["isa"] == "PBXNativeTarget"]
    if len(targets) != 5: errors.append("Expected app, secure capture, controls, integration tests and UI tests")
    for identifier, obj in objects.items():
        for field in ["fileRef","productRef","target","targetProxy","productReference","buildConfigurationList","mainGroup","productRefGroup","containerPortal","package"]:
            if field in obj and obj[field] not in objects: errors.append(f"Dangling {field} in {identifier}")
        for field in ["buildPhases","dependencies","children","files","targets","buildConfigurations","packageProductDependencies","packageReferences"]:
            for ref in obj.get(field,[]):
                if ref not in objects: errors.append(f"Dangling {field} item {ref}")
        if obj["isa"] == "PBXFileReference" and obj.get("sourceTree") == "SOURCE_ROOT":
            if not (ROOT/obj["path"]).exists(): errors.append(f"Missing project file {obj['path']}")
    compiled = set()
    for target in targets:
        for phase_id in target.get("buildPhases",[]):
            phase = objects[phase_id]
            if phase["isa"] == "PBXSourcesBuildPhase":
                for build_id in phase["files"]:
                    compiled.add(objects[objects[build_id]["fileRef"]]["path"])
    for path in ROOT.glob("LensPilotAI/**/*.swift"):
        if path.relative_to(ROOT).as_posix() not in compiled: errors.append(f"App source excluded from build: {path}")
    for path in [*ROOT.rglob("*.plist"),*ROOT.rglob("*.xcprivacy")]:
        with path.open("rb") as stream: plistlib.load(stream)
    for path in ROOT.rglob("*.json"):
        if ".git" not in path.parts: json.loads(path.read_text(encoding="utf-8"))
    for path in ROOT.rglob("*.xcscheme"): ET.parse(path)
    native_sources = list(ROOT.glob("LensPilotAI/**/*.swift")) + list(ROOT.glob("Extensions/**/*.swift"))
    for path in native_sources:
        text = path.read_text(encoding="utf-8")
        for pattern in [r"\bURLSession\b",r"\bNWConnection\b",r"\bimport\s+WebKit\b",r"\bAVCaptureMovieFileOutput\b",r"\bfatalError\s*\("]:
            if re.search(pattern,text): errors.append(f"Forbidden application path {pattern}: {path}")
    for plist in ["Configuration/App-Info.plist","Configuration/Capture-Info.plist"]:
        values = plistlib.loads((ROOT/plist).read_bytes())
        if "NSCameraUsageDescription" not in values: errors.append(f"Missing camera permission purpose in {plist}")
        for permission in ["NSMicrophoneUsageDescription","NSLocationWhenInUseUsageDescription","NSPhotoLibraryUsageDescription"]:
            if permission in values: errors.append(f"Unnecessary permission {permission}")
    try:
        from tree_sitter import Language, Parser
        import tree_sitter_swift
        parser = Parser(Language(tree_sitter_swift.language()))
        paths = sorted(ROOT.rglob("*.swift"))
        for path in paths:
            tree = parser.parse(path.read_bytes())
            stack = [tree.root_node]
            while stack:
                node = stack.pop()
                if node.type == "ERROR" or node.is_missing:
                    errors.append(f"Swift syntax: {path.relative_to(ROOT)}:{node.start_point.row+1}:{node.start_point.column+1} ({node.type})")
                stack.extend(node.children)
        print(f"Parsed {len(paths)} Swift files with tree-sitter (syntax only, not type checking).")
    except ImportError:
        errors.append("Install Tools/requirements-dev.txt to run Swift syntax validation")
    if errors:
        for error in errors: print("FAIL:",error)
        return False
    print(f"PASS: {len(targets)} targets, {len(objects)} Xcode objects, source membership, plists, resources, schemes and offline boundaries.")
    print("Xcode compilation, Swift XCTest execution and hardware tests are NOT verified by this command.")
    return True

if __name__ == "__main__": sys.exit(0 if validate() else 1)

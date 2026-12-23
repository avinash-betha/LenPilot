"""Extract deterministic English UI keys and the authored primary Telugu guidance."""
from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[1]

def generate():
    keys = set()
    for path in [*ROOT.glob("LensPilotAI/**/*.swift"), *ROOT.glob("Packages/PhotographyCore/Sources/**/*.swift")]:
        for match in re.finditer(r'"((?:[^"\\]|\\.)*)"', path.read_text(encoding="utf-8")):
            text = match.group(1)
            if "\\(" in text or not text or not text[0].isupper() or text.startswith(("CI", "VN", "AV", "NS", "UI", "Swift", "PhotographyCore")):
                continue
            if re.search(r"[a-z]", text) or text in ["AUTO CAPTURE", "LENSPILOT", "SIMULATED FIXTURE", "ON DEVICE"]:
                keys.add(text.replace("\\n", "\n"))
    keys.update(["Auto", "Full body", "Thirds", "Golden", "Centered", "Symmetry", "Negative Space", "Diagonal"])
    for enum in ["portrait","landscape","night","food","sports","macro","group","couple","headshot","selfie","generic","natural","professional","warm","cool","cinematic","vibrant","monochrome","framing","composition","combined","pose","color","nature","product","casual","fashion","travel"]:
        keys.add(enum.capitalize()); keys.add(enum.upper())
    telugu = {}
    text = (ROOT/"LensPilotAI/Core/Audio/VoiceGuidanceService.swift").read_text(encoding="utf-8")
    for english, translation in re.findall(r'"([^"\n]+)": "([^"\n]+)"', text):
        if any("\u0c00" <= char <= "\u0c7f" for char in translation):
            telugu[english] = translation; keys.add(english)
    authored = json.loads((ROOT/"LensPilotAI/Resources/Localization/te.json").read_text(encoding="utf-8"))
    telugu.update(authored); keys.update(authored)
    for language, mapping in [("en",{k:k for k in keys}), ("te",telugu)]:
        path = ROOT/f"LensPilotAI/Resources/{language}.lproj/Localizable.strings"
        path.parent.mkdir(parents=True,exist_ok=True)
        lines = ["/* English UI / primary Telugu photography guidance. */"]
        lines += [json.dumps(k,ensure_ascii=False)+" = "+json.dumps(v,ensure_ascii=False)+";" for k,v in sorted(mapping.items())]
        path.write_text("\n".join(lines)+"\n",encoding="utf-8")
    print(f"Generated {len(keys)} English localization keys and {len(telugu)} Telugu UI/guidance translations.")

if __name__ == "__main__": generate()

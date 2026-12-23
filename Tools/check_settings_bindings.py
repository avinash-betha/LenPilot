"""Compile actual AppSettings key paths without SwiftUI; also verify settings persistence.

This checks Bindable's ReferenceWritableKeyPath contract, not the complete iOS build.
Windows example: --wsl Ubuntu --swift /path/to/linux/swift
"""
from pathlib import Path
import argparse
import json
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wsl", help="Run the compiler in this WSL distribution")
    parser.add_argument("--swift", default="swift", help="Swift executable, inside WSL when selected")
    args = parser.parse_args()
    paths = set()
    for source in ROOT.glob("LensPilotAI/Features/**/*.swift"):
        text = source.read_text(encoding="utf-8")
        if "$model.settings" in text:
            raise SystemExit(f"Invalid binding through immutable settings dependency: {source}")
        paths.update(re.findall(r"\$settings\.(values(?:\.\w+)+)", text))
    if not paths:
        raise SystemExit("No settings bindings found")

    def compiler_path(path):
        path = Path(path).resolve()
        if args.wsl and path.drive:
            return "/mnt/" + path.drive[0].lower() + path.as_posix()[2:]
        return str(path)

    with tempfile.TemporaryDirectory(prefix="lenspilot-settings-bindings-") as directory:
        package = Path(directory)
        sources = package / "Sources/SettingsBindingCheck"
        sources.mkdir(parents=True)
        shutil.copyfile(ROOT / "LensPilotAI/Application/AppSettings.swift", sources / "AppSettings.swift")
        core = json.dumps(compiler_path(ROOT / "Packages/PhotographyCore"))
        (package / "Package.swift").write_text(
            '// swift-tools-version: 5.10\nimport PackageDescription\n'
            'let package = Package(name: "SettingsBindingCheck", '
            f'dependencies: [.package(path: {core})], '
            'targets: [.executableTarget(name: "SettingsBindingCheck", '
            'dependencies: [.product(name: "PhotographyCore", package: "photographycore")])])\n', encoding="utf-8")
        checks = "\n".join("        requireWritable(\\." + path + ")" for path in sorted(paths))
        (sources / "SettingsBindingCheck.swift").write_text('''import Foundation
import PhotographyCore

@MainActor final class SettingsOwner {
    let settings: AppSettings
    init(settings: AppSettings) { self.settings = settings }
}
@MainActor func requireWritable<T>(_ path: ReferenceWritableKeyPath<AppSettings, T>) {}
@main struct SettingsBindingCheck {
    @MainActor static func main() throws {
''' + checks + '''
        let suite = "LensPilot.BindingRegression." + UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { fatalError("Test suite unavailable") }
        defer { defaults.removePersistentDomain(forName: suite) }
        let object = AppSettings(defaults: defaults)
        let owner = SettingsOwner(settings: object)
        owner.settings[keyPath: \\.values.voice] = true
        owner.settings[keyPath: \\.values.language] = "te"
        owner.settings[keyPath: \\.values.capturePolicy.threshold] = 92
        owner.settings[keyPath: \\.values.format] = .jpeg
        let restored = AppSettings(defaults: defaults)
        precondition(owner.settings === object)
        precondition(restored.values.voice && restored.values.language == "te")
        precondition(restored.values.capturePolicy.threshold == 92 && restored.values.format == .jpeg)
        print("PASS: writable settings key paths and actual AppSettings persistence through an immutable owner")
    }
}
''', encoding="utf-8")
        command = (["wsl.exe", "-d", args.wsl, "--"] if args.wsl else []) + [args.swift, "run", "--package-path", compiler_path(package)]
        if args.wsl:
            # Keep Linux build symlinks off the Windows temporary source directory.
            command += ["--scratch-path", "/tmp/lenspilot-settings-binding-build"]
        result = subprocess.run(command, capture_output=True, text=True, encoding="utf-8")
        print(result.stdout, end="")
        if result.returncode:
            print(result.stderr, end="")
        print(f"Checked {len(paths)} unique settings key paths; compiler exit {result.returncode}.")
        return result.returncode

if __name__ == "__main__":
    raise SystemExit(main())

"""Deterministic native Xcode project; no XcodeGen or external project generator dependency."""
from pathlib import Path
import hashlib
import json
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[1]

def uid(key):
    return hashlib.sha256(key.encode()).hexdigest()[:24].upper()

def q(value):
    return json.dumps(str(value), ensure_ascii=False)

def generate():
    objects = {}
    def add(key, isa, body):
        identifier = uid(key)
        objects[identifier] = "{ isa = " + isa + "; " + body + " }"
        return identifier
    def array(items):
        return "(" + ", ".join(items) + ("," if items else "") + ")"
    files = {}
    def file(path, kind=None):
        if path in files: return files[path]
        ext = Path(path).suffix
        kind = kind or {".swift":"sourcecode.swift", ".xcconfig":"text.xcconfig", ".plist":"text.plist.xml", ".xcprivacy":"text.xml", ".xcassets":"folder.assetcatalog", ".png":"image.png"}.get(ext,"text")
        files[path] = add("file:"+path,"PBXFileReference",f"lastKnownFileType = {q(kind)}; path = {q(path)}; sourceTree = SOURCE_ROOT;")
        return files[path]
    base = file("Configuration/Base.xcconfig")
    package = add("package", "XCLocalSwiftPackageReference", 'relativePath = "Packages/PhotographyCore";')
    root_group, products_group, project = uid("root"), uid("products"), uid("project")
    target_specs = [
        ("LensPilotAI", "application", ".app", "com.lenspilot.ai", "Configuration/App-Info.plist"),
        ("LensPilotCapture", "extensionkit-extension", ".appex", "com.lenspilot.ai.capture", "Configuration/Capture-Info.plist"),
        ("LensPilotControl", "app-extension", ".appex", "com.lenspilot.ai.control", "Configuration/Control-Info.plist"),
        ("LensPilotTests", "bundle.unit-test", ".xctest", "com.lenspilot.ai.tests", None),
        ("LensPilotUITests", "bundle.ui-testing", ".xctest", "com.lenspilot.ai.uitests", None),
    ]
    target_ids = {name: uid("target:"+name) for name,*_ in target_specs}
    products = {}
    for name,typ,ext,_,_ in target_specs:
        product_type = "wrapper.application" if typ == "application" else "wrapper.app-extension" if ext == ".appex" else "wrapper.cfbundle"
        products[name] = add("product:"+name,"PBXFileReference",f"explicitFileType = {q(product_type)}; includeInIndex = 0; path = {q(name+ext)}; sourceTree = BUILT_PRODUCTS_DIR;")
    main_sources = sorted(str(p.relative_to(ROOT)).replace("\\","/") for p in (ROOT/"LensPilotAI").rglob("*.swift"))
    shared = ["Extensions/Shared/OpenLensPilotIntent.swift"]
    camera_sources = sorted(str(p.relative_to(ROOT)).replace("\\","/") for sub in ["Camera", "Vision", "Motion"] for p in (ROOT/"LensPilotAI/Core"/sub).glob("*.swift") if p.name not in ["SimulatorFrameSource.swift", "LensAdvisor.swift"])
    sources = {
        "LensPilotAI": main_sources + shared + ["LensPilotAI/Application/LensPilotShortcuts.swift"],
        "LensPilotCapture": camera_sources + shared + ["Extensions/LockedCameraCapture/LensPilotCaptureExtension.swift"],
        "LensPilotControl": shared + ["Extensions/CameraControl/LensPilotControl.swift"],
        "LensPilotTests": ["Tests/IntegrationTests/AppleIntegrationTests.swift"],
        "LensPilotUITests": ["Tests/UITests/LensPilotUITests.swift"],
    }
    sources["LensPilotAI"] = sorted(set(sources["LensPilotAI"]))
    resources = {
        "LensPilotAI": ["LensPilotAI/Resources/Assets.xcassets", "LensPilotAI/Resources/SimulatorScene.png", "LensPilotAI/Resources/PrivacyInfo.xcprivacy"],
        "LensPilotCapture": ["Extensions/LockedCameraCapture/PrivacyInfo.xcprivacy"],
        "LensPilotControl": ["Extensions/CameraControl/PrivacyInfo.xcprivacy"],
        "LensPilotTests": ["Tests/TestFixtures/flat-midgray.png", "Tests/TestFixtures/sharp-checkerboard.png", "Tests/TestFixtures/highlight-clipping.png"],
        "LensPilotUITests": [],
    }
    language_refs = [file(f"LensPilotAI/Resources/{lang}.lproj/Localizable.strings", "text.plist.strings") for lang in ["en","te"]]
    # Variant children paths are relative to SOURCE_ROOT, preserving localization language names.
    for lang,ref in zip(["en","te"],language_refs):
        objects[ref] = objects[ref][:-2] + f" name = {q(lang)}; }}"
    variant = add("localization", "PBXVariantGroup", f"children = {array(language_refs)}; name = Localizable.strings; sourceTree = '<group>';")
    products_all = list(products.values())
    for name,typ,ext,bundle,info in target_specs:
        source_builds = [add("source:"+name+":"+p,"PBXBuildFile",f"fileRef = {file(p)};") for p in sources[name]]
        resource_builds = [add("resource:"+name+":"+p,"PBXBuildFile",f"fileRef = {file(p)};") for p in resources[name]]
        if name == "LensPilotAI": resource_builds.append(add("localizedBuild", "PBXBuildFile", f"fileRef = {variant};"))
        phases = [add("sources:"+name,"PBXSourcesBuildPhase",f"buildActionMask = 2147483647; files = {array(source_builds)}; runOnlyForDeploymentPostprocessing = 0;")]
        product_dependencies = []
        frameworks = []
        if name in ["LensPilotAI", "LensPilotCapture", "LensPilotTests"]:
            dependency = add("packageProduct:"+name,"XCSwiftPackageProductDependency",f"package = {package}; productName = PhotographyCore;")
            product_dependencies.append(dependency)
            frameworks.append(add("framework:"+name,"PBXBuildFile",f"productRef = {dependency};"))
        phases.append(add("frameworks:"+name,"PBXFrameworksBuildPhase",f"buildActionMask = 2147483647; files = {array(frameworks)}; runOnlyForDeploymentPostprocessing = 0;"))
        phases.append(add("resources:"+name,"PBXResourcesBuildPhase",f"buildActionMask = 2147483647; files = {array(resource_builds)}; runOnlyForDeploymentPostprocessing = 0;"))
        dependencies = []
        depended = ["LensPilotCapture", "LensPilotControl"] if name == "LensPilotAI" else ["LensPilotAI"] if name.endswith("Tests") else []
        for dep in depended:
            proxy = add("proxy:"+name+dep,"PBXContainerItemProxy",f"containerPortal = {project}; proxyType = 1; remoteGlobalIDString = {target_ids[dep]}; remoteInfo = {q(dep)};")
            dependencies.append(add("depends:"+name+dep,"PBXTargetDependency",f"target = {target_ids[dep]}; targetProxy = {proxy};"))
        if name == "LensPilotAI":
            for dep,subfolder,spec in [("LensPilotCapture","$(CONTENTS_FOLDER_PATH)/Extensions",16),("LensPilotControl","",13)]:
                embed = add("embed:"+dep,"PBXBuildFile",f"fileRef = {products[dep]}; settings = {{ ATTRIBUTES = (RemoveHeadersOnCopy,); }};")
                phases.append(add("embedphase:"+dep,"PBXCopyFilesBuildPhase",f"buildActionMask = 2147483647; dstPath = {q(subfolder)}; dstSubfolderSpec = {spec}; files = ({embed},); name = {q('Embed '+dep)}; runOnlyForDeploymentPostprocessing = 0;"))
        configs = []
        for configuration in ["Debug","Release"]:
            suffix = bundle.removeprefix("com.lenspilot.ai")
            settings = {"PRODUCT_NAME":"$(TARGET_NAME)", "PRODUCT_BUNDLE_IDENTIFIER":"$(LENSPILOT_BUNDLE_PREFIX)"+suffix,
                "SWIFT_OPTIMIZATION_LEVEL":"-Onone" if configuration == "Debug" else "-O",
                "DEBUG_INFORMATION_FORMAT":"dwarf" if configuration == "Debug" else "dwarf-with-dsym",
                "SWIFT_ACTIVE_COMPILATION_CONDITIONS":"DEBUG $(inherited)" if configuration == "Debug" else "$(inherited)",
                "GENERATE_INFOPLIST_FILE":"YES" if info is None else "NO",
                "LD_RUNPATH_SEARCH_PATHS":"$(inherited) @executable_path/Frameworks" + (" @executable_path/../../Frameworks" if ext == ".appex" else ""),
                "SKIP_INSTALL":"NO" if name == "LensPilotAI" else "YES",
                "ENABLE_TESTABILITY":"YES" if configuration == "Debug" else "NO"}
            if info: settings["INFOPLIST_FILE"] = info; file(info)
            if name == "LensPilotAI": settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = "AppIcon"
            if ext == ".appex": settings["APPLICATION_EXTENSION_API_ONLY"] = "YES"
            if name == "LensPilotTests": settings |= {"TEST_HOST":"$(BUILT_PRODUCTS_DIR)/LensPilotAI.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/LensPilotAI", "BUNDLE_LOADER":"$(TEST_HOST)"}
            if name == "LensPilotUITests": settings["TEST_TARGET_NAME"] = "LensPilotAI"
            body = " ".join(q(k)+" = "+q(v)+";" for k,v in settings.items())
            configs.append(add("config:"+name+configuration,"XCBuildConfiguration",f"baseConfigurationReference = {base}; buildSettings = {{ {body} }}; name = {configuration};"))
        config_list = add("configs:"+name,"XCConfigurationList",f"buildConfigurations = {array(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;")
        add("target:"+name,"PBXNativeTarget",f"buildConfigurationList = {config_list}; buildPhases = {array(phases)}; buildRules = (); dependencies = {array(dependencies)}; name = {q(name)}; packageProductDependencies = {array(product_dependencies)}; productName = {q(name)}; productReference = {products[name]}; productType = {q('com.apple.product-type.'+typ)};")
    project_configs = [add("projectConfig:"+c,"XCBuildConfiguration",f"buildSettings = {{ CLANG_ENABLE_MODULES = YES; }}; name = {c};") for c in ["Debug","Release"]]
    project_config_list = add("projectConfigs","XCConfigurationList",f"buildConfigurations = {array(project_configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;")
    add("products","PBXGroup",f"children = {array(products_all)}; name = Products; sourceTree = '<group>';")
    add("root","PBXGroup",f"children = {array([*[ref for ref in files.values() if ref not in language_refs], variant, products_group])}; sourceTree = '<group>';")
    add("project","PBXProject",f"attributes = {{ BuildIndependentTargetsInParallel = YES; LastSwiftUpdateCheck = 1600; LastUpgradeCheck = 1600; }}; buildConfigurationList = {project_config_list}; compatibilityVersion = {q('Xcode 14.0')}; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, te, Base,); mainGroup = {root_group}; packageReferences = ({package},); productRefGroup = {products_group}; projectDirPath = {q('')}; projectRoot = {q('')}; targets = {array(target_ids.values())};")
    path = ROOT/"LensPilotAI.xcodeproj/project.pbxproj"
    path.parent.mkdir(parents=True,exist_ok=True)
    project_text = "// !$*UTF8*$!\n{\narchiveVersion = 1;\nclasses = {};\nobjectVersion = 56;\nobjects = {\n"+"\n".join(f"{k} = {v};" for k,v in objects.items())+f"\n}};\nrootObject = {project};\n}}\n"
    path.write_text(project_text.replace("'<group>'", q("<group>")), encoding="utf-8")
    def buildable(name):
        ext = ".app" if name == "LensPilotAI" else ".xctest"
        return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_ids[name]}" BuildableName="{name+ext}" BlueprintName="{name}" ReferencedContainer="container:LensPilotAI.xcodeproj"/>'
    tests = "".join(f'<TestableReference skipped="NO">{buildable(n)}</TestableReference>' for n in ["LensPilotTests","LensPilotUITests"])
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildable("LensPilotAI")}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables>{tests}</Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="NO"><BuildableProductRunnable runnableDebuggingMode="0">{buildable("LensPilotAI")}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildable("LensPilotAI")}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>'''
    scheme_path = ROOT/"LensPilotAI.xcodeproj/xcshareddata/xcschemes/LensPilotAI.xcscheme"
    scheme_path.parent.mkdir(parents=True,exist_ok=True); scheme_path.write_text(scheme,encoding="utf-8")
    print(f"Generated five native targets; {len(main_sources)} app source files; local PhotographyCore package.")

if __name__ == "__main__": generate()

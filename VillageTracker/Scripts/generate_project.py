#!/usr/bin/env python3
"""Generate a dependency-free Xcode project. Safe to run again after adding sources."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "VillageTracker.xcodeproj"
objects = {}

def uid(key):
    return hashlib.sha1(key.encode()).hexdigest()[:24].upper()

def add(key, text):
    identifier = uid(key)
    objects[identifier] = text
    return identifier

def quote(value):
    return json.dumps(str(value), ensure_ascii=False)

def refs(values):
    return "(" + ", ".join(values) + ",)" if values else "()"

def file(path, file_type, *, explicit=False):
    type_key = "explicitFileType" if explicit else "lastKnownFileType"
    return add("file:" + path, f"{{isa = PBXFileReference; {type_key} = {file_type}; path = {quote(path)}; sourceTree = SOURCE_ROOT; }}")

core = sorted((ROOT / "VillageTracker/Core").glob("*.swift"))
shared = sorted((ROOT / "VillageTracker/Shared").glob("*.swift"))
app = sorted((ROOT / "VillageTracker/App").glob("*.swift"))
widget = sorted((ROOT / "VillageTracker/Widget").glob("*.swift"))
ui_tests = sorted((ROOT / "VillageTracker/UITests").glob("*.swift"))
all_sources = core + shared + app + widget + ui_tests
source_refs = {path: file(str(path.relative_to(ROOT)), "sourcecode.swift") for path in all_sources}
assets = file("VillageTracker/Resources/Assets.xcassets", "folder.assetcatalog")
game_data = file("VillageTracker/Core/GameData", "folder")
durations = file("VillageTracker/Core/UpgradeDurations.json", "text.json")
# Copy the binary catalog verbatim. Xcode's plist conversion expands shared images.
upgrade_icons = file("VillageTracker/Core/UpgradeIcons.plist", "file", explicit=True)
icons = [file(str(path.relative_to(ROOT)), "image.png") for path in sorted((ROOT / "VillageTracker/Resources/Icons").glob("*.png"))]
privacy = file("VillageTracker/Resources/PrivacyInfo.xcprivacy", "text.xml")
config_ref = file("VillageTracker/Config/Shared.xcconfig", "text.xcconfig")
config_files = [file("VillageTracker/Config/" + name, "text.plist.xml") for name in ["App-Info.plist", "Widget-Info.plist", "App.entitlements", "Widget.entitlements"]]
products = []
target_ids = {name: uid("target:" + name) for name in ["App", "Widget", "UITests"]}

for target, sources in [("Widget", core + shared + widget), ("App", core + shared + app)]:
    is_app = target == "App"
    product_name = "VillageTracker" if is_app else "VillageTrackerWidget"
    suffix = ".app" if is_app else ".appex"
    product = add("product:" + target, "{isa = PBXFileReference; explicitFileType = " + ("wrapper.application" if is_app else "wrapper.app-extension") + f"; includeInIndex = 0; path = {product_name + suffix}; sourceTree = BUILT_PRODUCTS_DIR; }}")
    products.append(product)
    builds = [add("build:" + target + str(path), f"{{isa = PBXBuildFile; fileRef = {source_refs[path]}; }}") for path in sources]
    source_phase = add("sources:" + target, f"{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {refs(builds)}; runOnlyForDeploymentPostprocessing = 0; }}")
    # Standalone PNG icons avoid actool booting the simulator runtime during
    # device-only builds on this machine. Keep the asset catalog as editable source.
    resources = [privacy, game_data, durations]
    if is_app:
        resources.extend([upgrade_icons, *icons])
    resource_builds = [add("resource:" + target + res, f"{{isa = PBXBuildFile; fileRef = {res}; }}") for res in resources]
    resource_phase = add("resources:" + target, f"{{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = {refs(resource_builds)}; runOnlyForDeploymentPostprocessing = 0; }}")
    framework_phase = add("frameworks:" + target, "{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }")
    phases = [source_phase, framework_phase, resource_phase]
    dependencies = []
    if is_app:
        embed_build = add("embed:Widget", f"{{isa = PBXBuildFile; fileRef = {uid('product:Widget')}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy,); }}; }}")
        embed = add("phase:embed", f"{{isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = \"\"; dstSubfolderSpec = 13; files = ({embed_build},); name = \"Embed App Extensions\"; runOnlyForDeploymentPostprocessing = 0; }}")
        phases.append(embed)
        proxy = add("proxy:widget", f"{{isa = PBXContainerItemProxy; containerPortal = {uid('project')}; proxyType = 1; remoteGlobalIDString = {target_ids['Widget']}; remoteInfo = VillageTrackerWidget; }}")
        dependencies.append(add("dependency:widget", f"{{isa = PBXTargetDependency; target = {target_ids['Widget']}; targetProxy = {proxy}; }}"))
    configurations = []
    for configuration in ["Debug", "Release"]:
        settings = {
            "PRODUCT_NAME": product_name,
            "PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_IDENTIFIER)" + ("" if is_app else ".widget"),
            "INFOPLIST_FILE": "VillageTracker/Config/" + target + "-Info.plist",
            "CODE_SIGN_ENTITLEMENTS": "VillageTracker/Config/" + target + ".entitlements",
            "SKIP_INSTALL": "NO" if is_app else "YES",
            "APPLICATION_EXTENSION_API_ONLY": "NO" if is_app else "YES",
            "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks" + ("" if is_app else " @executable_path/../../Frameworks"),
            "SWIFT_OPTIMIZATION_LEVEL": "-Onone" if configuration == "Debug" else "-Osize",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG" if configuration == "Debug" else "",
        }
        if configuration == "Release":
            settings["SWIFT_COMPILATION_MODE"] = "wholemodule"
            settings["DEPLOYMENT_POSTPROCESSING"] = "YES"
        configs = " ".join(f"{key} = {quote(value)};" for key, value in settings.items())
        configurations.append(add("config:" + target + configuration, f"{{isa = XCBuildConfiguration; baseConfigurationReference = {config_ref}; buildSettings = {{ {configs} }}; name = {configuration}; }}"))
    config_list = add("configlist:" + target, f"{{isa = XCConfigurationList; buildConfigurations = {refs(configurations)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")
    add("target:" + target, f"{{isa = PBXNativeTarget; buildConfigurationList = {config_list}; buildPhases = {refs(phases)}; buildRules = (); dependencies = {refs(dependencies)}; name = {product_name}; productName = {product_name}; productReference = {product}; productType = {quote('com.apple.product-type.application' if is_app else 'com.apple.product-type.app-extension')}; }}")

test_product = add("product:UITests", "{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = VillageTrackerUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }")
products.append(test_product)
test_builds = [add("build:UITests" + str(path), f"{{isa = PBXBuildFile; fileRef = {source_refs[path]}; }}") for path in ui_tests]
test_sources = add("sources:UITests", f"{{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = {refs(test_builds)}; runOnlyForDeploymentPostprocessing = 0; }}")
test_frameworks = add("frameworks:UITests", "{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }")
test_proxy = add("proxy:UITests", f"{{isa = PBXContainerItemProxy; containerPortal = {uid('project')}; proxyType = 1; remoteGlobalIDString = {target_ids['App']}; remoteInfo = VillageTracker; }}")
test_dependency = add("dependency:UITests", f"{{isa = PBXTargetDependency; target = {target_ids['App']}; targetProxy = {test_proxy}; }}")
test_configurations = []
for configuration in ["Debug", "Release"]:
    settings = {
        "PRODUCT_NAME": "VillageTrackerUITests",
        "PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_IDENTIFIER).uitests",
        "GENERATE_INFOPLIST_FILE": "YES",
        "TEST_TARGET_NAME": "VillageTracker",
        "SKIP_INSTALL": "YES",
        "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks @loader_path/Frameworks",
        "SWIFT_OPTIMIZATION_LEVEL": "-Onone" if configuration == "Debug" else "-O",
    }
    configs = " ".join(f"{key} = {quote(value)};" for key, value in settings.items())
    test_configurations.append(add("config:UITests" + configuration, f"{{isa = XCBuildConfiguration; baseConfigurationReference = {config_ref}; buildSettings = {{ {configs} }}; name = {configuration}; }}"))
test_config_list = add("configlist:UITests", f"{{isa = XCConfigurationList; buildConfigurations = {refs(test_configurations)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug; }}")
add("target:UITests", f"{{isa = PBXNativeTarget; buildConfigurationList = {test_config_list}; buildPhases = {refs([test_sources, test_frameworks])}; buildRules = (); dependencies = {refs([test_dependency])}; name = VillageTrackerUITests; productName = VillageTrackerUITests; productReference = {test_product}; productType = \"com.apple.product-type.bundle.ui-testing\"; }}")

groups = []
for name, paths in [("Core", core), ("Shared", shared), ("App", app), ("Widget", widget), ("UITests", ui_tests)]:
    children = [source_refs[path] for path in paths]
    if name == "Core":
        children.extend([game_data, durations, upgrade_icons])
    groups.append(add("group:" + name, f"{{isa = PBXGroup; children = {refs(children)}; name = {name}; sourceTree = \"<group>\"; }}"))
groups.append(add("group:Resources", f"{{isa = PBXGroup; children = {refs([assets, privacy] + icons)}; name = Resources; sourceTree = \"<group>\"; }}"))
groups.append(add("group:Config", f"{{isa = PBXGroup; children = {refs([config_ref] + config_files)}; name = Config; sourceTree = \"<group>\"; }}"))
products_group = add("group:Products", f"{{isa = PBXGroup; children = {refs(products)}; name = Products; sourceTree = \"<group>\"; }}")
main_group = add("group:Main", f"{{isa = PBXGroup; children = {refs(groups + [products_group])}; sourceTree = \"<group>\"; }}")
project_configs = []
for configuration in ["Debug", "Release"]:
    project_configs.append(add("projectconfig:" + configuration, f"{{isa = XCBuildConfiguration; baseConfigurationReference = {config_ref}; buildSettings = {{}}; name = {configuration}; }}"))
project_config_list = add("projectconfiglist", f"{{isa = XCConfigurationList; buildConfigurations = {refs(project_configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }}")
project_id = add("project", f"{{isa = PBXProject; attributes = {{ BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 2650; TargetAttributes = {{ {target_ids['App']} = {{CreatedOnToolsVersion = 26.5; SystemCapabilities = {{com.apple.ApplicationGroups.iOS = {{enabled = 1; }}; }}; }}; {target_ids['Widget']} = {{CreatedOnToolsVersion = 26.5; SystemCapabilities = {{com.apple.ApplicationGroups.iOS = {{enabled = 1; }}; }}; }}; {target_ids['UITests']} = {{CreatedOnToolsVersion = 26.5; TestTargetID = {target_ids['App']}; }}; }}; }}; buildConfigurationList = {project_config_list}; compatibilityVersion = \"Xcode 14.0\"; developmentRegion = zh-Hans; hasScannedForEncodings = 0; knownRegions = (en, Base, \"zh-Hans\",); mainGroup = {main_group}; productRefGroup = {products_group}; projectDirPath = \"\"; projectRoot = \"\"; targets = {refs([target_ids['App'], target_ids['Widget'], target_ids['UITests']])}; }}")
PROJECT.mkdir(exist_ok=True)
(PROJECT / "project.pbxproj").write_text("// !$*UTF8*$!\n{archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n" + "\n".join(f"{key} = {value};" for key, value in objects.items()) + f"\n}}; rootObject = {project_id}; }}\n")
scheme_dir = PROJECT / "xcshareddata/xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
buildable = f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_ids["App"]}" BuildableName="VillageTracker.app" BlueprintName="VillageTracker" ReferencedContainer="container:VillageTracker.xcodeproj"/>'
(scheme_dir / "VillageTracker.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2650" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildable}</BuildActionEntry></BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO" parallelizable="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_ids['UITests']}" BuildableName="VillageTrackerUITests.xctest" BlueprintName="VillageTrackerUITests" ReferencedContainer="container:VillageTracker.xcodeproj"/></TestableReference></Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildable}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildable}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
print(PROJECT)

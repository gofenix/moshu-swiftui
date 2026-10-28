#!/usr/bin/env python3
"""Generate a standalone Xcode project without third-party generators."""
from pathlib import Path
import json
root = Path(__file__).resolve().parent.parent
objects = {}
counter = 0
def obj(isa, **fields):
    global counter
    counter += 1
    key = f'{counter:024X}'
    objects[key] = dict(isa=isa, **fields)
    return key
def configurations(settings):
    cs = []
    for name in ['Debug', 'Release']:
        s = dict(settings)
        s['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone' if name == 'Debug' else '-O'
        if name == 'Debug':
            s['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
            s['ENABLE_TESTABILITY'] = 'YES'
            s['ONLY_ACTIVE_ARCH'] = 'YES'
        cs.append(obj('XCBuildConfiguration', buildSettings=s, name=name))
    return obj('XCConfigurationList', buildConfigurations=cs, defaultConfigurationIsVisible=0, defaultConfigurationName='Release')
package = obj('XCLocalSwiftPackageReference', relativePath='Core')
product = obj('XCSwiftPackageProductDependency', package=package, productName='MoshuCore')
groups, products, targets = [], [], []
app_target = None
for folder, name, kind in [('App','Moshu','application'), ('Tests','MoshuTests','bundle.unit-test'), ('UITests','MoshuUITests','bundle.ui-testing')]:
    files, sources, resources = [], [], []
    for path in sorted((root/folder).glob('*.swift')):
        ref = obj('PBXFileReference', lastKnownFileType='sourcecode.swift', path=path.name, sourceTree='<group>')
        files.append(ref); sources.append(obj('PBXBuildFile', fileRef=ref))
    if folder == 'App':
        ref = obj('PBXFileReference', lastKnownFileType='folder.assetcatalog', path='Assets.xcassets', sourceTree='<group>')
        files.append(ref); resources.append(obj('PBXBuildFile', fileRef=ref))
        ref = obj('PBXFileReference', lastKnownFileType='folder', path='Fonts', sourceTree='<group>')
        files.append(ref); resources.append(obj('PBXBuildFile', fileRef=ref))
    groups.append(obj('PBXGroup', children=files, path=folder, sourceTree='<group>'))
    ext = 'app' if folder == 'App' else 'xctest'
    file_type = 'wrapper.application' if folder == 'App' else 'wrapper.cfbundle'
    binary = obj('PBXFileReference', explicitFileType=file_type, includeInIndex=0, path=f'{name}.{ext}', sourceTree='BUILT_PRODUCTS_DIR')
    products.append(binary)
    frameworks = [obj('PBXBuildFile', productRef=product)] if folder != 'UITests' else []
    phases = [obj('PBXSourcesBuildPhase', buildActionMask=2147483647, files=sources, runOnlyForDeploymentPostprocessing=0),
              obj('PBXFrameworksBuildPhase', buildActionMask=2147483647, files=frameworks, runOnlyForDeploymentPostprocessing=0),
              obj('PBXResourcesBuildPhase', buildActionMask=2147483647, files=resources, runOnlyForDeploymentPostprocessing=0)]
    settings = dict(PRODUCT_NAME=name, PRODUCT_BUNDLE_IDENTIFIER='com.codeword.moshu.swiftui'+('' if folder=='App' else '.'+name),
                    SWIFT_VERSION='6.0', IPHONEOS_DEPLOYMENT_TARGET='27.0', SDKROOT='iphoneos', SUPPORTED_PLATFORMS='iphoneos iphonesimulator',
                    TARGETED_DEVICE_FAMILY='1', SUPPORTS_MACCATALYST='NO', CODE_SIGN_STYLE='Automatic', GENERATE_INFOPLIST_FILE='YES')
    if folder == 'App':
        settings.update(INFOPLIST_FILE='App/Info.plist', GENERATE_INFOPLIST_FILE='NO', ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon', ENABLE_PREVIEWS='YES')
    elif folder == 'Tests':
        settings.update(TEST_HOST='$(BUILT_PRODUCTS_DIR)/Moshu.app/Moshu', BUNDLE_LOADER='$(TEST_HOST)')
    else:
        settings.update(TEST_TARGET_NAME='Moshu')
    dependencies = [] if app_target is None else [obj('PBXTargetDependency', target=app_target)]
    target = obj('PBXNativeTarget', buildConfigurationList=configurations(settings), buildPhases=phases, buildRules=[], dependencies=dependencies,
                 name=name, packageProductDependencies=[product] if folder!='UITests' else [], productName=name,
                 productReference=binary, productType='com.apple.product-type.'+kind)
    targets.append(target)
    if folder == 'App': app_target = target
groups.append(obj('PBXGroup', children=products, name='Products', sourceTree='<group>'))
main_group = obj('PBXGroup', children=groups, sourceTree='<group>')
project = obj('PBXProject', attributes={'LastUpgradeCheck':'2700', 'BuildIndependentTargetsInParallel':'YES'},
              buildConfigurationList=configurations(dict(CLANG_ENABLE_MODULES='YES', ALWAYS_SEARCH_USER_PATHS='NO', SWIFT_VERSION='6.0')),
              compatibilityVersion='Xcode 15.0', developmentRegion='zh-Hans', hasScannedForEncodings=0, knownRegions=['en','Base','zh-Hans'],
              mainGroup=main_group, packageReferences=[package], productRefGroup=groups[-1], projectDirPath='', projectRoot='', targets=targets)
def encode(value, indent=0):
    if isinstance(value, dict):
        return '{\n'+'\n'.join('\t'*(indent+1)+encode(k)+' = '+encode(v,indent+1)+';' for k,v in value.items())+'\n'+'\t'*indent+'}'
    if isinstance(value, list): return '('+', '.join(encode(v,indent+1) for v in value)+')'
    if isinstance(value, int): return str(value)
    return json.dumps(value, ensure_ascii=False)
project_dir = root/'Moshu.xcodeproj'
project_dir.mkdir(exist_ok=True)
(project_dir/'project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(dict(archiveVersion=1, classes={}, objectVersion=60, objects=objects, rootObject=project))+'\n')
schemes = project_dir/'xcshareddata/xcschemes'; schemes.mkdir(parents=True, exist_ok=True)
def reference(i):
    name=['Moshu','MoshuTests','MoshuUITests'][i]
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{targets[i]}" BuildableName="{name}.{ "app" if i==0 else "xctest"}" BlueprintName="{name}" ReferencedContainer="container:Moshu.xcodeproj"/>'
(schemes/'Moshu.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{reference(0)}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{reference(1)}</TestableReference><TestableReference skipped="NO">{reference(2)}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference(0)}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{reference(0)}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print('Generated Moshu.xcodeproj')

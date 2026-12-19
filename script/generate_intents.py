#!/usr/bin/env python3
"""Package App Intents metadata emitted by Xcode's SwiftPM build system."""
import json
import pathlib
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[1]
bundle = pathlib.Path(sys.argv[1]).resolve()
# Use the same release compilation as the executable, never a newer scratch build.
constants_file = root / '.build/out/Intermediates.noindex/Paper.build/Release/Paper-p.build/Objects-normal/arm64/Paper-primary.swiftconstvalues'
if not constants_file.is_file():
    raise SystemExit('Missing Paper release compiler metadata. Build with Xcode 27 or later.')
stage = bundle.parent / 'intent-metadata'
stage.mkdir(parents=True, exist_ok=True)
sources = stage / 'sources.txt'
constants = stage / 'constants.txt'
sources.write_text('\n'.join(str(p) for p in sorted((root / 'Sources/Paper').rglob('*.swift'))) + '\n')
constants.write_text(str(constants_file) + '\n')

def output(*args):
    return subprocess.check_output(args, text=True).strip()

toolchain = pathlib.Path(output('xcrun', '--find', 'swiftc')).resolve().parents[2]
subprocess.run(['xcrun', 'appintentsmetadataprocessor', '--output', str(bundle / 'Contents/Resources'),
    '--toolchain-dir', str(toolchain), '--module-name', 'Paper', '--sdk-root', output('xcrun', '--show-sdk-path'),
    '--xcode-version', output('xcodebuild', '-version').splitlines()[-1].split()[-1],
    '--platform-family', 'macOS', '--deployment-target', '13.0', '--target-triple', 'arm64-apple-macosx13.0',
    '--source-file-list', str(sources), '--swift-const-vals-list', str(constants)], check=True)
if not (bundle / 'Contents/Resources/Metadata.appintents/extract.actionsdata').is_file():
    raise SystemExit('App Intents extraction produced no actions. Refusing to package an undiscoverable app.')


data = json.loads((bundle / 'Contents/Resources/Metadata.appintents/extract.actionsdata').read_text())
expected = {'TogglePaperIntent', 'SetPaperEnabledIntent', 'SnoozePaperIntent',
            'SelectPaperTextureIntent', 'ApplyPaperLookIntent'}
actions = data['actions']
additional = {'CleanPaperImageIntent', 'ClearPaperProjectorIntent'} if sys.argv[2:] == ['--siri-preview'] else set()
for identifier in additional:
    assert actions[identifier]['availabilityAnnotations']['LNPlatformNameMACOS']['introducedVersion'] == '27.3'
if set(actions) != expected | additional or not all(action['openAppWhenRun'] for action in actions.values()):
    raise SystemExit('Unexpected Paper actions or foreground policy')
if sorted(s['actionIdentifier'] for s in data['autoShortcuts']) != sorted(expected - {'SetPaperEnabledIntent'}):
    raise SystemExit('Paper shortcut inventory changed')
if set(data['entities']) != {'PaperLookEntity', 'PaperTextureEntity'}:
    raise SystemExit('Paper entity inventory changed')
tools = {key for key, action in actions.items()
         if 'com.apple.link.systemProtocol.ToolIntent' in action['systemProtocols']}
if tools != (expected | additional if sys.argv[2:] == ['--siri-preview'] else set()):
    raise SystemExit('Siri tools must be present only in the opt-in preview')

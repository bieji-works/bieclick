#!/bin/zsh
set -eu
cd "$(dirname "$0")"
out="$PWD/build/bieclick.app/Contents"
mkdir -p "$out/MacOS" "$out/Resources"
if [[ ! -f bieclick.icns ]]; then
  swift Icon.swift
  iconutil -c icns bieclick.iconset -o bieclick.icns
fi
if [[ ! -f English.sqlite ]]; then
  curl -fLsS --retry 2 https://raw.githubusercontent.com/skywind3000/ECDICT/master/ecdict.csv -o ecdict.csv
  python3 prepare.py
fi
runtime="Local/llama-b13418"
if [[ ! -x "$runtime/llama-completion" ]]; then
  mkdir -p Local
  curl -fLsS --retry 2 https://github.com/ggml-org/llama.cpp/releases/download/b13418/llama-b13418-bin-macos-arm64.tar.gz -o Local/llama.tar.gz
  tar -xzf Local/llama.tar.gz -C Local
fi
python3 - <<'PY'
import plistlib,pathlib
services=[]
ext=['#popclip','name: bieclick','identifier: net.bieji.bieclick.popclip','actions:']
for mode,icon in [('解释','magnifyingglass.circle'),('翻译','character.book.closed')]:
    title='bieclick '+mode
    services.append(dict(NSMenuItem={'default':title},NSPortName='bieclick',NSMessage='receive',NSUserData=mode,NSSendTypes=['public.utf8-plain-text','NSStringPboardType']))
    ext.extend(['  - title: '+mode,'    icon: symbol:'+icon,'    serviceName: "'+title+'"'])
p=dict(CFBundleIdentifier='net.bieji.bieclick',CFBundleName='bieclick',CFBundleDisplayName='bieclick',CFBundleExecutable='bieclick',CFBundlePackageType='APPL',CFBundleVersion='6',CFBundleShortVersionString='1.2.3',CFBundleDevelopmentRegion='zh_CN',LSMinimumSystemVersion='14.0',NSHighResolutionCapable=True,LSUIElement=True,NSPrincipalClass='NSApplication',NSServices=services,CFBundleIconFile='bieclick.icns')
pathlib.Path('build/bieclick.app/Contents/Info.plist').write_bytes(plistlib.dumps(p))
pathlib.Path('bieclick.popcliptxt').write_text('\n'.join(ext)+'\n')
PY
cp English.sqlite ECDICT-LICENSE.txt bieclick.popcliptxt "$out/Resources/"
if [[ -f bieclick.icns ]]; then cp bieclick.icns "$out/Resources/"; fi
swiftc -swift-version 5 -target arm64-apple-macosx14.0 -O -module-name bieclick main.swift Client.swift Local.swift Providers.swift English.swift Model.swift Views.swift Settings.swift -o "$out/MacOS/bieclick"
cp -L "$runtime/llama-completion" "$runtime/libllama-completion-impl.dylib" "$runtime"/*.1.dylib "$out/MacOS/"
cp "$runtime/LICENSE" "$out/Resources/llama-LICENSE.txt"
for lib in "$out/MacOS/"*.dylib "$out/MacOS/llama-completion"; do
  codesign --force --sign - "$lib"
done
codesign --force --sign - --identifier net.bieji.bieclick "$PWD/build/bieclick.app"


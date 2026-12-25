#!/bin/zsh
# Builds GUY and puts it at ~/Applications/GUY.app.  ./build.sh open  also starts him.
set -e
cd "${0:A:h}"
swift build -c release 2>&1 | grep -E "error|warning: unre|Complete" || true
bin="$(swift build -c release --show-bin-path)/GUY"
[[ -x "$bin" ]] || { echo "The build failed."; exit 1; }
app=.build/GUY.app
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/GUY"; cp App/Info.plist "$app/Contents/"; mkdir -p Resources; for f in Resources/*(N); do cp "$f" "$app/Contents/Resources/"; done
if [[ ! -f Resources/GUY.icns ]]; then
  "$bin" --icon .build/GUY.iconset && iconutil -c icns .build/GUY.iconset -o Resources/GUY.icns && cp Resources/GUY.icns "$app/Contents/Resources/"
fi
# Uses the Apple Development certificate if this Mac has one, or the one GUY_SIGN names. Without one, macOS may ask for permissions again after each build.
GUY_SIGN="${GUY_SIGN:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}"
codesign --force --options runtime --entitlements App/GUY.entitlements --sign "${GUY_SIGN:--}" "$app"
codesign --verify --strict "$app"
mkdir -p ~/Applications
if pgrep -f "$HOME/Applications/GUY.app/Contents/MacOS/GUY" >/dev/null; then echo "GUY is open. Quit him, then run this again."; exit 1; fi
rm -rf ~/Applications/GUY.app; ditto "$app" ~/Applications/GUY.app
echo "GUY is at ~/Applications/GUY.app"
[[ "$1" == open ]] && open ~/Applications/GUY.app || true

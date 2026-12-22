#!/bin/zsh
# Builds Nguva.app with Nguva.saver inside (universal: Apple silicon + Intel). Command Line Tools are enough.
#   ./build.sh           → build/Nguva.app
#   ./build.sh install   → also copy to /Applications and open it
#   ./build.sh release   → also build/Nguva-<version>.dmg, Nguva-<version>.zip and Nguva-Saver-<version>.zip
set -euo pipefail
cd "${0:A:h}"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" Info.plist)
APP=build/Nguva.app
SAVER="$APP/Contents/Resources/Nguva.saver"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$SAVER/Contents/MacOS" "$SAVER/Contents/Resources" build/obj
cp Info.plist "$APP/Contents/"
sed -e "s/VERSION/$VERSION/" -e "s/BUILD/$BUILD/" Saver/Info.plist > "$SAVER/Contents/Info.plist"
cp Fonts/*.ttf Fonts/OFL-*.txt "$APP/Contents/Resources/"
cp Fonts/*.ttf Fonts/OFL-*.txt "$SAVER/Contents/Resources/"

for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $ARCH-apple-macos14.0 Sources/*.swift Shared/*.swift \
    -o build/obj/Nguva-$ARCH &
  swiftc -O -swift-version 5 -target $ARCH-apple-macos14.0 -emit-library -module-name NguvaSaver \
    Shared/*.swift Saver/*.swift -framework ScreenSaver \
    -o build/obj/NguvaSaver-$ARCH &
done
wait
lipo -create build/obj/Nguva-arm64 build/obj/Nguva-x86_64 -output "$APP/Contents/MacOS/Nguva"
lipo -create build/obj/NguvaSaver-arm64 build/obj/NguvaSaver-x86_64 -output "$SAVER/Contents/MacOS/Nguva"

# The icon is drawn by the app itself.
if [[ ! -f AppIcon.icns ]]; then
  rm -rf build/AppIcon.iconset
  "$APP/Contents/MacOS/Nguva" --icon build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o AppIcon.icns
fi
cp AppIcon.icns "$APP/Contents/Resources/"

codesign --force --sign - "$SAVER" >/dev/null
codesign --force --deep --sign - "$APP" >/dev/null
echo "Built $APP v$VERSION ($(du -sh $APP | cut -f1), $(lipo -archs $APP/Contents/MacOS/Nguva))"

case "${1:-}" in
  install)
    pkill -x Nguva 2>/dev/null || true; sleep 0.3
    rm -rf /Applications/Nguva.app && cp -R "$APP" /Applications/
    open /Applications/Nguva.app && echo "Installed /Applications/Nguva.app" ;;
  release)
    STAGE=build/dmg; rm -rf $STAGE; mkdir -p $STAGE
    cp -R "$APP" $STAGE/ && ln -s /Applications $STAGE/Applications
    rm -f build/Nguva-$VERSION.dmg build/Nguva-$VERSION.zip build/Nguva-Saver-$VERSION.zip
    hdiutil create -volname "Nguva $VERSION" -srcfolder $STAGE -ov -format UDZO build/Nguva-$VERSION.dmg >/dev/null
    (cd build && ditto -c -k --keepParent Nguva.app Nguva-$VERSION.zip)
    (cd "$APP/Contents/Resources" && ditto -c -k --keepParent Nguva.saver ../../../Nguva-Saver-$VERSION.zip)
    rm -rf $STAGE
    shasum -a 256 build/Nguva-$VERSION.dmg build/Nguva-$VERSION.zip build/Nguva-Saver-$VERSION.zip ;;
esac

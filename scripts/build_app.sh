#!/bin/bash
set -e

echo "🔨 PortGuard Release Derlemesi Başlatılıyor..."

BUILD_DIR=".build/release"
APP_NAME="PortGuard.app"
DIST_DIR="dist"
DMG_NAME="PortGuard-Installer.dmg"

swift build -c release

echo "📦 .app Paketi Oluşturuluyor..."
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR/$APP_NAME/Contents/MacOS"
mkdir -p "$DIST_DIR/$APP_NAME/Contents/Resources"

cp "$BUILD_DIR/PortGuard" "$DIST_DIR/$APP_NAME/Contents/MacOS/PortGuard"
cp "PortGuard/Resources/Info.plist" "$DIST_DIR/$APP_NAME/Contents/Info.plist"
cp "PortGuard/Resources/AppIcon.icns" "$DIST_DIR/$APP_NAME/Contents/Resources/AppIcon.icns"
cp -R PortGuard/Resources/*.lproj "$DIST_DIR/$APP_NAME/Contents/Resources/" 2>/dev/null || true

echo "APPL????" > "$DIST_DIR/$APP_NAME/Contents/PkgInfo"

echo "🔏 Paket İmzalanıyor (ad-hoc)..."
# Kaynaklar imzaya dahil edilmezse macOS indirilen paketi "hasarlı" sayabilir.
codesign --force --sign "${CODESIGN_IDENTITY:--}" "$DIST_DIR/$APP_NAME"
codesign --verify --strict "$DIST_DIR/$APP_NAME"

cd "$DIST_DIR"
echo "🤐 ZIP Arşivi Oluşturuluyor..."
zip -r "PortGuard-macOS.zip" "$APP_NAME"

echo "💿 .dmg Kurulum Dosyası (Installer Image) Oluşturuluyor..."
STAGING_DIR="dmg_staging"
mkdir -p "$STAGING_DIR"
cp -R "$APP_NAME" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

hdiutil create -volname "PortGuard Installer" -srcfolder "$STAGING_DIR" -ov -format UDZO "$DMG_NAME"

# Deregister the staging copy before deleting it — otherwise LaunchServices/Spotlight
# keeps a dangling reference to a path that no longer exists, which can make the app
# fail to open from Spotlight until the stale entry is cleared.
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
"$LSREGISTER" -u "$(pwd)/$STAGING_DIR/$APP_NAME" 2>/dev/null || true
rm -rf "$STAGING_DIR"

cd ..

echo "✅ PortGuard Başarıyla Derlendi:"
echo "   - $DIST_DIR/$DMG_NAME"
echo "   - $DIST_DIR/PortGuard-macOS.zip"
echo "   - $DIST_DIR/$APP_NAME"

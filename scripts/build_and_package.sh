#!/usr/bin/env bash
set -euo pipefail

# SnapDesk Release Build, Sign, Notarize, and .pkg Packager
#
# Usage:
#   ./scripts/build_and_package.sh [--skip-notarize]
#
# Environment variables for signed/notarized distribution:
#   APPLE_TEAM_ID          - Apple Developer Team ID (optional for local unsigned pkg)
#   DEVELOPER_ID_APP       - e.g. "Developer ID Application: Premnath V (TEAMID)"
#   DEVELOPER_ID_INSTALLER - e.g. "Developer ID Installer: Premnath V (TEAMID)"
#   NOTARY_PROFILE         - Keychain profile created via `xcrun notarytool store-credentials`

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="$ROOT_DIR/Untitled Project.xcodeproj"
SCHEME="SnapDesk"
VERSION="${VERSION:-1.0}"

BUILD_DIR="$ROOT_DIR/build"
DERIVED_DATA="$BUILD_DIR/DerivedData"
STAGE_DIR="$BUILD_DIR/pkg-stage"
APP_NAME="SnapDesk.app"
COMPONENT_PKG="$BUILD_DIR/SnapDeskComponent.pkg"
OUTPUT_PKG="$BUILD_DIR/SnapDesk-${VERSION}.pkg"

SKIP_NOTARIZE=0
if [[ "${1:-}" == "--skip-notarize" ]]; then
  SKIP_NOTARIZE=1
fi

echo "==> Cleaning build directory: $BUILD_DIR"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR" "$STAGE_DIR/Applications"

echo "==> Building Universal (arm64 + x86_64) Release binary for SnapDesk..."
XCODEBUILD_ARGS=(
  -project "$PROJECT_PATH"
  -scheme "$SCHEME"
  -configuration Release
  -derivedDataPath "$DERIVED_DATA"
  ARCHS="arm64 x86_64"
  ONLY_ACTIVE_ARCH=NO
  MACOSX_DEPLOYMENT_TARGET=14.0
  ENABLE_APP_SANDBOX=YES
  ENABLE_HARDENED_RUNTIME=YES
)

if [[ -n "${APPLE_TEAM_ID:-}" ]]; then
  XCODEBUILD_ARGS+=(DEVELOPMENT_TEAM="$APPLE_TEAM_ID")
fi

if [[ -n "${DEVELOPER_ID_APP:-}" ]]; then
  XCODEBUILD_ARGS+=(CODE_SIGN_IDENTITY="$DEVELOPER_ID_APP" CODE_SIGN_STYLE=Manual)
fi

xcodebuild "${XCODEBUILD_ARGS[@]}" clean build

BUILT_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME"
if [[ ! -d "$BUILT_APP" ]]; then
  echo "ERROR: Built app not found at $BUILT_APP" >&2
  exit 1
fi

echo "==> Verifying Universal architectures..."
lipo -info "$BUILT_APP/Contents/MacOS/SnapDesk"

echo "==> Copying app to staging directory..."
ditto "$BUILT_APP" "$STAGE_DIR/Applications/$APP_NAME"
STAGED_APP="$STAGE_DIR/Applications/$APP_NAME"

if [[ -n "${DEVELOPER_ID_APP:-}" ]]; then
  echo "==> Signing $STAGED_APP with Developer ID Application..."
  codesign --force --deep --options runtime --timestamp \
    --preserve-metadata=entitlements \
    --sign "$DEVELOPER_ID_APP" \
    "$STAGED_APP"
fi

echo "==> Verifying code signature and sandbox entitlements..."
codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
ENTITLEMENTS_DUMP="$(codesign -d --entitlements :- "$STAGED_APP" 2>/dev/null || true)"
echo "$ENTITLEMENTS_DUMP"

if ! echo "$ENTITLEMENTS_DUMP" | grep -q "com.apple.security.app-sandbox"; then
  echo "ERROR: App Sandbox entitlement missing from $STAGED_APP" >&2
  exit 1
fi

if echo "$ENTITLEMENTS_DUMP" | grep -q "com.apple.security.network"; then
  echo "ERROR: Disallowed network entitlement found in $STAGED_APP" >&2
  exit 1
fi

echo "==> Building component package..."
pkgbuild \
  --root "$STAGE_DIR" \
  --identifier "com.prem.SnapDesk.pkg" \
  --version "$VERSION" \
  --install-location "/" \
  "$COMPONENT_PKG"

echo "==> Building distribution installer package ($OUTPUT_PKG)..."
PRODUCTBUILD_ARGS=(
  --distribution "$ROOT_DIR/Packaging/distribution.xml"
  --resources "$ROOT_DIR/Packaging"
  --package-path "$BUILD_DIR"
)

if [[ -n "${DEVELOPER_ID_INSTALLER:-}" ]]; then
  PRODUCTBUILD_ARGS+=(--sign "$DEVELOPER_ID_INSTALLER")
fi

PRODUCTBUILD_ARGS+=("$OUTPUT_PKG")
productbuild "${PRODUCTBUILD_ARGS[@]}"

if [[ "$SKIP_NOTARIZE" -eq 0 ]]; then
  if [[ -z "${DEVELOPER_ID_INSTALLER:-}" || -z "${NOTARY_PROFILE:-}" ]]; then
    echo "ERROR: Set DEVELOPER_ID_APP, DEVELOPER_ID_INSTALLER, and NOTARY_PROFILE for notarization, or pass --skip-notarize." >&2
    exit 1
  fi

  echo "==> Submitting $OUTPUT_PKG for Apple Notarization..."
  xcrun notarytool submit "$OUTPUT_PKG" --keychain-profile "$NOTARY_PROFILE" --wait

  echo "==> Stapling notarization ticket to $OUTPUT_PKG..."
  xcrun stapler staple "$OUTPUT_PKG"
  xcrun stapler validate "$OUTPUT_PKG"
else
  echo "==> Skipping notarization (--skip-notarize specified)."
fi

echo "==> Done! Installer package ready at: $OUTPUT_PKG"

#!/bin/bash
set -e

echo "🚀 Building RomM - RetroArch Sync AppImage..."

# Get script directory and project root
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "📁 Project root: $PROJECT_ROOT"

VERSION="${VERSION:-1.7.2}"
APPIMAGE_NAME="RomM-RetroArch-Sync-v${VERSION}.AppImage"

# Define paths
SOURCE_APP="$PROJECT_ROOT/src/romm_sync_app.py"
SOURCE_ICON="$PROJECT_ROOT/assets/icons/romm_icon.png"
BUILD_DIR="$SCRIPT_DIR"
APPDIR="$BUILD_DIR/AppDir"

# Clean previous build
if [ -d "$APPDIR" ]; then
    echo "🧹 Cleaning previous build..."
    rm -rf "$APPDIR"
fi

# Verify source files
if [ ! -f "$SOURCE_APP" ]; then
    echo "❌ Error: Source app not found at $SOURCE_APP"
    exit 1
fi

if [ ! -f "$SOURCE_ICON" ]; then
    echo "❌ Error: Icon not found at $SOURCE_ICON"
    exit 1
fi

echo "✅ Source files verified"

# Create AppDir structure
echo "📁 Creating AppDir structure..."
mkdir -p "$APPDIR/usr/bin"
mkdir -p "$APPDIR/usr/lib/python3"
mkdir -p "$APPDIR/usr/share/applications"
mkdir -p "$APPDIR/usr/share/icons/hicolor/256x256/apps"
mkdir -p "$APPDIR/usr/share/metainfo"

# Clean any git metadata that might interfere with version detection
echo "🧹 Cleaning git metadata from AppDir..."
find "$APPDIR" -name ".git*" -type f -delete 2>/dev/null || true

# Copy application
echo "📋 Copying application files..."
cp "$PROJECT_ROOT"/src/*.py "$APPDIR/usr/bin/"
[ -d "$PROJECT_ROOT/src/ui" ] && cp -r "$PROJECT_ROOT/src/ui" "$APPDIR/usr/bin/"
[ -f "$PROJECT_ROOT/src/romm_icon.png" ] && cp "$PROJECT_ROOT/src/romm_icon.png" "$APPDIR/usr/bin/"

# Vendor the shared sync engine. It lives in the Ludo repo now, so it is no
# longer picked up by the src/*.py copy above. Prefer a local checkout (fast,
# works offline, matches what you are developing against); otherwise resolve
# the pin from requirements.txt.
ENGINE_SRC="${LUDO_ENGINE:-$HOME/ludo/engine/romm_sync_engine}"
if [ -d "$ENGINE_SRC" ]; then
    # A local checkout is whatever you happen to have on disk, which is not
    # necessarily the commit this repo pins. Shipping that silently would put
    # unreviewed (or uncommitted) engine code into a release, so verify it
    # matches requirements.txt first. Set ALLOW_DIRTY_ENGINE=1 for dev builds.
    ENGINE_PIN=$(grep -oE '/archive/[0-9a-f]{40}\.tar\.gz#subdirectory=engine' \
        "$PROJECT_ROOT/requirements.txt" | head -1 | sed 's|^/archive/||; s|\.tar\.gz.*||')
    ENGINE_REPO=$(cd "$ENGINE_SRC" && git rev-parse --show-toplevel 2>/dev/null || true)

    if [ -z "$ENGINE_REPO" ]; then
        echo "⚠️  $ENGINE_SRC is not a git checkout — cannot verify against the pin"
        [ "${ALLOW_DIRTY_ENGINE:-0}" = "1" ] || {
            echo "❌ Refusing to bundle an unverifiable engine."
            echo "   Set ALLOW_DIRTY_ENGINE=1 to build anyway (dev builds only)."
            exit 1; }
    else
        ENGINE_HEAD=$(git -C "$ENGINE_REPO" rev-parse HEAD)
        ENGINE_DIRTY=$(git -C "$ENGINE_REPO" status --porcelain -- engine | wc -l)

        if [ "$ENGINE_DIRTY" -ne 0 ]; then
            echo "⚠️  Engine checkout has $ENGINE_DIRTY uncommitted change(s) under engine/"
            [ "${ALLOW_DIRTY_ENGINE:-0}" = "1" ] || {
                echo "❌ Refusing to ship uncommitted engine code."
                echo "   Commit them in $ENGINE_REPO, or set ALLOW_DIRTY_ENGINE=1."
                exit 1; }
        fi

        if [ -n "$ENGINE_PIN" ] && [ "${ENGINE_HEAD#$ENGINE_PIN}" = "$ENGINE_HEAD" ]; then
            echo "⚠️  Engine checkout is at ${ENGINE_HEAD:0:7}, but requirements.txt pins $ENGINE_PIN"
            [ "${ALLOW_DIRTY_ENGINE:-0}" = "1" ] || {
                echo "❌ Refusing to ship an engine that differs from the pin."
                echo "   Bump the pin in requirements.txt, check out $ENGINE_PIN,"
                echo "   or set ALLOW_DIRTY_ENGINE=1 (dev builds only)."
                exit 1; }
        elif [ -n "$ENGINE_PIN" ]; then
            echo "✅ Engine checkout matches pinned $ENGINE_PIN"
        fi
    fi

    echo "📦 Bundling engine from $ENGINE_SRC"
    cp -r "$ENGINE_SRC" "$APPDIR/usr/bin/"
    rm -rf "$APPDIR/usr/bin/romm_sync_engine/__pycache__"
else
    echo "📦 No local engine checkout; installing pinned romm-sync-engine..."
    # Pull just the engine's stanza (its line plus --hash continuations) out of
    # the hashed lock, so pip verifies the tarball against the pinned sha256.
    ENGINE_REQ=$(awk '/^romm-sync-engine /{p=1} p{print} p && !/\\$/{exit}' \
        "$PROJECT_ROOT/requirements.txt")
    grep -q -- '--hash=sha256:' <<<"$ENGINE_REQ" \
        || { echo "❌ romm-sync-engine pin in requirements.txt has no hash"; exit 1; }
    python3 -m pip install --quiet --require-hashes --no-deps \
        --target "$APPDIR/usr/bin" -r <(printf '%s\n' "$ENGINE_REQ") \
        || { echo "❌ Failed to bundle romm-sync-engine"; exit 1; }
    rm -rf "$APPDIR/usr/bin/"romm_sync_engine-*.dist-info
fi
[ -d "$APPDIR/usr/bin/romm_sync_engine" ] || { echo "❌ romm_sync_engine missing from AppDir"; exit 1; }
echo "✅ All Python modules bundled"

# Copy Decky plugin if it exists
# echo "📱 Checking for Decky plugin..."
# DECKY_PLUGIN_SOURCE="$PROJECT_ROOT/decky_plugin"
# if [ -d "$DECKY_PLUGIN_SOURCE" ]; then
#     echo "📋 Copying Decky plugin..."
#     mkdir -p "$APPDIR/usr/share/romm-retroarch-sync"
#     cp -r "$DECKY_PLUGIN_SOURCE" "$APPDIR/usr/share/romm-retroarch-sync/"
#     echo "✅ Decky plugin bundled"
# else
#     echo "ℹ️ No Decky plugin found (optional)"
# fi

# Create version files for better version detection
echo "📝 Creating comprehensive version metadata..."
# Shown in the app's About window. CI versions already carry the build date;
# give local builds one too so they can be told apart.
ABOUT_VERSION="$VERSION"
if [[ ! "$ABOUT_VERSION" =~ [0-9]{4}-[0-9]{2}-[0-9]{2} ]]; then
    ABOUT_VERSION="${VERSION}-$(date -u +%Y-%m-%d)-local"
fi
echo "$ABOUT_VERSION" > "$APPDIR/usr/bin/VERSION"
echo "$VERSION" > "$APPDIR/VERSION"
echo "$VERSION" > "$APPDIR/.version"

# Create a version info file in a standard location
mkdir -p "$APPDIR/usr/share/romm-retroarch-sync"
echo "$VERSION" > "$APPDIR/usr/share/romm-retroarch-sync/version"

# Also embed version in a way that AppImage tools can read
cat > "$APPDIR/version.json" << EOF
{
  "version": "$VERSION",
  "name": "RomM - RetroArch Sync",
  "build_date": "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
EOF

# Copy and setup icons
echo "🎨 Setting up icons..."
cp "$SOURCE_ICON" "$APPDIR/usr/share/icons/hicolor/256x256/apps/com.romm.retroarch.sync.png"
cp "$SOURCE_ICON" "$APPDIR/com.romm.retroarch.sync.png"
cp "$SOURCE_ICON" "$APPDIR/.DirIcon"
cp "$SOURCE_ICON" "$APPDIR/usr/bin/romm_icon.png"

# Vendored runtime deps: exact versions + sha256 hashes from the lock file,
# wheels only (no sdist build scripts run at build time).
#
# AppRun runs the *host's* /usr/bin/python3 (PyGObject/GTK come from the
# system), so compiled wheels (Pillow, cffi, charset-normalizer, ...) must
# match the host's CPython version, not the build machine's. Install the
# bundle once per supported CPython into usr/lib/python3/cpXY/; AppRun picks
# the matching one. Pure-Python files are identical across these trees and
# mksquashfs deduplicates them, so the extra copies cost little.
#
# Keep the lower bound in step with romm-sync-engine's requires-python.
# With --platform set, pip doesn't infer older manylinux tags, so list them;
# the highest (2_28, needed by Pillow) sets the minimum host glibc.
BUNDLE_PYTHON_VERSIONS="${BUNDLE_PYTHON_VERSIONS:-3.11 3.12 3.13 3.14 3.15}"
for pyver in $BUNDLE_PYTHON_VERSIONS; do
    cptag="cp${pyver/./}"
    echo "📦 Bundling dependencies for CPython $pyver ($cptag)..."
    python3 -m pip install --quiet --require-hashes --no-deps --only-binary=:all: \
        --implementation cp --python-version "$pyver" --abi "$cptag" \
        --platform manylinux_2_28_x86_64 --platform manylinux_2_17_x86_64 \
        --platform manylinux2014_x86_64 \
        --target="$APPDIR/usr/lib/python3/$cptag" \
        -r "$PROJECT_ROOT/requirements-bundle.txt" \
        || { echo "❌ No complete wheel set for CPython $pyver; see requirements-bundle.txt"; exit 1; }
    rm -rf "$APPDIR/usr/lib/python3/$cptag/bin"
done
echo "$BUNDLE_PYTHON_VERSIONS" > "$APPDIR/usr/lib/python3/SUPPORTED_VERSIONS"

echo "✅ Dependencies installed from requirements-bundle.txt for CPython: $BUNDLE_PYTHON_VERSIONS"

# Bundle GI typelibs for SteamOS compatibility (but NOT libadwaita libraries)
echo "📦 Bundling GI typelibs for SteamOS..."

# Create directories for GObject introspection
mkdir -p "$APPDIR/usr/lib/girepository-1.0"
mkdir -p "$APPDIR/usr/lib/x86_64-linux-gnu"

# Copy GI typelib files if available (EXCLUDING Adw-1.typelib to use system version)
for typelib in Gtk-4.0.typelib GObject-2.0.typelib Gio-2.0.typelib AppIndicator3-0.1.typelib; do
    for path in /usr/lib/girepository-1.0 /usr/lib/x86_64-linux-gnu/girepository-1.0 /usr/lib64/girepository-1.0; do
        if [ -f "$path/$typelib" ]; then
            cp "$path/$typelib" "$APPDIR/usr/lib/girepository-1.0/" 2>/dev/null || true
            echo "✅ Copied $typelib"
            break
        fi
    done
done

# NOTE: We intentionally do NOT bundle libadwaita (typelib or .so files)
# This allows the app to use the system's native libadwaita version which
# is properly configured for the system's compositor and theme
echo "⚠️  Not bundling libadwaita - will use system version to avoid rendering issues"

# Bundle AppIndicator3 library for tray icon support
echo "📦 Bundling AppIndicator3 library..."
for libpath in /usr/lib /usr/lib64 /usr/lib/x86_64-linux-gnu; do
    if [ -f "$libpath/libappindicator3.so.1" ]; then
        cp "$libpath/libappindicator3.so.1" "$APPDIR/usr/lib/" 2>/dev/null || true
        echo "✅ Copied libappindicator3.so.1"
        break
    fi
done

echo "✅ Dependencies bundled without PyGObject rebuild"

# Create desktop file
echo "🖥️ Creating desktop file..."
cat > "$APPDIR/usr/share/applications/com.romm.retroarch.sync.desktop" << EOF
[Desktop Entry]
Type=Application
Name=RomM - RetroArch Sync
Comment=Sync game library between RomM and RetroArch
Exec=AppRun
Icon=com.romm.retroarch.sync
Categories=Game;
Terminal=false
StartupNotify=true
StartupWMClass=com.romm.retroarch.sync
X-AppImage-Version=${VERSION}
EOF

# Create AppStream metadata
echo "📝 Creating AppStream metadata..."
cat > "$APPDIR/usr/share/metainfo/com.romm.retroarch.sync.appdata.xml" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>com.romm.retroarch.sync</id>
  <metadata_license>MIT</metadata_license>
  <project_license>GPL-3.0+</project_license>
  <name>RomM - RetroArch Sync</name>
  <summary>Sync game library between RomM and RetroArch</summary>
  <description>
    <p>A desktop application for managing your retro game library by syncing ROMs, saves, and save states between RomM server and RetroArch.</p>
    <p>Features include automatic game downloading, save file synchronization, and RetroArch integration for seamless retro gaming.</p>
  </description>
  
  <launchable type="desktop-id">com.romm.retroarch.sync.desktop</launchable>
  
  <url type="homepage">https://github.com/Covin90/romm-retroarch-sync</url>
  <url type="bugtracker">https://github.com/Covin90/romm-retroarch-sync/issues</url>
  
  <developer id="com.romm.retroarch.sync">
    <name>RomM - RetroArch Sync Developers</name>
  </developer>
  
  <content_rating type="oars-1.1">
    <content_attribute id="social-info">mild</content_attribute>
  </content_rating>
  
  <categories>
    <category>Game</category>
    <category>Utility</category>
  </categories>
  
  <releases>
    <release version="${VERSION}" date="2026-12-08">
      <description>
        <p>Version 1.7.2 updates the sync engine to Ludo v1.0.0-beta.37 and keeps the library intact when a sync is interrupted.</p>
      </description>
    </release>
  </releases>
</component>
EOF

# Copy desktop file to AppDir root
cp "$APPDIR/usr/share/applications/com.romm.retroarch.sync.desktop" "$APPDIR/"

# Create AppRun script
echo "⚙️ Creating AppRun script..."
cat > "$APPDIR/AppRun" << 'EOF'
#!/bin/bash
HERE="$(dirname "$(readlink -f "${0}")")"

# Fatal startup errors: print to stderr, and also show a dialog when there is
# a graphical session, since launches from a menu or Steam have no terminal.
fatal() {
    echo "RomM - RetroArch Sync: $1" >&2
    if [ -n "${DISPLAY}${WAYLAND_DISPLAY}" ]; then
        if command -v zenity >/dev/null 2>&1; then
            zenity --error --title="RomM - RetroArch Sync" --width=400 --text="$1" 2>/dev/null
        elif command -v kdialog >/dev/null 2>&1; then
            kdialog --title "RomM - RetroArch Sync" --error "$1" 2>/dev/null
        fi
    fi
    exit 1
}

# Pick the dependency tree built for the host interpreter's CPython version.
PYTAG="$(/usr/bin/python3 -c 'import sys; print("cp%d%d" % sys.version_info[:2])' 2>/dev/null)"
if [ -z "$PYTAG" ]; then
    fatal "Python 3 was not found at /usr/bin/python3 (or it failed to start). Install Python 3.11 or newer from your distribution's packages."
fi
SITE="${HERE}/usr/lib/python3/${PYTAG}"
if [ ! -d "$SITE" ]; then
    SUPPORTED="$(cat "${HERE}/usr/lib/python3/SUPPORTED_VERSIONS" 2>/dev/null)"
    OLDEST="$(ls -d "${HERE}"/usr/lib/python3/cp3* | sort -V | head -1)"
    NEWEST="$(ls -d "${HERE}"/usr/lib/python3/cp3* | sort -V | tail -1)"
    if [ "$(printf '%s\n%s\n' "${PYTAG}" "$(basename "$OLDEST")" | sort -V | head -1)" = "${PYTAG}" ]; then
        fatal "This app needs Python ${SUPPORTED%% *} or newer, but the system Python is $(/usr/bin/python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])'). Update your distribution, or install a newer Python as /usr/bin/python3."
    fi
    # Newer than anything bundled: pure-Python and abi3 packages still work;
    # version-specific extensions (e.g. Pillow) may not load.
    echo "RomM - RetroArch Sync: no bundle for ${PYTAG} (bundled: ${SUPPORTED}); using $(basename "$NEWEST")." >&2
    SITE="$NEWEST"
fi
export PYTHONPATH="${SITE}:${PYTHONPATH}"
export PATH="${HERE}/usr/bin:${PATH}"
export GI_TYPELIB_PATH="${HERE}/usr/lib/girepository-1.0:${GI_TYPELIB_PATH}"
export LD_LIBRARY_PATH="${HERE}/usr/lib:${HERE}/usr/lib/x86_64-linux-gnu:${LD_LIBRARY_PATH}"

cd "${HERE}/usr/bin"
exec /usr/bin/python3 "${HERE}/usr/bin/romm_sync_app.py" "$@"
EOF

chmod +x "$APPDIR/AppRun"

# AppImage tooling: pinned releases verified against their GitHub asset
# digests. To bump either, update the version and take the new sha256 from the
# release asset's digest (gh api repos/AppImage/<repo>/releases/tags/<tag>).
APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"
# The type2 runtime is embedded in every shipped AppImage. Without
# --runtime-file, appimagetool downloads it unverified at build time.
APPIMAGE_RUNTIME_VERSION="20251108"
APPIMAGE_RUNTIME_SHA256="2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d"

TOOLS_DIR=$(mktemp -d)
trap 'rm -rf "$TOOLS_DIR"' EXIT

fetch_verified() {  # url sha256 dest
    curl -fsSL -o "$3" "$1" || { echo "❌ Failed to download $1"; exit 1; }
    echo "$2  $3" | sha256sum -c - || { echo "❌ Checksum mismatch for $1"; exit 1; }
}

fetch_verified \
    "https://github.com/AppImage/type2-runtime/releases/download/${APPIMAGE_RUNTIME_VERSION}/runtime-x86_64" \
    "$APPIMAGE_RUNTIME_SHA256" "$TOOLS_DIR/runtime-x86_64"
echo "✅ Downloaded and verified AppImage runtime $APPIMAGE_RUNTIME_VERSION"

if command -v appimagetool &> /dev/null; then
    APPIMAGETOOL_CMD="appimagetool"
else
    echo "ℹ️ appimagetool not found. Downloading pinned release..."
    fetch_verified \
        "https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_VERSION}/appimagetool-x86_64.AppImage" \
        "$APPIMAGETOOL_SHA256" "$TOOLS_DIR/appimagetool"
    chmod +x "$TOOLS_DIR/appimagetool"
    echo "✅ Downloaded and verified appimagetool $APPIMAGETOOL_VERSION"
    APPIMAGETOOL_CMD="$TOOLS_DIR/appimagetool"
fi

# FIXED: Build AppImage with proper update information
echo "🔧 Building AppImage with update information..."
cd "$BUILD_DIR"

# Set environment variables for appimagetool
export VERSION="$VERSION"
export ARCH="x86_64"

# Try multiple update information formats for better compatibility
UPDATE_INFO="gh-releases-zsync|rmonk|romm-retroarch-sync|latest|RomM-RetroArch-Sync-*.AppImage.zsync"

echo "📝 Using update info: $UPDATE_INFO"
echo "📝 Using version: $VERSION"

# Remove previous AppImage file if present to avoid file lock / text file busy error
rm -f "$APPIMAGE_NAME" 2>/dev/null || true

# Build with update information (removed --appimage-version as it's not supported)
"$APPIMAGETOOL_CMD" \
    --runtime-file "$TOOLS_DIR/runtime-x86_64" \
    --updateinformation="$UPDATE_INFO" \
    --verbose \
    AppDir "$APPIMAGE_NAME"

if [ -f "$APPIMAGE_NAME" ]; then
    echo "✅ AppImage built successfully with update information!"
    echo "📍 Location: $BUILD_DIR/$APPIMAGE_NAME"
    echo "🚀 You can now run: ./build/$APPIMAGE_NAME"
    
    # Verify update info was embedded
    echo "🔍 Verifying embedded update information..."
    if readelf --string-dump=.upd_info --wide "$APPIMAGE_NAME" 2>/dev/null | grep -q "gh-releases-zsync"; then
        echo "✅ Update information successfully embedded!"
    else
        echo "⚠️ Warning: Update information may not be properly embedded"
    fi
    
    # Check for version information in the AppImage
    echo "🔍 Checking for version information..."
    if strings "$APPIMAGE_NAME" | grep -q "$VERSION"; then
        echo "✅ Version $VERSION found in AppImage!"
    else
        echo "⚠️ Version information may not be embedded"
    fi
else
    echo "❌ AppImage build failed!"
    exit 1
fi
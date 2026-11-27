#!/data/data/com.termux/files/usr/bin/bash
# ============================================================================
#  OpenHack -> Android arm64 (NDK r29 + Geode SDK 5.11.2)
#  Targets the Geode that is actually installed on this device:
#    "Running Geode v5.11.2 in Geometry Dash v2.2081 on Android64"
#  Run inside Termux:  bash build_android.sh
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build-android"
NDK="${ANDROID_NDK:-$HOME/android-ndk-r29}"
SDK="${GEODE_SDK:-$HOME/geode-sdk}"                 # geode-sdk/sdk @ 5.11.2
BINDINGS="${GEODE_BINDINGS_REPO_PATH:-$HOME/geode-bindings}"  # geode-sdk/bindings @ 1605f500
LOADER_NAME="Geode.android64.so"

say() { printf '\033[1;36m[openhack]\033[0m %s\n' "$*"; }

# ---------------------------------------------------------------- checks ----
[ -f "$NDK/build/cmake/android.toolchain.cmake" ] || {
    echo "NDK not found at $NDK"; echo "Set ANDROID_NDK=/path/to/android-ndk-r29"; exit 1; }
[ -f "$SDK/CMakeLists.txt" ] || { echo "Geode SDK not found at $SDK"; exit 1; }
[ -d "$BINDINGS/bindings" ] || { echo "Geode bindings not found at $BINDINGS"; exit 1; }

GEODE_SDK_VERSION="$(cat "$SDK/VERSION" | tr -d '[:space:]')"
say "NDK:      $NDK"
say "Geode:    $SDK (v$GEODE_SDK_VERSION)"
say "bindings: $BINDINGS"

# ------------------------------------------------- loader link target -------
# The SDK repo ships no prebuilt loader; the Geode launcher keeps it at
# /sdcard/Android/media/com.geode.launcher/Geode.android64.so
if [ ! -f "$SDK/bin/$GEODE_SDK_VERSION/$LOADER_NAME" ]; then
    SRC_LOADER="/sdcard/Android/media/com.geode.launcher/$LOADER_NAME"
    if [ -f "$SRC_LOADER" ]; then
        mkdir -p "$SDK/bin/$GEODE_SDK_VERSION"
        cp "$SRC_LOADER" "$SDK/bin/$GEODE_SDK_VERSION/$LOADER_NAME"
        say "loader:   copied from device -> bin/$GEODE_SDK_VERSION/$LOADER_NAME"
    else
        echo "!! $LOADER_NAME not found. Open the Geode launcher once, then rerun."
        exit 1
    fi
else
    say "loader:   bin/$GEODE_SDK_VERSION/$LOADER_NAME"
fi

# ------------------------------------------------------------ submodules ----
# GitHub is rate-limited from this device, missing modules are pulled through
# the jsDelivr CDN instead of `git submodule`.
fetch_repo() { # $1 = repo (owner/name), $2 = dest, $3 = branch
    local repo="$1" dest="$2" branch="${3:-master}"
    [ -d "$dest" ] && [ -n "$(ls -A "$dest" 2>/dev/null)" ] && { say "skip $dest"; return; }
    say "fetching $repo@$branch -> $dest"
    python3 - "$repo" "$branch" "$dest" <<'PY'
import json,os,sys,urllib.request,urllib.parse
repo,branch,dest=sys.argv[1],sys.argv[2],sys.argv[3]
t=json.loads(urllib.request.urlopen(
    f"https://data.jsdelivr.com/v1/packages/gh/{repo}@{branch}?structure=flat",timeout=60).read())
for f in t['files']:
    n=f['name']; p=dest+n
    if os.path.exists(p) and os.path.getsize(p)==f['size']: continue
    os.makedirs(os.path.dirname(p),exist_ok=True)
    try:
        d=urllib.request.urlopen(f"https://cdn.jsdelivr.net/gh/{repo}@{branch}{urllib.parse.quote(n)}",timeout=60).read()
        open(p,'wb').write(d)
    except Exception as e:
        print("skip",n,str(e)[:60])
print("fetched",len(t['files']),"files")
PY
}

fetch_repo prevter/imgui              "$ROOT/libs/imgui"           docking
fetch_repo Prevter/gd-imgui-cocos     "$ROOT/libs/imgui-cocos"     master
fetch_repo nlohmann/json              "$ROOT/libs/json"            develop
fetch_repo Prevter/Zephyrus           "$ROOT/libs/zephyrus"        master
fetch_repo juliettef/imgui_markdown   "$ROOT/libs/imgui-markdown"  master

# GoogleTest / fmt and friends are pulled by the Geode SDK through CPM.
# CPM hits api.github.com, which is blocked here, so pre-seed its cache dir.
export CPM_SOURCE_CACHE="${CPM_SOURCE_CACHE:-$HOME/.cache/CPM}"

# --------------------------------------------------------------- build ------
mkdir -p "$BUILD"
cmake -S "$ROOT" -B "$BUILD" -G Ninja \
      -DCMAKE_TOOLCHAIN_FILE="$NDK/build/cmake/android.toolchain.cmake" \
      -DANDROID_ABI=arm64-v8a \
      -DANDROID_PLATFORM=android-23 \
      -DCMAKE_BUILD_TYPE=Release \
      -DGEODE_BINDINGS_REPO_PATH="$BINDINGS" \
      -DGEODE_DISABLE_CLI_CALLS=ON \
      -DCMAKE_C_FLAGS="-O2 -ffunction-sections -fdata-sections" \
      -DCMAKE_CXX_FLAGS="-O2 -ffunction-sections -fdata-sections -fvisibility=hidden" \
      -DCMAKE_SHARED_LINKER_FLAGS="-Wl,--gc-sections -Wl,-z,max-page-size=16384"

cmake --build "$BUILD" -j"$(nproc)"

# ---------------------------------------------------------------- package ---
say "packaging .geode"
STAGE="$BUILD/geode-package"
rm -rf "$STAGE"; mkdir -p "$STAGE/api" "$STAGE/resources/prevter.openhack"
cp "$ROOT/mod.android.json"  "$STAGE/mod.json"
cp "$ROOT/PORTING.md"        "$STAGE/about.md"
cp "$ROOT/api/openhack.hpp"  "$STAGE/api/"
cp -r "$ROOT/resources/prevter.openhack/." "$STAGE/resources/prevter.openhack/" 2>/dev/null || true

FOUND_SO="$(find "$BUILD" -name "libOpenHack-Geode.so" -o -name "OpenHack-Geode.so" | head -1)"
[ -n "$FOUND_SO" ] || { echo "!! built .so not found in $BUILD"; exit 1; }
cp "$FOUND_SO" "$STAGE/prevter.openhack.so"

OUT="$ROOT/prevter.openhack.android-arm64.geode"
rm -f "$OUT"
( cd "$STAGE" && zip -qr "$OUT" . )
say "done: $OUT"
echo "install: cp '$OUT' /sdcard/Android/media/com.geode.launcher/game/geode/mods/"

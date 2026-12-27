#!/bin/sh
# Build 微信年鉴 (WeChat Wrapped) on macOS with Xcode command line tools.
set -e

ROOT="$(cd "$(dirname "$0")" && pwd)"
OUT="$ROOT/dist"
BUILD="$ROOT/build"
ZSTD_VERSION="1.5.7"
mkdir -p "$OUT" "$BUILD" "$ROOT/ThirdParty"

# ---------------------------------------------------------------- zstd decoder
if [ ! -f "$ROOT/ThirdParty/zstddeclib.c" ]; then
  echo "==> preparing zstd $ZSTD_VERSION decoder"
  ZSTD_DIR="$BUILD/zstd"
  mkdir -p "$ZSTD_DIR"
  if [ ! -d "$ZSTD_DIR/zstd-$ZSTD_VERSION" ]; then
    curl -fsSL --retry 3 "https://codeload.github.com/facebook/zstd/tar.gz/refs/tags/v$ZSTD_VERSION" -o "$ZSTD_DIR/zstd.tgz"
    tar -xzf "$ZSTD_DIR/zstd.tgz" -C "$ZSTD_DIR"
  fi
  (
    cd "$ZSTD_DIR/zstd-$ZSTD_VERSION/build/single_file_libs"
    python3 combine.py -r ../../lib -x legacy/zstd_legacy.h -o "$ROOT/ThirdParty/zstddeclib.c" zstddeclib-in.c
  )
fi
echo "zstd decoder: $(wc -c < "$ROOT/ThirdParty/zstddeclib.c") bytes"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "==> SDK: $SDK"

for ARCH in arm64 arm64e; do
  echo "==> building $ARCH"
  xcrun --sdk iphoneos clang \
    -arch "$ARCH" \
    -isysroot "$SDK" \
    -miphoneos-version-min=13.0 \
    -Os -fvisibility=hidden -w \
    -I"$ROOT/ThirdParty" \
    -c "$ROOT/Sources/WrappedZstd.c" \
    -o "$BUILD/WrappedZstd.$ARCH.o"

  xcrun --sdk iphoneos clang \
    -arch "$ARCH" \
    -isysroot "$SDK" \
    -miphoneos-version-min=13.0 \
    -fobjc-arc -fmodules -Os -fvisibility=hidden \
    -I"$ROOT/Sources" -I"$ROOT/ThirdParty" \
    -dynamiclib \
    -install_name "@executable_path/Frameworks/Wrapped.dylib" \
    -framework Foundation -framework UIKit -framework CoreGraphics -framework QuartzCore \
    "$ROOT"/Sources/Wrapped*.m \
    "$BUILD/WrappedZstd.$ARCH.o" \
    -lsqlite3 \
    -o "$OUT/Wrapped.$ARCH.dylib"
done

xcrun lipo -create "$OUT/Wrapped.arm64.dylib" "$OUT/Wrapped.arm64e.dylib" -output "$OUT/Wrapped.dylib"
rm -f "$OUT/Wrapped.arm64.dylib" "$OUT/Wrapped.arm64e.dylib"

codesign --force --sign - --timestamp=none --identifier com.tencent.wechat.wrapped "$OUT/Wrapped.dylib"
codesign --verify --strict "$OUT/Wrapped.dylib"
echo "==> signed Wrapped.dylib"

cp "$ROOT/layout/Library/MobileSubstrate/DynamicLibraries/com.tencent.xin.wrapped.plist" "$OUT/com.tencent.xin.wrapped.plist"
cp "$ROOT/README.md" "$OUT/README.md" 2>/dev/null || true
cp "$ROOT/INSTALL.md" "$OUT/INSTALL.md" 2>/dev/null || true
cp "$ROOT/ThirdParty/zstd-LICENSE.txt" "$OUT/zstd-LICENSE.txt" 2>/dev/null || true

python3 "$ROOT/package.py"
echo "==> done"

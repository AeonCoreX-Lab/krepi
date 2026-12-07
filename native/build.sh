#!/usr/bin/env bash
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/versions.env"
: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME}"
OUT=$HERE/../build; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
SRC=$OUT/src; BLD=$OUT/obj; PREFIX=$OUT/prefix; JNI=$OUT/jniLibs/arm64-v8a
TC=$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64
LDF=-Wl,-z,max-page-size=16384
rm -rf "$BLD" "$PREFIX" "$OUT/jniLibs"
mkdir -p "$SRC" "$BLD" "$PREFIX/lib/pkgconfig" "$JNI"

fetch() { [ -d "$SRC/$1" ] || git clone -q --depth 1 --branch "$3" "https://github.com/$2.git" "$SRC/$1"; }
fetch glib GNOME/glib "$GLIB_TAG"
fetch json-glib GNOME/json-glib "$JSON_GLIB_TAG"
fetch libpng pnggroup/libpng "$LIBPNG_TAG"
fetch libjpeg libjpeg-turbo/libjpeg-turbo "$LIBJPEG_TAG"
fetch babl GNOME/babl "$BABL_TAG"
fetch gegl GNOME/gegl "$GEGL_TAG"

cat > "$BLD/arm64.cross" <<CROSS
[binaries]
c = '$TC/bin/aarch64-linux-android$ANDROID_API-clang'
cpp = '$TC/bin/aarch64-linux-android$ANDROID_API-clang++'
ar = '$TC/bin/llvm-ar'
strip = '$TC/bin/llvm-strip'
pkg-config = 'pkg-config'
[built-in options]
c_link_args = ['$LDF']
cpp_link_args = ['$LDF']
[properties]
needs_exe_wrapper = true
pkg_config_libdir = ['$PREFIX/lib/pkgconfig']
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
CROSS
export PKG_CONFIG_LIBDIR=$PREFIX/lib/pkgconfig
# NDK has zlib but no zlib.pc
ZV=$(sed -n 's/#define ZLIB_VERSION "\(.*\)"/\1/p' "$TC/sysroot/usr/include/zlib.h" | head -1)
printf 'Name: zlib\nDescription: NDK zlib\nVersion: %s\nLibs: -lz\nCflags:\n' "$ZV" > "$PREFIX/lib/pkgconfig/zlib.pc"

mson() { local n=$1; shift
  meson setup "$BLD/$n" "$SRC/$n" --cross-file "$BLD/arm64.cross" --prefix "$PREFIX" --libdir lib \
    --buildtype release -Ddefault_library=shared "$@"
  meson install -C "$BLD/$n"; }
cmk() { local n=$1; shift
  cmake -S "$SRC/$n" -B "$BLD/$n" -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_HOME/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM="android-$ANDROID_API" \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_INSTALL_LIBDIR=lib \
    -DCMAKE_FIND_ROOT_PATH="$PREFIX" -DCMAKE_SHARED_LINKER_FLAGS="$LDF" "$@"
  cmake --build "$BLD/$n"; cmake --install "$BLD/$n"; }

mson glib --wrap-mode=default --force-fallback-for=libffi,pcre2,proxy-libintl \
  -Dtests=false -Dintrospection=disabled -Dnls=disabled -Dselinux=disabled -Dxattr=false \
  -Dlibmount=disabled -Dman-pages=disabled -Ddocumentation=false -Dsysprof=disabled -Dlibelf=disabled
mson json-glib -Dintrospection=disabled -Ddocumentation=disabled -Dgtk_doc=disabled -Dman=false \
  -Dtests=false -Dconformance=false -Dnls=disabled -Dinstalled_tests=false
cmk libpng -DPNG_SHARED=ON -DPNG_STATIC=OFF -DPNG_TESTS=OFF -DPNG_TOOLS=OFF -DPNG_FRAMEWORK=OFF
cmk libjpeg -DENABLE_SHARED=ON -DENABLE_STATIC=OFF -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF \
  -DWITH_TESTS=OFF -DREQUIRE_SIMD=OFF
mson babl -Dwith-docs=false -Denable-gir=false -Denable-vapi=false -Dgi-docgen=disabled -Dwith-lcms=disabled

off=()
for f in gdk-pixbuf gexiv2 graphviz jasper lcms lensfun libav libraw librsvg libspiro libtiff libv4l \
  libv4l2 lua mrg maxflow openexr openmp cairo pango pangocairo poppler pygobject sdl1 sdl2 sdl3 \
  umfpack webp gi-docgen vapigen; do off+=("-D$f=disabled"); done
mson gegl -Ddocs=false -Dgtk-doc=false -Dintrospection=false -Dworkshop=false \
  -Dparallel-tests=false "${off[@]}"

# Stage: Android packages only lib*.so, so modules are renamed; modules.txt maps them back.
cp "$PREFIX"/lib/*.so "$JNI/"
: > "$OUT/jniLibs/modules.txt"
stage() { local dir=$1 tag=$2 f n
  for f in "$PREFIX/lib/$dir"/*.so; do
    n=lib${tag}_$(basename "$f"); cp "$f" "$JNI/$n"
    echo "$dir/$(basename "$f") $n" >> "$OUT/jniLibs/modules.txt"
  done; }
stage gegl-0.4 geglop
stage babl-0.1 bablext
"$TC/bin/llvm-strip" --strip-unneeded "$JNI"/*.so

# Verify 16 KB alignment
for f in "$JNI"/*.so; do
  "$TC/bin/llvm-readelf" -lW "$f" | awk '$1=="LOAD" && $NF!="0x4000" && $NF!="0x10000"{bad=1} END{exit bad}' \
    || { echo "not 16K aligned: $f" >&2; exit 1; }
done
echo "OK: $(ls "$JNI" | wc -l) libraries"

# KrePi
Android graphics editor by AeonCoreX, built on GEGL and babl (GIMP core planned). GPL-3.0-or-later.
Independent project, not endorsed by the GIMP team.

## M0: native engine (arm64-v8a, API 31)
    ANDROID_NDK_HOME=/path/to/ndk native/build.sh
Needs: git, cmake, ninja, meson, pkg-config, GLib host tools.
Output: build/jniLibs/arm64-v8a/ and build/jniLibs/modules.txt

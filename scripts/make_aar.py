#!/usr/bin/env python3
"""Builds the Android Prefab AAR from the staged packs of every ABI.

    python3 scripts/make_aar.py --out dist --ar $ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-ar \\
        --stage arm64-v8a=stages/stage-android-arm64-v8a --stage x86_64=stages/stage-android-x86_64 ...

Writes <out>/wiistero-<version>-android.aar, a Prefab package (https://google.github.io/prefab/) that a Gradle app with
`buildFeatures { prefab true }` consumes from CMake as

    find_package(wiistero REQUIRED CONFIG)
    target_link_libraries(myapp PRIVATE wiistero::wiistero)

A Prefab module holds one library per ABI, so the static libraries of each stage (libwiistero, libdatachannel, libjuice, libusrsctp,
mbedTLS) are merged into one libwiistero.a with llvm-ar. The libraries are static and use the NDK's c++_static runtime, like the packs
(the app must use ANDROID_STL=c++_static too). The version is read from the stages, so an AAR always describes the build that made it.
"""
import argparse
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import zipfile

MIN_SDK = 24
NDK_MAJOR = 27  # the NDK the packs are built with (.github/workflows/build.yml)

MANIFEST = """<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="org.wiistero.prefab">
    <uses-sdk android:minSdkVersion="{min_sdk}" />
</manifest>
"""


def read_config(stage):
    with open(os.path.join(stage, "cmake", "wiistero-config.cmake"), encoding="utf-8") as f:
        text = f.read()

    def value(name):
        m = re.search(r'set\(%s "([^"]*)"\)' % name, text)
        if not m:
            raise SystemExit(f"{stage}: {name} not found in cmake/wiistero-config.cmake (is this a staged pack?)")
        return m.group(1)

    libs = re.findall(r'^\s+"([^"]+\.a)"\s*$', text, re.M)
    if not libs:
        raise SystemExit(f"{stage}: no static libraries listed in cmake/wiistero-config.cmake")
    return value("wiistero_VERSION_STRING"), value("wiistero_PROTOCOL_VERSION"), libs


def merge_archives(ar, stage, libs, output):
    script = ["create " + output] + [f"addlib {os.path.join(stage, 'lib', name)}" for name in libs] + ["save", "end"]
    subprocess.run([ar, "-M"], input="\n".join(script) + "\n", text=True, check=True)


def empty_jar():
    # AAR consumers expect a classes.jar entry even when there is no Java code.
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr("META-INF/MANIFEST.MF", "Manifest-Version: 1.0\r\n\r\n")
    return buf.getvalue()


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--out", required=True)
    p.add_argument("--ar", required=True, help="the NDK's llvm-ar")
    p.add_argument("--stage", action="append", required=True, metavar="ABI=DIR", help="a staged pack: arm64-v8a=path/to/stage")
    args = p.parse_args()

    stages = {}
    for item in args.stage:
        abi, _, path = item.partition("=")
        if not abi or not path:
            raise SystemExit(f"--stage {item}: expected ABI=DIR")
        stages[abi] = path

    version = protocol = include_dir = None
    for stage in stages.values():
        v, pr, _ = read_config(stage)
        if version is None:
            version, protocol, include_dir = v, pr, os.path.join(stage, "include")
        elif (v, pr) != (version, protocol):
            raise SystemExit(f"{stage} is version {v}, the others {version}: build every ABI from one release")

    os.makedirs(args.out, exist_ok=True)
    aar_path = os.path.join(args.out, f"wiistero-{version}-android.aar")
    prefab = "prefab/modules/wiistero"
    prefab_json = {"schema_version": 2, "name": "wiistero", "version": protocol, "dependencies": []}

    with tempfile.TemporaryDirectory() as work, zipfile.ZipFile(aar_path, "w", zipfile.ZIP_DEFLATED) as aar:
        aar.writestr("AndroidManifest.xml", MANIFEST.format(min_sdk=MIN_SDK))
        aar.writestr("classes.jar", empty_jar())
        aar.writestr("prefab/prefab.json", json.dumps(prefab_json, indent=2) + "\n")
        aar.writestr(f"{prefab}/module.json", json.dumps({"export_libraries": []}, indent=2) + "\n")
        for root, _, names in os.walk(include_dir):
            for name in sorted(names):
                full = os.path.join(root, name)
                aar.write(full, f"{prefab}/include/" + os.path.relpath(full, include_dir).replace(os.sep, "/"))
        for abi, stage in sorted(stages.items()):
            _, _, libs = read_config(stage)
            merged = os.path.join(work, f"{abi}-libwiistero.a")
            merge_archives(args.ar, stage, libs, merged)
            base = f"{prefab}/libs/android.{abi}"
            aar.write(merged, f"{base}/libwiistero.a")
            abi_json = {"abi": abi, "api": MIN_SDK, "ndk": NDK_MAJOR, "stl": "c++_static", "static": True}
            aar.writestr(f"{base}/abi.json", json.dumps(abi_json, indent=2) + "\n")
    print(aar_path)


if __name__ == "__main__":
    sys.exit(main())

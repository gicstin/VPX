#!/usr/bin/env python3
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess

VERSION = "v0.13.0"
REPO = "https://github.com/libjxl/libjxl.git"
SUBMODULES = ("third_party/highway", "third_party/brotli", "third_party/skcms")


def _run(cmd, cwd=None):
    subprocess.run(cmd, cwd=cwd, check=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--prefix", type=Path, required=True)
    parser.add_argument("--triple", default=None)
    parser.add_argument("--compat-header", type=Path, default=None)
    parser.add_argument("--jobs", default="8")
    args = parser.parse_args()
    args.work = args.work.resolve()
    args.prefix = args.prefix.resolve()
    if args.compat_header:
        args.compat_header = args.compat_header.resolve()
    stamp = args.prefix / ".jxl-stamp"
    compat_key = hashlib.sha256(args.compat_header.read_bytes()).hexdigest() if args.compat_header else "none"
    common_flags = [
        "-DCMAKE_BUILD_TYPE=Release",
        f"-DCMAKE_INSTALL_PREFIX={args.prefix}",
        "-DCMAKE_INSTALL_LIBDIR=lib",
        "-DBUILD_SHARED_LIBS=OFF",
        "-DJPEGXL_STATIC=ON",
        "-DJPEGXL_ENABLE_SKCMS=ON",
        "-DJPEGXL_ENABLE_TRANSCODE_JPEG=OFF",
        "-DJPEGXL_ENABLE_TOOLS=OFF",
        "-DJPEGXL_ENABLE_EXAMPLES=OFF",
        "-DJPEGXL_ENABLE_BENCHMARK=OFF",
        "-DJPEGXL_ENABLE_MANPAGES=OFF",
        "-DJPEGXL_ENABLE_JNI=OFF",
        "-DJPEGXL_ENABLE_SJPEG=OFF",
        "-DJPEGXL_ENABLE_OPENEXR=OFF",
        "-DJPEGXL_ENABLE_PLUGINS=OFF",
        "-DJPEGXL_BUNDLE_LIBPNG=OFF",
        "-DJPEGXL_FORCE_SYSTEM_HWY=OFF",
        "-DJPEGXL_FORCE_SYSTEM_BROTLI=OFF",
        "-DBUILD_TESTING=OFF",
    ]
    if args.triple:
        target_flags = [
            "-DCMAKE_SYSTEM_NAME=Windows",
            "-DCMAKE_SYSTEM_PROCESSOR=AMD64",
            f"-DCMAKE_C_COMPILER={args.triple}-clang",
            f"-DCMAKE_CXX_COMPILER={args.triple}-clang++",
            f"-DCMAKE_RC_COMPILER={args.triple}-windres",
            f"-DCMAKE_AR={args.triple}-ar",
            f"-DCMAKE_RANLIB={args.triple}-ranlib",
            f"-DCMAKE_FIND_ROOT_PATH={args.prefix}",
            "-DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=ONLY",
            "-DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=ONLY",
            "-DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=ONLY",
        ]
        target_mode = f"win:{args.triple}"
    else:
        target_flags = ["-DCMAKE_POSITION_INDEPENDENT_CODE=ON"]
        if args.compat_header:
            compat_flag = f"-include {args.compat_header}"
            target_flags += [f"-DCMAKE_C_FLAGS={compat_flag}", f"-DCMAKE_CXX_FLAGS={compat_flag}"]
        target_mode = "linux:native"
    key = hashlib.sha256(f"{VERSION} {REPO} {target_mode} {compat_key} {' '.join(common_flags)} {' '.join(target_flags)}".encode()).hexdigest()
    required = [
        args.prefix / "lib/libjxl.a",
        args.prefix / "lib/libjxl_threads.a",
        args.prefix / "lib/libjxl_cms.a",
        args.prefix / "lib/libhwy.a",
        args.prefix / "lib/libbrotlidec.a",
        args.prefix / "lib/libbrotlienc.a",
        args.prefix / "lib/libbrotlicommon.a",
    ]
    if stamp.exists() and stamp.read_text().strip() == key and all(p.exists() for p in required):
        return
    src = args.work / "libjxl"
    build = src / ("build-win" if args.triple else "build-linux")
    if not (src / ".git").exists():
        _run(["git", "init", "-q", str(src)])
        _run(["git", "-C", str(src), "remote", "add", "origin", REPO])
    head = subprocess.run(["git", "-C", str(src), "describe", "--tags", "--exact-match"], capture_output=True, text=True)
    if head.returncode != 0 or head.stdout.strip() != VERSION:
        _run(["git", "-C", str(src), "fetch", "-q", "--depth", "1", "origin", "tag", VERSION])
        _run(["git", "-C", str(src), "checkout", "-q", "--force", "FETCH_HEAD"])
    _run(["git", "-C", str(src), "submodule", "update", "-q", "--init", "--depth", "1", *SUBMODULES])
    if build.exists():
        shutil.rmtree(build)
    _run(["cmake", "-S", str(src), "-B", str(build), "-G", "Ninja", *target_flags, *common_flags])
    _run(["cmake", "--build", str(build), "--parallel", str(args.jobs)])
    _run(["cmake", "--install", str(build)])
    for lib in ("libhwy.a", "libbrotlidec.a", "libbrotlienc.a", "libbrotlicommon.a"):
        dst = args.prefix / "lib" / lib
        if not dst.exists():
            found = list(build.rglob(lib))
            if found:
                shutil.copy2(found[0], dst)
    for p in required:
        if not p.exists():
            raise SystemExit(f"missing built libjxl archive: {p}")
    stamp.write_text(key + "\n")


if __name__ == "__main__":
    main()

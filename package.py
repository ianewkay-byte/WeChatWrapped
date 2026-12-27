#!/usr/bin/env python3
"""Package 微信年鉴 into rootless/rootful debs and a universal release zip."""
from pathlib import Path
import gzip
import hashlib
import io
import tarfile
import zipfile

ROOT = Path(__file__).resolve().parent
DIST = ROOT / "dist"
VERSION = "1.0.0"
PKG = "com.tencent.wrapped"
NAME = "Wrapped"

DYLIB = DIST / f"{NAME}.dylib"
PLIST = DIST / "com.tencent.xin.wrapped.plist"


def tar_gz(entries):
    stream = io.BytesIO()
    with tarfile.open(fileobj=stream, mode="w", format=tarfile.USTAR_FORMAT) as archive:
        for name, mode, data in entries:
            info = tarfile.TarInfo(name)
            info.mode = mode
            info.mtime = 0
            info.uid = info.gid = 0
            info.uname = info.gname = "root"
            if data is None:
                info.type = tarfile.DIRTYPE
                archive.addfile(info)
            else:
                info.size = len(data)
                archive.addfile(info, io.BytesIO(data))
    return gzip.compress(stream.getvalue(), mtime=0)


def ar_archive(files):
    out = bytearray(b"!<arch>\n")
    for name, data in files:
        header = f'{name + "/":<16}{0:<12}{0:<6}{0:<6}{"100644":<8}{len(data):<10}`\n'.encode("ascii")
        if len(header) != 60:
            raise ValueError("Invalid ar header")
        out.extend(header)
        out.extend(data)
        if len(data) % 2:
            out.extend(b"\n")
    return bytes(out)


def make_deb(arch, prefix, output):
    control = (
        f"Package: {PKG}\n"
        f"Name: 微信年鉴\n"
        f"Version: {VERSION}\n"
        f"Architecture: {arch}\n"
        "Maintainer: WeChatWrapped\n"
        "Author: WeChatWrapped\n"
        "Section: Tweaks\n"
        "Depends: firmware (>= 13.0)\n"
        f"Installed-Size: {(len(DYLIB.read_bytes()) + 1023) // 1024}\n"
        "Description: 微信年度报告（本机离线统计、悬浮球入口、导出长图）\n"
    ).encode("utf-8")

    folder = prefix + "Library/MobileSubstrate/DynamicLibraries/"
    dirs = []
    parts = folder.strip("/").split("/")
    for i in range(1, len(parts) + 1):
        dirs.append(("/".join(parts[:i]), 0o755, None))
    data_entries = dirs + [
        (folder + f"{NAME}.dylib", 0o755, DYLIB.read_bytes()),
        (folder + "com.tencent.xin.wrapped.plist", 0o644, PLIST.read_bytes()),
    ]
    payload = tar_gz(data_entries)
    control_tar = tar_gz([("control", 0o644, control)])
    archive = ar_archive([
        ("debian-binary", b"2.0\n"),
        ("control.tar.gz", control_tar),
        ("data.tar.gz", payload),
    ])
    output.write_bytes(archive)
    print("written", output)


def main():
    if not DYLIB.exists() or not PLIST.exists():
        raise SystemExit("missing dylib or plist in dist/")

    rootless = DIST / f"{NAME}_{VERSION}_iphoneos-arm64.deb"
    rootful = DIST / f"{NAME}_{VERSION}_iphoneos-arm.deb"
    make_deb("iphoneos-arm64", "var/jb/", rootless)
    make_deb("iphoneos-arm", "", rootful)

    bundle = DIST / f"WeChatWrapped-{VERSION}.zip"
    files = [
        (DYLIB, "core/Wrapped.dylib"),
        (PLIST, "core/com.tencent.xin.wrapped.plist"),
        (rootless, f"jailbreak/{rootless.name}"),
        (rootful, f"jailbreak/{rootful.name}"),
        (ROOT / "Tools" / "wrapped-patcher.py", "selfsign/wrapped-patcher.py"),
    ]
    docs = [
        (ROOT / "README.md", "README.md"),
        (ROOT / "INSTALL.md", "INSTALL.md"),
        (ROOT / "ThirdParty" / "zstd-LICENSE.txt", "LICENSES/zstd-LICENSE.txt"),
    ]
    with zipfile.ZipFile(bundle, "w", zipfile.ZIP_DEFLATED) as archive:
        for source, target in files + docs:
            if source.exists():
                archive.write(source, target)
    print("written", bundle)

    artifact_names = [
        f"{NAME}.dylib",
        "com.tencent.xin.wrapped.plist",
        bundle.name,
        rootless.name,
        rootful.name,
    ]
    lines = []
    for name in artifact_names:
        path = DIST / name
        if path.exists():
            lines.append(hashlib.sha256(path.read_bytes()).hexdigest() + "  " + name)
    (DIST / "SHA256SUMS").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("artifacts ready in", DIST)


if __name__ == "__main__":
    main()

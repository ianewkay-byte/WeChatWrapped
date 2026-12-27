#!/usr/bin/env python3
"""Inject Wrapped.dylib into a *decrypted* WeChat IPA.

Usage:
    python3 wrapped-patcher.py <decrypted-WeChat.ipa> <Wrapped.dylib> <out.ipa>

Dependency:
    python3 -m pip install lief

The output IPA has an extra LC_LOAD_DYLIB at @executable_path/Frameworks/Wrapped.dylib
and Wrapped.dylib copied into payload/WeChat.app/Frameworks/. Its original code
signature is removed; sign it with Feather / ESign / Sideloadly / SideStore or let
TrollStore install the registered package.
"""
from __future__ import annotations

import plistlib
import sys
import tempfile
import zipfile
from pathlib import Path

LOAD_PATH = "@executable_path/Frameworks/Wrapped.dylib"
DYLIB_RELATIVE = "Frameworks/Wrapped.dylib"


def fail(message: str, code: int = 1) -> None:
    print(f"[x] {message}", file=sys.stderr)
    raise SystemExit(code)


def find_main_binary(zf: zipfile.ZipFile) -> tuple[str, str]:
    names = set(zf.namelist())
    candidates = [
        name for name in names
        if name.startswith("Payload/")
        and name.endswith(".app/Info.plist")
        and name.count("/") == 2
    ]
    if not candidates:
        fail("IPA 里没有找到 Payload/*.app/Info.plist")
    info_name = sorted(candidates, key=len)[0]
    app_prefix = info_name[: -len("Info.plist")]
    try:
        info = plistlib.loads(zf.read(info_name))
    except Exception as exc:  # noqa: BLE001
        fail(f"Info.plist 解析失败: {exc}")
    executable = info.get("CFBundleExecutable") or "WeChat"
    binary = app_prefix + executable
    if binary not in names:
        fail(f"IPA 里没有找到主程序 {binary}")
    return app_prefix, binary


def is_encrypted(binary) -> bool:
    try:
        if not binary.has_encryption_info:
            return False
        enc = binary.encryption_info
        if enc is None:
            return False
        cid = getattr(enc, "crypt_id", None)
        if cid is None:
            cid = getattr(enc, "cryptid", 0)
        return bool(cid)
    except Exception:  # noqa: BLE001
        return False


def inject_binary(binary_bytes: bytes, work: Path, label: str) -> bytes:
    import lief

    source = work / f"source-{label}"
    target = work / f"patched-{label}"
    source.write_bytes(binary_bytes)
    fat = lief.MachO.parse(str(source))
    if fat is None or fat.size == 0:
        fail("LIEF 无法解析主程序 Mach-O")

    changed = False
    for index in range(fat.size):
        binary = fat.at(index)
        if binary is None:
            continue
        if is_encrypted(binary):
            fail(
                "这个 IPA 仍是 App Store 加密包（FairPlay）。请先用你自己设备上的已解密 IPA；"
                "加密包注入后启动会失败。"
            )
        existing = binary.find_library(LOAD_PATH)
        if existing is not None:
            print(f"[*] slice {index}: 已经包含 {LOAD_PATH}，跳过注入")
            continue
        try:
            if binary.has_code_signature:
                binary.remove_signature()
        except Exception as exc:  # noqa: BLE001
            print(f"[!] slice {index}: 移除签名失败（稍后重签会覆盖）: {exc}")
        added = binary.add_library(LOAD_PATH)
        if added is None or binary.find_library(LOAD_PATH) is None:
            fail(f"slice {index}: 添加 LC_LOAD_DYLIB 失败（二进制可能缺少可用头部空间）")
        changed = True
        print(f"[+] slice {index}: 已添加 {LOAD_PATH}")

    if not changed:
        return binary_bytes

    if fat.size == 1:
        binary = fat.at(0)
        if binary is None:
            fail("Mach-O 解析结果为空")
        binary.write(str(target))
    else:
        fat.write(str(target))
    patched = target.read_bytes()

    check = lief.MachO.parse(str(target))
    if check is None:
        fail("写出的 Mach-O 无法再次解析")
    for index in range(check.size):
        binary = check.at(index)
        if binary is not None and binary.find_library(LOAD_PATH) is None:
            fail(f"校验失败: slice {index} 里没有 {LOAD_PATH}")
    return patched


def main() -> None:
    if len(sys.argv) != 4:
        print(__doc__)
        raise SystemExit(2)
    ipa_path = Path(sys.argv[1]).expanduser()
    dylib_path = Path(sys.argv[2]).expanduser()
    output_path = Path(sys.argv[3]).expanduser()
    if not ipa_path.is_file():
        fail(f"找不到 IPA: {ipa_path}")
    if not dylib_path.is_file():
        fail(f"找不到 dylib: {dylib_path}")
    if output_path.resolve() == ipa_path.resolve():
        fail("输出路径请与输入 IPA 分开，保留原始文件")
    try:
        import lief  # noqa: F401
    except ImportError:
        fail("缺少依赖，请先运行: python3 -m pip install lief")

    dylib_bytes = dylib_path.read_bytes()
    if len(dylib_bytes) < 1000:
        fail("dylib 看起来是空的或已损坏")

    with tempfile.TemporaryDirectory(prefix="wrapped-patcher-") as tmp:
        work = Path(tmp)
        with zipfile.ZipFile(ipa_path, "r") as source_zip:
            app_prefix, binary_name = find_main_binary(source_zip)
            dylib_name = app_prefix + DYLIB_RELATIVE
            binary_bytes = source_zip.read(binary_name)
            print(f"[*] App: {app_prefix}")
            print(f"[*] 主程序: {binary_name} ({len(binary_bytes)} bytes)")
            patched_binary = inject_binary(binary_bytes, work, "main")

            output_path.parent.mkdir(parents=True, exist_ok=True)
            temp_output = output_path.with_suffix(output_path.suffix + ".tmp")
            with zipfile.ZipFile(temp_output, "w", zipfile.ZIP_DEFLATED) as target_zip:
                for info in source_zip.infolist():
                    if info.filename == dylib_name:
                        continue
                    entry = zipfile.ZipInfo(info.filename, date_time=info.date_time)
                    entry.external_attr = info.external_attr
                    entry.compress_type = info.compress_type
                    if info.is_dir():
                        target_zip.writestr(entry, b"")
                        continue
                    data = source_zip.read(info.filename)
                    if info.filename == binary_name:
                        data = patched_binary
                    target_zip.writestr(entry, data)

                entry = zipfile.ZipInfo(dylib_name)
                entry.external_attr = 0o100755 << 16
                entry.compress_type = zipfile.ZIP_DEFLATED
                target_zip.writestr(entry, dylib_bytes)
            temp_output.replace(output_path)

    print(f"[+] 已写出: {output_path}")
    print("[*] 下一步: 用 Feather / ESign / Sideloadly / SideStore 使用你自己的证书重签；")
    print("    或在巨魔设备上用 TrollFools 直接注入 core/Wrapped.dylib（更省事）。")


if __name__ == "__main__":
    main()

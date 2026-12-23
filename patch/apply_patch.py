#!/usr/bin/env python3
"""奥拉星AUR v1.2.0 自注册补丁打包脚本

将修改后的 login.gdc / login.tscn 追加写入 PCK 副本，并更新 PCK 目录表对应条目
（偏移、大小、MD5）。原始文件不会被修改。

用法:
    python apply_patch.py --src-dir "D:/奥拉星AUR_v1.4.0电脑版" \
                          --dst-dir "D:/奥拉星AUR_v1.4.0电脑版_自注册版" \
                          --login-gdc patch/out/login_patched.gdc \
                          --login-tscn patch/login_patched.tscn
"""
import argparse
import hashlib
import os
import shutil
import struct
import sys

EXE_NAME = "奥拉星AURv1.2.0_电脑版.exe"
PCK_NAME = "奥拉星AURv1.2.0_电脑版.pck"
LOADING_PATH = "scenes/tscn_loading.tscn"
MUSEUM_PATH = "地图/异空间的子场景/艺术之都/艺术馆.tscn"


def parse_pck(f):
    """解析 Godot 4 PCK 目录，返回 (file_base, entries, header_count_pos)。"""
    f.seek(0)
    magic = f.read(4)
    if magic != b"GDPC":
        raise ValueError("不是有效的 Godot PCK 文件")
    pack_version, ver_major, ver_minor, ver_patch, pack_flags = struct.unpack("<5I", f.read(20))
    file_base = struct.unpack("<Q", f.read(8))[0]
    f.seek(96)
    count = struct.unpack("<I", f.read(4))[0]
    entries = {}
    for _ in range(count):
        entry_pos = f.tell()
        (path_len,) = struct.unpack("<I", f.read(4))
        raw = f.read(path_len)
        path = raw.rstrip(b"\0").decode("utf-8")
        pad = (4 - (path_len % 4)) % 4
        if pad:
            f.read(pad)
        field_pos = f.tell()
        offset, size = struct.unpack("<QQ", f.read(16))
        md5 = f.read(16)
        (flags,) = struct.unpack("<I", f.read(4))
        entries[path] = {
            "entry_pos": entry_pos,
            "offset": offset,
            "size": size,
            "md5": md5,
            "flags": flags,
            "field_pos": field_pos,
        }
    return file_base, entries, pack_version, (ver_major, ver_minor, ver_patch), pack_flags


def copy_with_progress(src, dst):
    total = os.path.getsize(src)
    copied = 0
    buf_size = 32 * 1024 * 1024
    with open(src, "rb") as fi, open(dst, "wb") as fo:
        while True:
            chunk = fi.read(buf_size)
            if not chunk:
                break
            fo.write(chunk)
            copied += len(chunk)
            pct = copied * 100 // total
            print(f"\r  {os.path.basename(src)}: {pct:3d}% ({copied // (1024 * 1024)}/{total // (1024 * 1024)} MB)", end="")
    print()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src-dir", required=True)
    ap.add_argument("--dst-dir", required=True)
    ap.add_argument("--login-gdc", required=True)
    ap.add_argument("--login-tscn", required=True)
    ap.add_argument("--loading-tscn", default="", help="替换加载页场景（去除 QQ 群文案后的 tscn）")
    ap.add_argument("--museum-tscn", default="", help="替换艺术馆场景（去除 QQ 群文案后的 tscn）")
    args = ap.parse_args()

    src_pck = os.path.join(args.src_dir, PCK_NAME)
    src_exe = os.path.join(args.src_dir, EXE_NAME)
    if not os.path.isfile(src_pck) or not os.path.isfile(src_exe):
        print("找不到原始 exe 或 pck")
        return 1
    os.makedirs(args.dst_dir, exist_ok=True)
    dst_exe = os.path.join(args.dst_dir, EXE_NAME)
    dst_pck = os.path.join(args.dst_dir, PCK_NAME)
    if os.path.exists(dst_exe) and os.path.getsize(dst_exe) != os.path.getsize(src_exe):
        print("目标目录已存在不同大小的 exe，请确认目标目录")
        return 1

    payloads = {
        "开始和登录/login.gdc": open(args.login_gdc, "rb").read(),
        "开始和登录/login.tscn": open(args.login_tscn, "rb").read(),
    }
    if args.loading_tscn:
        payloads[LOADING_PATH] = open(args.loading_tscn, "rb").read()
    if args.museum_tscn:
        payloads[MUSEUM_PATH] = open(args.museum_tscn, "rb").read()

    print("[1/4] 复制 exe ...")
    if os.path.exists(dst_exe):
        ex_same = os.path.getsize(dst_exe) == os.path.getsize(src_exe)
        if ex_same:
            print("  exe 已存在，跳过复制")
        else:
            shutil.copy2(src_exe, dst_exe)
    else:
        shutil.copy2(src_exe, dst_exe)

    print("[2/4] 复制 PCK（约 4.9GB，请稍候）...")
    copy_with_progress(src_pck, dst_pck)

    print("[3/4] 追加新文件并更新 PCK 目录表 ...")
    with open(dst_pck, "r+b") as f:
        file_base, entries, pack_version, ver, flags = parse_pck(f)
        print(f"  PCK v{pack_version} / Godot {ver[0]}.{ver[1]}.{ver[2]} / files={len(entries)} / file_base={file_base:#x}")
        new_ranges = {}
        for path, data in payloads.items():
            if path not in entries:
                print(f"  找不到目录条目: {path}")
                return 1
            # 每次写入前都回到文件末尾（更新目录条目会移动文件指针）
            f.seek(0, os.SEEK_END)
            # 8 字节对齐
            end_pos = f.tell()
            pad = (8 - (end_pos % 8)) % 8
            if pad:
                f.write(b"\0" * pad)
                end_pos += pad
            abs_offset = end_pos
            f.write(data)
            end_pos += len(data)
            digest = hashlib.md5(data).digest()
            ent = entries[path]
            rel_offset = abs_offset - file_base
            f.seek(ent["field_pos"])
            f.write(struct.pack("<QQ", rel_offset, len(data)))
            f.write(digest)
            f.write(struct.pack("<I", ent["flags"]))
            new_ranges[path] = (abs_offset, abs_offset + len(data))
            print(f"  {path}: {ent['size']} -> {len(data)} 字节, offset {rel_offset:#x}, md5 {digest.hex()}")
        # 清零被替换文件的旧数据区（目录已指向新副本，旧区间不再被引用），避免包内残留旧文案
        for path in payloads:
            ent = entries[path]
            old_start = file_base + ent["offset"]
            old_end = old_start + ent["size"]
            overlap = False
            for p2, e2 in entries.items():
                if p2 == path:
                    continue
                if p2 in new_ranges:
                    s2, e2r = new_ranges[p2]
                else:
                    s2 = file_base + e2["offset"]
                    e2r = s2 + e2["size"]
                if old_start < e2r and s2 < old_end:
                    overlap = True
                    break
            if overlap:
                print(f"  跳过清零（旧数据区与其他条目重叠）: {path}")
                continue
            f.seek(old_start)
            f.write(b"\0" * ent["size"])
            print(f"  清零旧数据: {path} ({ent['size']} 字节 @ {old_start:#x})")
        f.flush()
        os.fsync(f.fileno())

    print("[4/4] 校验补丁后的 PCK ...")
    with open(dst_pck, "rb") as f:
        file_base2, entries2, _, _, _ = parse_pck(f)
        ok = True
        for path, data in payloads.items():
            ent = entries2[path]
            f.seek(file_base2 + ent["offset"])
            check = f.read(ent["size"])
            same = check == data and hashlib.md5(check).digest() == ent["md5"]
            print(f"  {path}: {'OK' if same else 'FAIL'}")
            ok = ok and same
    if not ok:
        print("校验失败")
        return 1
    print("补丁完成 ->", args.dst_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())

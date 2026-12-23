#!/usr/bin/env python3
"""奥拉星AUR v1.2.0 原版账号算法复现工具（CTF 本地研究用途）

原版账号体系完全在本地，公式来自 res://开始和登录/login.gd（编译为 login.gdc）：

  设备哈希 device_hash = SHA256("AOLA-DUODUO-DEVICE-V1:" + OS.get_name() + ":" + OS.get_unique_id())
  多多号   duoduo_id   = int(device_hash[0:15], 16) % 9_000_000_000 + 1_000_000_000
  登录密码 password   = int(SHA256("AOLA-LOGIN-2026-OFFLINE-DUODUO-V1:" + duoduo_id + ":AOLA")[0:15], 16) % 90_000_000 + 10_000_000

用法:
  python keygen.py password <10位多多号>          # 按原版算法计算管理员发放的密码
  python keygen.py duoduo <64位device_hash>      # 由设备哈希推导本机多多号
  python keygen.py identity-info                 # 读取本机身份文件并给出对应原版密码
"""
import hashlib
import json
import os
import sys

DEVICE_NAMESPACE = "AOLA-DUODUO-DEVICE-V1"
PASSWORD_KEY = "AOLA-LOGIN-" + "2026-OFFLINE-" + "DUODUO-V1"
IDENTITY_PATH = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "奥拉星", "aola_login_identity.json")


def device_hash(raw_unique_id: str, os_name: str = "Windows") -> str:
    return hashlib.sha256(f"{DEVICE_NAMESPACE}:{os_name}:{raw_unique_id}".encode("utf-8")).hexdigest()


def duoduo_id_from_device_hash(dh: str) -> str:
    return str(int(dh[:15], 16) % 9_000_000_000 + 1_000_000_000)


def legacy_password(duoduo_id: str) -> str:
    digest = hashlib.sha256(f"{PASSWORD_KEY}:{duoduo_id}:AOLA".encode("utf-8")).hexdigest()
    return str(int(digest[:15], 16) % 90_000_000 + 10_000_000)


def main() -> int:
    args = sys.argv[1:]
    if len(args) == 2 and args[0] == "password":
        print(legacy_password(args[1]))
        return 0
    if len(args) == 2 and args[0] == "duoduo":
        print(duoduo_id_from_device_hash(args[1]))
        return 0
    if args in (["identity-info"], []):
        if not os.path.isfile(IDENTITY_PATH):
            print(f"未找到本机身份文件: {IDENTITY_PATH}")
            return 1
        data = json.load(open(IDENTITY_PATH, encoding="utf-8"))
        did = str(data.get("duoduo_id", ""))
        print(f"身份文件      : {IDENTITY_PATH}")
        print(f"device_hash   : {data.get('device_hash', '')}")
        print(f"duoduo_id     : {did}")
        print(f"authorized    : {data.get('authorized')}")
        print(f"registered_locally: {data.get('registered_locally', False)}")
        if data.get("password_hash"):
            print("登录方式      : 补丁版本地密码（password_salt/password_hash）")
        else:
            print(f"原版密码      : {legacy_password(did) if did else '(无)'}")
        return 0
    print(__doc__)
    return 1


if __name__ == "__main__":
    sys.exit(main())

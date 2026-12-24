#!/usr/bin/env python3
"""Stage a signed HeartLake APK and atomically replace its update manifest."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--notes", default="")
    parser.add_argument("--force", action="store_true", help="强制要求用户更新到此版本")
    parser.add_argument("--min-build", type=int, default=None, help="低于此 build 号的客户端强制更新")
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[1] / "deploy/updates")
    args = parser.parse_args()
    sdk = Path(os.getenv("ANDROID_HOME") or os.getenv("ANDROID_SDK_ROOT") or Path.home() / "Android/Sdk")
    tools = sorted((sdk / "build-tools").glob("*/aapt"))
    if not tools:
        parser.error("请安装 Android SDK Build Tools 并配置 ANDROID_HOME")
    aapt = tools[-1]
    if not 0 < args.apk.stat().st_size <= 512 * 1024 * 1024:
        parser.error("APK 大小超出客户端范围")
    subprocess.run([aapt.with_name('apksigner'), "verify", args.apk], check=True)
    package = subprocess.check_output([aapt, "dump", "badging", args.apk], text=True)
    fields = dict(re.findall(r"(\w+)='([^']*)'", package.splitlines()[0]))
    if fields.get("name") != "com.heartlake.heart_lake" or "application-debuggable" in package:
        parser.error("只接受心湖正式构建")
    build = int(fields["versionCode"])
    filename = f"heartlake-{build}.apk"
    args.out.mkdir(parents=True, exist_ok=True)
    manifest = args.out / "android.json"
    if build <= 0 or (manifest.exists() and json.loads(manifest.read_text())["build"] >= build):
        parser.error("请增加 versionCode")
    with tempfile.TemporaryDirectory(dir=args.out) as path:
        staged = Path(path) / filename
        shutil.copyfile(args.apk, staged)
        with staged.open("rb") as stream:
            digest = hashlib.sha256()
            for block in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(block)
        data = dict(build=build, version=fields["versionName"], size=staged.stat().st_size,
                    notes=args.notes, url=filename, sha256=digest.hexdigest())
        if args.force:
            data["force"] = True
        if args.min_build is not None:
            data["min_build"] = args.min_build
        index = Path(path) / "android.json"
        index.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
        staged.chmod(0o644)
        index.chmod(0o644)
        staged.replace(args.out / filename)
        index.replace(manifest)
    print(manifest)


if __name__ == "__main__":
    main()

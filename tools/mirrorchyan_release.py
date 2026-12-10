"""从滚动 Release 清单选择当前 APK 和 rootfs，避免混入历史版本。

Selects the current APKs and rootfs archives from the rolling release manifest.
"""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import uuid
from urllib.parse import unquote

import cnb_release as cnb


SOURCE_REPO = "wess09/AzurPilot-for-Android"


def resolve(manifest: dict, release: dict) -> dict:
    """校验五个 APK 和两个 rootfs，并用归档哈希区分同版本的 rootfs 重建。

    Validates five APKs and two rootfs archives, distinguishing rootfs rebuilds by archive hash.
    """
    if release["tag_name"] != cnb.RELEASE_TAG or release.get("draft"):
        raise ValueError("MirrorChyan must use the published rolling release")
    cnb.validate_source_urls(manifest, SOURCE_REPO, cnb.RELEASE_TAG)
    if not isinstance(manifest.get("updateApks"), dict):
        raise ValueError("Missing per-ABI update APK metadata")

    packages = []
    for rid, field in (
        ("AzurPilotAndroid", "fullApks"),
        ("AzurPilotAndroidUpdate", "updateApks"),
    ):
        for abi in cnb.ABIS:
            entry = manifest[field][abi]
            packages.append({"rid": rid, "os": "android",
                             "arch": "arm64" if abi == "arm64-v8a" else abi,
                             "filename": unquote(entry["url"].rsplit("/", 1)[-1]),
                             "sha256": entry["sha256"], "size": entry["size"]})
    packages.append({"rid": "AzurPilotAndroidUpdate", "os": "android", "arch": "",
                     "filename": unquote(manifest["apkUrl"].rsplit("/", 1)[-1]),
                     "sha256": manifest["apkSha256"], "size": manifest["apkSize"]})
    for package in packages:
        package["version"] = manifest["versionName"]

    runtime_versions = {}
    for abi in cnb.ABIS:
        entry = manifest["runtimes"][abi]
        version = entry.get("version")
        # avp2.<abi>.<序号>.<commit>.<image>：串里已含 image 段（归档哈希前缀），
        # 直接作上传版本；同一序号的重构建归档哈希不同，版本串天然区分。
        # avp2.<abi>.<seq>.<commit>.<image> already carries the image segment (archive
        # hash prefix), so it is uploaded as-is; rebuilds of the same sequence differ
        # in their archive hash and thus in their version string.
        if not isinstance(version, str) or not re.fullmatch(
                r"avp2\.[\w-]+\.\d+\.[0-9a-f]{6,40}\.[0-9a-f]{6,16}", version):
            raise ValueError(f"Invalid rootfs version: {abi}")
        if not version.endswith(f".{entry['sha256'][:16]}"):
            raise ValueError(f"Rootfs version image segment does not match archive: {abi}")
        runtime_versions[abi] = version
        packages.append({"rid": "AzurPilotAndroidRootfs", "os": "",
                         "arch": "arm64" if abi == "arm64-v8a" else abi,
                         "filename": unquote(entry["url"].rsplit("/", 1)[-1]), "version": version,
                         "sha256": entry["sha256"], "size": entry["size"]})

    available = {asset["name"]: asset for asset in release["assets"]}
    for package in packages:
        asset = available.get(package["filename"])
        if not asset or asset["state"] != "uploaded" or asset["size"] != package["size"]:
            raise ValueError(f"Current release asset is missing or incomplete: {package['filename']}")

    return {"version": manifest["versionName"], "matrix": json.dumps({"include": packages}),
            "arm64_rootfs_version": runtime_versions["arm64-v8a"],
            "x86_64_rootfs_version": runtime_versions["x86_64"],
            "release_note": release.get("body") or f"AzurPilot for Android {manifest['versionName']}"}


def write_outputs(values: dict, output: Path) -> None:
    """安全写入 Actions 输出，包括可能包含多行文本的发布说明。

    Writes Actions outputs safely, including release notes containing multiple lines.
    """
    with output.open("a", encoding="utf-8") as stream:
        for key, value in values.items():
            delimiter = uuid.uuid4().hex
            while delimiter in value.splitlines():
                delimiter = uuid.uuid4().hex
            stream.write(f"{key}<<{delimiter}\n{value}\n{delimiter}\n")


def main() -> None:
    """读取上游已发布清单，不下载历史产物或重新构建。

    Reads the published upstream manifest without downloading historical assets or rebuilding.
    """
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", default=cnb.RELEASE_TAG)
    parser.add_argument("--output", default=os.environ.get("GITHUB_OUTPUT"), type=Path)
    args = parser.parse_args()
    if args.tag not in ("", cnb.RELEASE_TAG):
        parser.error(f"Only {cnb.RELEASE_TAG} is supported")
    if args.output is None:
        parser.error("--output or GITHUB_OUTPUT is required")

    release = json.loads(subprocess.check_output(
        ["gh", "api", f"repos/{SOURCE_REPO}/releases/tags/{cnb.RELEASE_TAG}"],
        encoding="utf-8"))
    directory = Path("tools/.cache/mirrorchyan")
    directory.mkdir(parents=True, exist_ok=True)
    subprocess.run(["gh", "release", "download", cnb.RELEASE_TAG, "--repo", SOURCE_REPO,
                    "--pattern", "latest.json", "--dir", str(directory), "--clobber"], check=True)
    manifest = json.loads((directory / "latest.json").read_text(encoding="utf-8"))
    outputs = resolve(manifest, release)
    write_outputs(outputs, args.output)
    print(f"MirrorChyan version: {outputs['version']}")
    for package in json.loads(outputs["matrix"])["include"]:
        print(f"{package['filename']} -> {package['rid']} / {package['os']} / "
              f"{package['arch']} / {package['version']}")


if __name__ == "__main__":
    main()

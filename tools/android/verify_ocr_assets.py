#!/usr/bin/env python3
"""校验 APK 的 MNN 模型、桥接库与 Runtime overlay。

Verifies the APK's MNN models, native bridge, and runtime overlays.
"""

import argparse
import hashlib
import json
from pathlib import Path
import zipfile


def verify(archive):
    """按模型清单检查每个文件，并逐 ABI 核对 JNI 库。 / Checks manifest entries and JNI libraries for every packaged ABI."""
    names = set(archive.namelist())
    manifest = json.loads(archive.read("assets/ocr/manifest.json"))
    if manifest.get("version") != 2 or len(manifest.get("models", [])) != 6:
        raise ValueError("Expected the six model descriptors in OCR manifest format 2")
    if any(name.startswith("assets/ocr/") and name.endswith(".onnx") for name in names):
        raise ValueError("Original ONNX weights must not be bundled")
    for model in manifest["models"]:
        conversion = model["mnn"]
        with archive.open("assets/ocr/" + conversion["asset"]) as stream:
            actual = hashlib.file_digest(stream, "sha256").hexdigest()
        if actual != conversion["sha256"]:
            raise ValueError(f"OCR model checksum mismatch: {conversion['asset']}")

    abis = {name.split("/")[1] for name in names if name.startswith("lib/") and name.endswith(".so")}
    if not abis or abis - {"arm64-v8a", "x86_64"}:
        raise ValueError(f"Unexpected native ABIs: {sorted(abis)}")
    required = {"libMNN.so", "libocrmnn.so", "libproot.so"}
    for abi in abis:
        missing = {f"lib/{abi}/{library}" for library in required} - names
        if missing:
            raise ValueError(f"Missing native libraries: {sorted(missing)}")

    required_assets = {
        "assets/ocr/test/sample.png",
        "assets/ocr/upstream-LICENSE.txt",
        "assets/overlays/android_host.py",
        "assets/overlays/android_update.py",
        "assets/overlays/sitecustomize.py",
    }
    if missing := required_assets - names:
        raise ValueError(f"Missing runtime assets: {sorted(missing)}")


def main():
    """校验命令行指定的 APK。 / Verifies APKs specified on the command line."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apks", nargs="+", type=Path)
    for path in parser.parse_args().apks:
        with zipfile.ZipFile(path) as archive:
            verify(archive)
        print(f"OCR assets verified: {path.name}")


if __name__ == "__main__":
    main()

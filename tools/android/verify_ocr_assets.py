#!/usr/bin/env python3
"""校验 APK 与 Runtime 归档的 OCR 模型、桥接库与 Runtime overlay。

Verifies OCR models, native bridges, and runtime overlays for the APK and runtime archive.

两种形态：默认校验纯净 APK（不得内置权重与 rootfs）；--runtime 校验合并分发的
Runtime 归档（ocr-models/ 必须与 APK 侧 manifest.json 完全一致）。

Two modes: by default verifies the pure APK (no weights and no rootfs may be bundled);
--runtime verifies the merged runtime archive (ocr-models/ must match the APK-side
manifest.json exactly).
"""

import argparse
import hashlib
import json
from pathlib import Path
import tarfile
import zipfile

REQUIRED_APK_ASSETS = {
    "assets/ocr/test/sample.png",
    "assets/ocr/upstream-LICENSE.txt",
    "assets/overlays/android_host.py",
    "assets/overlays/sitecustomize.py",
}


def verify_manifest(manifest):
    """校验模型清单结构。 / Validates the model manifest structure."""
    if manifest.get("version") != 2 or len(manifest.get("models", [])) != 6:
        raise ValueError("Expected the six model descriptors in OCR manifest format 2")


def verify_apk(archive):
    """纯净 APK：manifest 在包内、权重与 rootfs 一律不得内置。 / Pure APK: manifest present, weights and rootfs must be absent."""
    names = set(archive.namelist())
    manifest = json.loads(archive.read("assets/ocr/manifest.json"))
    verify_manifest(manifest)
    bundled = [name for name in names
               if (name.startswith("assets/ocr/") and name.endswith((".onnx", ".mnn")))
               or name.startswith("assets/rootfs/")]
    if bundled:
        raise ValueError(f"Pure APK must not bundle model weights or runtime archives: {sorted(bundled)}")

    abis = {name.split("/")[1] for name in names if name.startswith("lib/") and name.endswith(".so")}
    if not abis or abis - {"arm64-v8a", "x86_64"}:
        raise ValueError(f"Unexpected native ABIs: {sorted(abis)}")
    required = {"libMNN.so", "libocrmnn.so", "libproot.so"}
    for abi in abis:
        missing = {f"lib/{abi}/{library}" for library in required} - names
        if missing:
            raise ValueError(f"Missing native libraries: {sorted(missing)}")

    if missing := REQUIRED_APK_ASSETS - names:
        raise ValueError(f"Missing runtime assets: {sorted(missing)}")


def verify_runtime_archive(archive_path, manifest_path):
    """合并归档：ocr-models/ 与 APK 侧 manifest.json 的 sha256 逐一对应。 / Merged archive: ocr-models/ entries must match the APK-side manifest.json."""
    manifest_bytes = manifest_path.read_bytes()
    manifest = json.loads(manifest_bytes)
    verify_manifest(manifest)
    expected = {f"ocr-models/{model['mnn']['asset']}": model["mnn"]["sha256"]
                for model in manifest["models"]}
    manifest_entry = "ocr-models/manifest.json"
    expected[manifest_entry] = hashlib.sha256(manifest_bytes).hexdigest()
    seen = set()
    weights = []
    # Read the compressed rootfs once. GNU tar -C "$ROOTFS_DIR" ... . prefixes names with ./.
    with tarfile.open(archive_path, "r|*") as bundle:
        for member in bundle:
            entry = member.name.removeprefix("./")
            if entry not in expected:
                if (not member.isdir() and not entry.startswith("ocr-models/")
                        and entry.endswith((".onnx", ".bin", ".param", ".params"))):
                    weights.append(entry)
                continue
            if not member.isfile() or entry in seen:
                raise ValueError(f"Invalid or duplicate OCR entry: {entry}")
            seen.add(entry)
            digest = hashlib.sha256()
            with bundle.extractfile(member) as stream:
                for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                    digest.update(chunk)
            if digest.hexdigest() != expected[entry]:
                if entry == manifest_entry:
                    raise ValueError("Merged manifest copy does not match the APK-side manifest")
                raise ValueError(f"OCR model checksum mismatch: {entry}")
    for entry in expected:
        if entry not in seen:
            raise ValueError(f"Missing merged OCR model: {entry}")
    if weights:
        raise ValueError(f"Raw OCR weights must stay retired outside ocr-models/: {sorted(weights)[:5]}")


def main():
    """校验命令行指定的 APK 或 Runtime 归档。 / Verifies APKs or a runtime archive given on the command line."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apks", nargs="*", type=Path)
    parser.add_argument("--runtime", type=Path, help="merged rootfs archive to verify")
    parser.add_argument("--manifest", type=Path,
                        help="APK-side manifest.json used to verify --runtime")
    args = parser.parse_args()
    if args.runtime is not None:
        if args.apks or args.manifest is None:
            parser.error("--runtime requires --manifest and no APK arguments")
        verify_runtime_archive(args.runtime, args.manifest)
        print(f"Merged OCR models verified: {args.runtime.name}")
        return
    if not args.apks:
        parser.error("provide APK paths or --runtime with --manifest")
    for path in args.apks:
        with zipfile.ZipFile(path) as archive:
            verify_apk(archive)
        print(f"Pure APK assets verified: {path.name}")


if __name__ == "__main__":
    main()

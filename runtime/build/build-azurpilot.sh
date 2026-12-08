#!/usr/bin/env bash
# 构建 AzurPilot for Android rootfs（CI 由 rootfs.yml 调用，也可本地执行）。
# Builds the AzurPilot for Android Ubuntu 24.04 PRoot rootfs with MNN KServe OCR wiring
# and Android overlay compatibility layers.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK_DIR="${WORK_DIR:-$REPO_ROOT/.tmp/azurpilot-build}"
ROOTFS_DIR="$WORK_DIR/rootfs"
DIST_DIR="${DIST_DIR:-$REPO_ROOT/dist}"
SOURCE_REPO="${AZURPILOT_REPO:-https://github.com/wess09/AzurPilot.git}"
SOURCE_BRANCH="${AZURPILOT_BRANCH:-dev}"
NODE_VERSION=24.21.0
SOURCE_REF="${AZURPILOT_REF:-c49b38a1b65cc00beba1a63dc9337b1e88a694b2}"
TARGET_ABI="${AZURPILOT_ABI:-arm64-v8a}"
ROOTFS_EXECUTOR="${ROOTFS_EXECUTOR:-chroot}"
case "$ROOTFS_EXECUTOR" in
    chroot|proot) ;;
    *) echo "Unsupported rootfs executor: $ROOTFS_EXECUTOR" >&2; exit 1 ;;
esac

case "$TARGET_ABI" in
    arm64-v8a) UBUNTU_ARCH=arm64; HOST_ARCH=aarch64; NODE_ARCH=arm64
        NODE_SHA256=6ad1325edbdb5649c379b75a237147a666c95d4f9ae8d340fef2d1575d289ad2 ;;
    x86_64) UBUNTU_ARCH=amd64; HOST_ARCH=x86_64; NODE_ARCH=x64
        NODE_SHA256=fd8e59d5a511510f6a298afb548f18c7d2b1be404d8b4a27d94fbe49f56cb2d6 ;;
    *) echo "AZURPILOT_ABI 仅支持 arm64-v8a / x86_64，收到：$TARGET_ABI" >&2; exit 1 ;;
esac
BASE_URL="${UBUNTU_BASE:-https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.5-base-$UBUNTU_ARCH.tar.gz}"

if [[ $ROOTFS_EXECUTOR == chroot && $(id -u) -ne 0 ]]; then
    exec sudo -E env "PATH=$PATH" "AZURPILOT_ABI=$TARGET_ABI" bash "$0" "$@"
fi
[[ $(uname -m) == "$HOST_ARCH" ]] || { echo "构建 $TARGET_ABI rootfs 需要原生 $HOST_ARCH runner，当前 $(uname -m)" >&2; exit 1; }
command -v uv >/dev/null || { echo '构建环境需要 uv' >&2; exit 1; }
command -v strip >/dev/null && command -v readelf >/dev/null || { echo '构建环境需要 binutils（strip / readelf）' >&2; exit 1; }
if [[ $ROOTFS_EXECUTOR == proot ]] && ! command -v proot >/dev/null; then
    echo 'PRoot executor requires proot in PATH' >&2; exit 1;
fi

mkdir -p "$WORK_DIR" "$DIST_DIR"
BASE_ARCHIVE="$WORK_DIR/ubuntu-base.tar.gz"
if [[ ! -s $BASE_ARCHIVE ]]; then
    curl -fL --retry 3 "$BASE_URL" -o "$BASE_ARCHIVE"
fi
rm -rf -- "${ROOTFS_DIR:?}/"
mkdir -p "$ROOTFS_DIR"
if [[ $ROOTFS_EXECUTOR == proot ]]; then
    tar -xzf "$BASE_ARCHIVE" -C "$ROOTFS_DIR" --exclude='./dev/*' --exclude='dev/*'
else
    tar -xzf "$BASE_ARCHIVE" -C "$ROOTFS_DIR"
fi

# shellcheck source=runtime/build/guest-env.sh
source "$REPO_ROOT/runtime/build/guest-env.sh"
trap cleanup_guest EXIT
setup_guest
echo "Rootfs guest executor: $ROOTFS_EXECUTOR ($TARGET_ABI)"

guest apt-get -o APT::Update::Error-Mode=any update
guest apt-get install -y --no-install-recommends \
    ca-certificates curl git xz-utils libglib2.0-0t64 libgomp1 libgl1 \
    libstdc++6 libatomic1 libsm6 libxext6 libsndfile1 libvulkan1 python3
guest apt-get clean
rm -f "$ROOTFS_DIR/var/cache/apt/pkgcache.bin" "$ROOTFS_DIR/var/cache/apt/srcpkgcache.bin"

NODE_ARCHIVE="$WORK_DIR/node-v${NODE_VERSION}-linux-${NODE_ARCH}.tar.xz"
if [[ ! -s $NODE_ARCHIVE ]] || ! echo "$NODE_SHA256  $NODE_ARCHIVE" | sha256sum -c --status; then
    curl -fL --retry 3 "https://nodejs.org/dist/v${NODE_VERSION}/$(basename "$NODE_ARCHIVE")" -o "$NODE_ARCHIVE.part"
    echo "$NODE_SHA256  $NODE_ARCHIVE.part" | sha256sum -c -
    mv "$NODE_ARCHIVE.part" "$NODE_ARCHIVE"
fi
echo "$NODE_SHA256  $NODE_ARCHIVE" | sha256sum -c -
tar -xJf "$NODE_ARCHIVE" -C "$ROOTFS_DIR/usr/local" --strip-components=1
guest node --version
guest npm --version
guest git --version

mkdir -p "$ROOTFS_DIR/opt/update-verification/tests" "$ROOTFS_DIR/opt/update-verification/overlays"
cp "$REPO_ROOT/test/runtime/test_android_update.py" "$ROOTFS_DIR/opt/update-verification/tests/"
cp "$REPO_ROOT/runtime/overlays/android_update.py" "$ROOTFS_DIR/opt/update-verification/overlays/"
cp "$REPO_ROOT/runtime/overlays/android_host.py" "$ROOTFS_DIR/opt/update-verification/overlays/"
guest python3 /opt/update-verification/tests/test_android_update.py
rm -rf "$ROOTFS_DIR/opt/update-verification"

cp -L "$(command -v uv)" "$ROOTFS_DIR/usr/local/bin/uv"
guest uv python install 3.14.6

mkdir -p "$ROOTFS_DIR/opt/azurpilot"
git -C "$ROOTFS_DIR/opt/azurpilot" init -q
git -C "$ROOTFS_DIR/opt/azurpilot" remote add origin "$SOURCE_REPO"
git -C "$ROOTFS_DIR/opt/azurpilot" fetch --depth 1 origin "$SOURCE_REF"
git -C "$ROOTFS_DIR/opt/azurpilot" checkout -q --detach FETCH_HEAD
SOURCE_COMMIT="$(git -C "$ROOTFS_DIR/opt/azurpilot" rev-parse HEAD)"

install -m 0644 "$REPO_ROOT/runtime/seeds/deploy-azurpilot.yaml" "$ROOTFS_DIR/opt/azurpilot/config/deploy.yaml"
install -m 0755 "$REPO_ROOT/runtime/seeds/seed_azurpilot.py" "$ROOTFS_DIR/opt/azurpilot/seed_azurpilot.py"
install -m 0755 "$REPO_ROOT/runtime/overlays/android_host.py" "$ROOTFS_DIR/opt/azurpilot/android_host.py"
install -m 0755 "$REPO_ROOT/runtime/build/azurpilot-ocr-gate.py" "$ROOTFS_DIR/opt/azurpilot/azurpilot-ocr-gate.py"

guest /bin/sh -c 'cd /opt/azurpilot && uv sync --frozen --no-dev --python 3.14.6'
VENV_SITE_PACKAGES="$(find "$ROOTFS_DIR/opt/azurpilot/.venv/lib" -maxdepth 2 -type d -name site-packages -print -quit)"
[[ -n "$VENV_SITE_PACKAGES" ]] || { echo 'AzurPilot venv site-packages missing' >&2; exit 1; }

for overlay in \
    sitecustomize.py \
    android_process_compat.py \
    android_equipment.py \
    android_capture.py \
    android_primary_display.py \
    android_ntp.py \
    android_app_launch.py \
    android_device.py \
    android_config_compat.py \
    android_update.py; do
    install -m 0644 "$REPO_ROOT/runtime/overlays/$overlay" "$VENV_SITE_PACKAGES/$overlay"
done
install -m 0644 "$REPO_ROOT/runtime/overlays/android_update.py" "$ROOTFS_DIR/opt/azurpilot/android_update.py"

guest /bin/sh -c 'cd /opt/azurpilot && .venv/bin/python -m module.config.config_updater'

FRONTEND="$ROOTFS_DIR/opt/azurpilot/frontend"
guest /bin/sh -c 'cd /opt/azurpilot/frontend && npm ci --cache /opt/npm-cache --no-audit --no-fund && npm run build'
AZURPILOT_SOURCE="$ROOTFS_DIR/opt/azurpilot" python3 - <<'PY'
import importlib.util, os, pathlib, sys
root = pathlib.Path(os.environ['AZURPILOT_SOURCE'])
sys.path.insert(0, str(root))
spec = importlib.util.spec_from_file_location('azurpilot_frontend', root / 'deploy/frontend.py')
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
(root / 'frontend/dist/.source-fingerprint').write_text(mod.source_fingerprint(root / 'frontend') + '\n')
PY
rm -rf "$FRONTEND/node_modules"

python3 "$REPO_ROOT/runtime/build/compact-runtime.py" "$ROOTFS_DIR" \
    --report "$ROOTFS_DIR/opt/azurpilot/RUNTIME_SIZE_REPORT.json"

guest /bin/sh -c 'cd /opt/azurpilot && AZURPILOT_ANDROID=1 .venv/bin/python -c "import module.config.time_source as clock; assert clock._android_ntp_adapter; print(\"NTP_ADAPTER_OK\")"'
guest /bin/sh -c 'cd /opt/azurpilot && AZURPILOT_ANDROID=1 .venv/bin/python -c "import module.device.method.azurpilot_android as device; assert device.AzurPilotAndroid._android_launch_adapter; assert device.AzurPilotAndroid._android_capture_adapter; assert device.AzurPilotAndroid._android_display_adapter; print(\"DEVICE_ADAPTERS_OK\")"'
guest /bin/sh -c 'cd /opt/azurpilot && AZURPILOT_ANDROID=1 .venv/bin/python -c "import cv2,numpy,scipy,psutil,numba,uvloop,av; import module.api.app, module.device.device; import module.equipment.equipment_code as equipment; assert equipment.EquipmentCodeHandler._android_equipment_adapter; assert psutil.Process.children.__module__ == \"android_process_compat\"; print(\"IMPORTS_OK\")"'

# 先以原权重过质量门，再用 KServe 推理客户端替换并清理重权重。
guest /bin/sh -c 'cd /opt/azurpilot && .venv/bin/python azurpilot-ocr-gate.py'
python3 "$REPO_ROOT/runtime/prepare.py" --ap "$ROOTFS_DIR/opt/azurpilot" --site "$VENV_SITE_PACKAGES"
python3 "$REPO_ROOT/runtime/build/compact-ocr-models.py" "$ROOTFS_DIR" \
    "$REPO_ROOT/src/coreml/assets/ocr/manifest.json"
rm -f "$ROOTFS_DIR/opt/azurpilot/azurpilot-ocr-gate.py"
mkdir -p "$ROOTFS_DIR/opt/azurpilot/log"

SOURCE_COMMIT="$SOURCE_COMMIT" SOURCE_REPO="$SOURCE_REPO" SOURCE_BRANCH="$SOURCE_BRANCH" \
    NODE_VERSION="$NODE_VERSION" REPO_ROOT="$REPO_ROOT" \
    TARGET_ABI="$TARGET_ABI" \
    ROOTFS_DIR="$ROOTFS_DIR" python3 - <<'PY'
import datetime, hashlib, json, os, pathlib, subprocess
root = pathlib.Path(os.environ['ROOTFS_DIR']) / 'opt/azurpilot'
repo_root = pathlib.Path(os.environ['REPO_ROOT'])
host_commit = subprocess.check_output(['git', '-C', str(repo_root), 'rev-parse', 'HEAD'], text=True).strip()
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
content_hash = hashlib.sha256()
tracked = subprocess.check_output(
    ['git', 'ls-files', '-z', '--', 'runtime'],
    cwd=repo_root,
)
for name in sorted(filter(None, tracked.split(b'\0'))):
    path = repo_root / os.fsdecode(name)
    content_hash.update(name)
    content_hash.update(path.read_bytes())
content_hash.update((repo_root / 'src/coreml/assets/ocr/manifest.json').read_bytes())
manifest = {
    'rootfs_version': os.environ['SOURCE_COMMIT'][:12] + '-' + content_hash.hexdigest()[:10],
    'runtime': 'azurpilot-android',
    'android_host_commit': host_commit,
    'azurpilot_repo': os.environ['SOURCE_REPO'],
    'azurpilot_update_repo': ('https://cnb.cool/AzurPilot/AzurPilot.git'
                            if os.environ['SOURCE_REPO'].rstrip('/').removesuffix('.git') ==
                            'https://github.com/wess09/AzurPilot' else os.environ['SOURCE_REPO']),
    'azurpilot_branch': os.environ['SOURCE_BRANCH'],
    'azurpilot_commit': os.environ['SOURCE_COMMIT'],
    'rootfs_arch': os.environ['TARGET_ABI'],
    'android_api_version': 1,
    'ocr_host_model_format': 2,
    'ocr_compaction': json.loads((root / 'OCR_SIZE_REPORT.json').read_text()),
    'uv_lock_sha256': sha(root / 'uv.lock'),
    'frontend_sha256': sha(root / 'frontend/dist/index.html'),
    'python_version': '3.14.6',
    'node_version': os.environ['NODE_VERSION'],
    'hot_update_mode': 'local',
    'runtime_compaction': json.loads((root / 'RUNTIME_SIZE_REPORT.json').read_text()),
    'built_at_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
}
(root / 'BUILD_MANIFEST').write_text(json.dumps(manifest, indent=2) + '\n')
PY

cp "$ROOTFS_DIR/opt/azurpilot/BUILD_MANIFEST" "$DIST_DIR/BUILD_MANIFEST"
guest /bin/sh -c 'cd /opt/azurpilot && AZURPILOT_ANDROID=1 .venv/bin/python -c "import android_update; import module.api.android_update as updates; from deploy.frontend import ensure_frontend; assert android_update.tools_ready(\".\"); assert updates.AndroidUpdateService.__module__ == \"android_update\"; ensure_frontend(); print(\"LOCAL_UPDATE_OK\")"'

tar -cJf "$DIST_DIR/frontend-${SOURCE_COMMIT}.tar.xz" -C "$ROOTFS_DIR/opt/azurpilot/frontend" dist
( cd "$DIST_DIR" && sha256sum "frontend-${SOURCE_COMMIT}.tar.xz" > "frontend-${SOURCE_COMMIT}.tar.xz.sha256" )

mv "$ROOTFS_DIR/opt/azurpilot/.venv" "$ROOTFS_DIR/opt/azurpilot-venv"
ln -s ../azurpilot-venv "$ROOTFS_DIR/opt/azurpilot/.venv"

cleanup_guest
for d in dev dev/pts proc sys etc/resolv.conf opt/uv-cache opt/npm-cache; do
    if mountpoint -q "$ROOTFS_DIR/$d"; then echo "挂载未清理: $d" >&2; exit 1; fi
done
if [[ -n ${SUDO_UID:-} ]]; then
    chown -R "$SUDO_UID:${SUDO_GID:-$SUDO_UID}" \
        "$WORK_DIR/uv-cache" "$WORK_DIR/npm-cache" "$WORK_DIR/ubuntu-base.tar.gz" || true
fi
rm -rf "$ROOTFS_DIR/opt/uv-cache" "$ROOTFS_DIR/opt/npm-cache" "$ROOTFS_DIR/root/.cache" "$ROOTFS_DIR/var/lib/apt/lists"/*
find "$ROOTFS_DIR" -type d -name __pycache__ -prune -exec rm -rf {} +
XZ_OPT=-T0 tar --one-file-system -C "$ROOTFS_DIR" -cJf "$DIST_DIR/rootfs.tar.xz" .
sha256sum "$DIST_DIR/rootfs.tar.xz"

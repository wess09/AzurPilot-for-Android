#!/usr/bin/env bash
set -euo pipefail

# B2 会限流并发分片；让 CLI 的并发上限连同重试一起生效。
# The CRT client ignores max_concurrent_requests; keep B2 multipart uploads bounded.
b2_cache="$PWD/tools/.cache/b2"
mkdir -p "$b2_cache"
cat > "$b2_cache/aws-config" <<'EOF'
[default]
s3 =
    preferred_transfer_client = classic
    max_concurrent_requests = 2
    multipart_chunksize = 64MB
EOF
s3() { AWS_CONFIG_FILE="$b2_cache/aws-config" aws s3 "$@" --endpoint-url "$B2_ENDPOINT" --only-show-errors; }
exists() { aws s3api head-object --bucket "$B2_BUCKET" --key "$1" --endpoint-url "$B2_ENDPOINT" >/dev/null; }

sanitize_b2_detail() {
  python3 -c '
import os, re, sys
s = sys.stdin.read()
for k in ("B2_ENDPOINT", "B2_BUCKET"):
    v = os.environ.get(k, "")
    if v:
        s = s.replace(v, f"[{k}]")
        host = re.sub(r"^https?://", "", v).split("/")[0]
        if host:
            s = s.replace(host, "[B2_HOST]")
s = re.sub(r"(https?|s3)://\S+", "[REDACTED_URL]", s)
print(s.strip())
'
}

retry_b2() {
  local phase="$1" retries=0 max_retries=10 delay=2 detail code retryable safe_detail
  shift
  while ! detail=$("$@" 2>&1); do
    retryable=true
    case "$detail" in
      *'(404)'*|*NoSuchKey*|*NotFound*) code=404; retryable=false ;;
      *'(403)'*|*AccessDenied*) code=403; retryable=false ;;
      *InvalidAccessKeyId*|*SignatureDoesNotMatch*) code=auth; retryable=false ;;
      *NoSuchBucket*) code=no-such-bucket; retryable=false ;;
      *'(400)'*|*InvalidRequest*|*BadRequest*) code=400; retryable=false ;;
      *'(429)'*|*TooManyRequests*) code=429 ;;
      *SlowDown*|*ServiceUnavailable*|*'(503)'*) code=503 ;;
      *InternalError*|*'(500)'*) code=500 ;;
      *'(502)'*) code=502 ;;
      *'(504)'*) code=504 ;;
      *timeout*|*'timed out'*|*Timeout*) code=timeout ;;
      *'Could not connect'*|*'Connection '*|*'connection '*|*'Broken pipe'*|*'reset by peer'*) code=network ;;
      *)
        if [[ "$detail" =~ \(([45][0-9]{2})\) ]]; then
          code=${BASH_REMATCH[1]}
          [[ "$code" == 4* ]] && retryable=false
        elif [[ "$detail" =~ An\ error\ occurred\ \(([A-Za-z0-9_]+)\) ]]; then
          code=${BASH_REMATCH[1]}
        else
          code=unknown
        fi
        ;;
    esac
    safe_detail="$(sanitize_b2_detail <<<"$detail")"
    echo "B2 $phase failed: error=$code (attempt $((retries + 1)), retryable=$retryable): $safe_detail" >&2
    printf -- '- B2 %s: error %s, retries used %d/%d\n' "$phase" "$code" "$retries" "$max_retries" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    if [[ "$retryable" == false ]] || (( retries >= max_retries )); then
      return 1
    fi
    sleep "$delay"
    retries=$((retries + 1))
    if (( delay < 32 )); then delay=$((delay * 2)); fi
  done
}

# 载荷对象名带 sha256 前 16 位，内容不变则名字不变，可被 CDN 长期缓存；
# 已存在则跳过。Payload keys embed the sha256 prefix: immutable, long-cacheable, skipped if present.
put_payload() {
  if exists "$2" 2>/dev/null; then echo "exists: $2"; return; fi
  retry_b2 payload s3 cp "$1" "s3://$B2_BUCKET/$2" --cache-control 'public, max-age=31536000, immutable' || return 1
  echo "uploaded: $2"
}

ver="$(jq -r '.versionName' latest.json)"
# B2 清单：版本号 / sha256 沿用 latest.json，下载地址指向 CDN 上带哈希的对象。
jq --arg base "$CDN_BASE" --arg ver "$ver" '
  def k: .[0:16];
  (.runtimes // {} | keys) as $rabis
  | (.updateApks // {} | keys) as $uabis
  | reduce $rabis[] as $a (.; .runtimes[$a].url = "\($base)/runtime/rootfs-\($a)-\(.runtimes[$a].sha256 | k).tar.xz")
  | reduce $uabis[] as $a (.; .updateApks[$a].url = "\($base)/apk/AzurPilot-Android-\($ver)-\($a)-update-\(.updateApks[$a].sha256 | k).apk")
  | if has("apkUrl") then .apkUrl = "\($base)/apk/AzurPilot-Android-\($ver)-update-\(.apkSha256 | k).apk" else . end
  | if has("rootfsUrl") then .rootfsUrl = .runtimes["arm64-v8a"].url else . end
' latest.json > latest-b2.json

key_of() { jq -r "$1" latest-b2.json | sed "s#^$CDN_BASE/##"; }

if [[ "$ROOTFS_FRESH" == true ]]; then
  for abi in arm64-v8a x86_64; do
    put_payload "tools/.cache/publish-rootfs/$abi/rootfs.tar.xz" "$(key_of ".runtimes[\"$abi\"].url")"
  done
elif [[ "$APK_BUILT" == true ]]; then
  # 上次发布可能只完成了 GitHub 上传。仅对明确的 404 补传原始运行时，不重建、不换版本。
  # Recover an interrupted mirror sync only on a missing object, never on an auth or network error.
  for abi in arm64-v8a x86_64; do
    key="$(key_of ".runtimes[\"$abi\"].url")"
    if detail="$(exists "$key" 2>&1)"; then continue; fi
    case "$detail" in
      *'(404)'*|*'(NoSuchKey)'*|*'(NotFound)'*) ;;
      *) retry_b2 verify exists "$key"; continue ;;
    esac

    sha="$(jq -er --arg abi "$abi" '.runtimes[$abi].sha256' latest.json)"
    asset="rootfs-$abi-${sha:0:16}.tar.xz"
    url="https://github.com/$GITHUB_REPOSITORY/releases/download/azurpilot-android-latest/$asset"
    [[ "$sha" =~ ^[0-9a-f]{64}$ && "$key" == "runtime/$asset" ]] || exit 1
    jq -e --arg abi "$abi" --arg url "$url" '.runtimes[$abi].url == $url' latest.json >/dev/null
    curl --fail --silent --show-error --location --proto '=https' --retry 3 --max-time 600 \
      "$url" --output "$b2_cache/$asset"
    printf '%s  %s\n' "$sha" "$b2_cache/$asset" | sha256sum --check --strict
    put_payload "$b2_cache/$asset" "$key"
  done
fi

if [[ "$APK_BUILT" == true ]]; then
  for abi in arm64-v8a x86_64; do
    [[ -f "dist/azurpilot-update-$abi.apk" ]] && put_payload "dist/azurpilot-update-$abi.apk" "$(key_of ".updateApks[\"$abi\"].url")"
  done
  if [[ -f dist/azurpilot-update.apk ]] && jq -e 'has("apkUrl")' latest-b2.json >/dev/null; then
    put_payload dist/azurpilot-update.apk "$(key_of '.apkUrl')"
  fi
fi

# 清单引用的载荷必须全部在 B2 上；只构建了一侧时，另一侧沿用旧清单条目，
# 其对象名不变（版本与 sha256 不变），因此不会被清理。缺失则中止，既不发布清单也不清理。
# Every payload the manifest references must exist in B2. A run that rebuilt only one side keeps the
# other side's manifest entries, whose keys are unchanged and therefore never pruned.
referenced="$(jq -r '[.runtimes[].url, .updateApks[].url, .apkUrl // empty] | unique | .[]' latest-b2.json | sed "s#^$CDN_BASE/##")"
while IFS= read -r key; do
  if ! retry_b2 verify exists "$key"; then
    echo "::error::B2 verification failed for object: $key (first run? trigger a full build with force=true). Manifest not published, nothing pruned."
    exit 1
  fi
done <<<"$referenced"

# 清单最后上传且短缓存，客户端看到新版本时载荷已就绪。
retry_b2 manifest s3 cp latest-b2.json "s3://$B2_BUCKET/latest-b2.json" --cache-control 'public, max-age=60' --content-type application/json
echo 'uploaded: latest-b2.json'

# 立即清理：删除 apk/ 与 runtime/ 下清单未引用的所有对象的全部版本（含隐藏标记），不留缓冲。
# Prune immediately: delete every version (and delete marker) of unreferenced objects under apk/ and runtime/.
for prefix in apk/ runtime/; do
  list_json="$(aws s3api list-object-versions --bucket "$B2_BUCKET" --prefix "$prefix" --endpoint-url "$B2_ENDPOINT" --output json 2>/dev/null)" || {
    echo "::warning::failed to list B2 objects under $prefix for pruning"
    continue
  }
  jq -r '((.Versions // []) + (.DeleteMarkers // []))[] | "\(.Key)\t\(.VersionId)"' <<<"$list_json" \
    | while IFS=$'\t' read -r key vid; do
        grep -Fxq -- "$key" <<<"$referenced" && continue
        aws s3api delete-object --bucket "$B2_BUCKET" --key "$key" --version-id "$vid" --endpoint-url "$B2_ENDPOINT" >/dev/null 2>&1 \
          && echo "pruned: $key" || echo "::warning::failed to prune $key"
      done
done

#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 4 ]]; then
  echo "Usage: $0 <server-runtime-archive> <sha256-sidecar> <expected-source-sha> <output-directory>" >&2
  exit 2
fi

ARCHIVE="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
CHECKSUM="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
EXPECTED_SOURCE_SHA="$3"
OUTPUT_DIR="$(mkdir -p "$4" && cd "$4" && pwd)"
[[ "$EXPECTED_SOURCE_SHA" =~ ^[0-9a-f]{40}$ ]]

(cd "$(dirname "$ARCHIVE")" && sha256sum --check "$CHECKSUM")
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/cocreate-node-runtime.XXXXXX")"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

mkdir "$STAGE/source" "$STAGE/package"
tar -xzf "$ARCHIVE" -C "$STAGE/source"
mapfile -t MANIFESTS < <(find "$STAGE/source" -type f -name runtime-manifest.json)
test "${#MANIFESTS[@]}" -eq 1
SOURCE_MANIFEST="${MANIFESTS[0]}"
test "$(jq -r '.upstreamSourceCommit' "$SOURCE_MANIFEST")" = "$EXPECTED_SOURCE_SHA"
test "$(jq -r '.target.platform' "$SOURCE_MANIFEST")" = linux-x64
test "$(jq -r '.target.architecture' "$SOURCE_MANIFEST")" = x64
test "$(jq -r '.runtime.nodeVersion' "$SOURCE_MANIFEST")" = v26.15.0
test "$(jq -r '.runtime.quicAvailable' "$SOURCE_MANIFEST")" = true
jq -e '.build.configureFlags | index("--experimental-quic") != null' "$SOURCE_MANIFEST" >/dev/null

SOURCE_NODE="$(dirname "$SOURCE_MANIFEST")/$(jq -r '.executable.file' "$SOURCE_MANIFEST")"
test -x "$SOURCE_NODE"
EXPECTED_BINARY_SHA="$(jq -r '.executable.sha256' "$SOURCE_MANIFEST")"
ACTUAL_BINARY_SHA="$(sha256sum "$SOURCE_NODE" | cut -d ' ' -f 1)"
test "$ACTUAL_BINARY_SHA" = "$EXPECTED_BINARY_SHA"
test "$("$SOURCE_NODE" --version)" = v26.15.0
test "$("$SOURCE_NODE" -p 'process.arch')" = x64
"$SOURCE_NODE" --experimental-quic -e '
  if (process.features.quic !== true) throw new Error("native QUIC is unavailable");
  import("node:quic").then(() => console.log("x64 native QUIC verified"));
'

mkdir "$STAGE/package/bin"
install -m 755 "$SOURCE_NODE" "$STAGE/package/bin/node"
SOURCE_LICENSES="$(dirname "$SOURCE_MANIFEST")/licenses"
if [[ -d "$SOURCE_LICENSES" ]]; then cp -a "$SOURCE_LICENSES" "$STAGE/package/licenses"; fi
jq '.executable.file = "bin/node"' "$SOURCE_MANIFEST" > "$STAGE/package/runtime-manifest.json"

ASSET="node-v26.15.0-linux-x64.tar.gz"
tar -C "$STAGE/package" -czf "$OUTPUT_DIR/$ASSET" .
(
  cd "$OUTPUT_DIR"
  sha256sum "$ASSET" > "$ASSET.sha256"
  cat > node-v26.15.0-linux-x64.build-info <<EOF
node_version=v26.15.0
architecture=x64
upstream_source_commit=$EXPECTED_SOURCE_SHA
experimental_quic=true
configure_flags=--experimental-quic
EOF
)
echo "Packaged the verified existing x64 Node.js binary as $OUTPUT_DIR/$ASSET"

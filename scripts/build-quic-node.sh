#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 <nodejs-source-directory> <output-directory>" >&2
  exit 2
fi

SOURCE_DIR="$(cd "$1" && pwd)"
OUTPUT_DIR="$(mkdir -p "$2" && cd "$2" && pwd)"
SOURCE_SHA="$(git -C "$SOURCE_DIR" rev-parse --verify HEAD)"
if [[ -n "$(git -C "$SOURCE_DIR" status --porcelain)" ]]; then
  echo "Node.js source checkout must be clean." >&2
  exit 1
fi

case "$(uname -m)" in
  x86_64) ARCH=x64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) echo "Unsupported build architecture: $(uname -m)" >&2; exit 1 ;;
esac

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/cocreate-node-quic.XXXXXX")"
cleanup() { rm -rf "$STAGE"; }
trap cleanup EXIT

cd "$SOURCE_DIR"
./configure --experimental-quic --prefix=/
make -j"$(getconf _NPROCESSORS_ONLN)"
make install DESTDIR="$STAGE"

NODE="$STAGE/bin/node"
if [[ ! -x "$NODE" ]]; then
  echo "Node install did not produce $NODE" >&2
  exit 1
fi

VERSION="$("$NODE" --version)"
"$NODE" --experimental-quic -e '
  if (process.features.quic !== true) throw new Error("native QUIC is unavailable");
  import("node:quic").then(() => {
    console.log(`${process.version} ${process.arch}: native QUIC verified`);
  }).catch((error) => {
    console.error(error);
    process.exitCode = 1;
  });
'
ACTUAL_ARCH="$("$NODE" -p 'process.arch')"
if [[ "$ACTUAL_ARCH" != "$ARCH" ]]; then
  echo "Expected $ARCH runtime, got $ACTUAL_ARCH" >&2
  exit 1
fi

BINARY_SHA256="$(sha256sum "$NODE" | cut -d ' ' -f 1)"
cat > "$STAGE/runtime-manifest.json" <<EOF
{
  "schemaVersion": 1,
  "nodeVersion": "$VERSION",
  "platform": "linux",
  "architecture": "$ARCH",
  "upstreamSourceCommit": "$SOURCE_SHA",
  "configureFlags": ["--experimental-quic"],
  "nativeQuic": true,
  "requiredFlags": ["--experimental-quic"],
  "executable": {
    "file": "bin/node",
    "sha256": "$BINARY_SHA256"
  }
}
EOF

ASSET="node-${VERSION}-linux-${ARCH}.tar.gz"
tar -C "$STAGE" -czf "$OUTPUT_DIR/$ASSET" .
(
  cd "$OUTPUT_DIR"
  sha256sum "$ASSET" > "$ASSET.sha256"
  cat > "node-${VERSION}-linux-${ARCH}.build-info" <<EOF
node_version=$VERSION
architecture=$ARCH
upstream_source_commit=$SOURCE_SHA
experimental_quic=true
configure_flags=--experimental-quic
EOF
)

echo "Created $OUTPUT_DIR/$ASSET from $SOURCE_SHA"

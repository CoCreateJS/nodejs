# CoCreate Node.js with experimental QUIC

This repository distributes standalone Node.js builds with native experimental QUIC enabled for CoCreate. CoCreate needs Node's built-in QUIC implementation for its HTTP/3 transport. The QUIC API and Node build configuration remain experimental, so these binaries are intended for CoCreate development and deployment environments that explicitly need that capability.

This is a temporary distribution solution. It will be retired when official Node.js distributions provide the QUIC functionality CoCreate requires.

## Branches

- `main` contains this documentation, upstream synchronization and build/release automation. It is an independent orphan branch and does not contain Node.js source.
- `nodejs` contains the complete upstream Node.js source history. It must remain a fast-forward-only mirror of `nodejs/node`'s `main`; do not add CoCreate commits or merge `main` into it.

The GitHub repository remains a fork of `nodejs/node`. The `nodejs` branch is the only source branch. Distribution releases are tagged as `<Node version>-quic` (for example, `v26.15.0-quic`) at the exact upstream source commit used for that build.

## Synchronize upstream

From a clone of this repository:

```sh
git remote add upstream https://github.com/nodejs/node.git
git fetch upstream --tags
git fetch origin nodejs
git switch nodejs
git branch --set-upstream-to=upstream/main nodejs
git pull --ff-only upstream main
git push origin nodejs
```

Or run `scripts/sync-upstream.sh`. It refuses to update if the fork branch has diverged; synchronization never merges histories. Upstream tags and commits are fetched from the official repository.

## Build from source

Check out the source at the revision to build (or use the current `nodejs` tip), then build on the target Linux architecture with Node's normal toolchain prerequisites installed:

```sh
git clone --branch nodejs https://github.com/CoCreateJS/nodejs.git nodejs-source
cd nodejs-source
git checkout <upstream-commit-or-tag>
./configure --experimental-quic
make -j"$(nproc)"
out/Release/node --experimental-quic -p 'process.features.quic'
```

The build workflow in `.github/workflows/release-quic.yml` verifies a requested source SHA against its official upstream release tag, reuses a verified existing x64 archive when supplied, and creates a release only after every selected architecture passes verification. ARM64 is optional and can be enabled with `include_arm64` when a suitable runner is available. Generated binaries and archives belong in ignored `dist/`, never in either branch.

## Download and run a release

The Releases page contains one gzip tar archive and one SHA-256 sidecar per Linux architecture. Each installation includes `runtime-manifest.json` with the Node version, architecture, upstream source commit, QUIC build flag and executable checksum. Asset names follow `node-v<version>-linux-<architecture>.tar.gz` and `node-v<version>-linux-<architecture>.tar.gz.sha256`.

For example, after choosing the matching release tag and architecture:

```sh
tag=v26.15.0-quic
asset=node-v26.15.0-linux-x64.tar.gz
curl -fLO "https://github.com/CoCreateJS/nodejs/releases/download/$tag/$asset"
curl -fLO "https://github.com/CoCreateJS/nodejs/releases/download/$tag/$asset.sha256"
sha256sum --check "$asset.sha256"
mkdir -p "$HOME/.local/node-quic"
tar -xzf "$asset" -C "$HOME/.local/node-quic"
"$HOME/.local/node-quic/bin/node" --experimental-quic --version
"$HOME/.local/node-quic/bin/node" --experimental-quic -e "import('node:quic').then(() => console.log('QUIC available'))"
```

Use `linux-arm64` in the asset name on ARM64. Pass `--experimental-quic` when starting Node.js applications that use `node:quic`. Confirm the runtime's shared library requirements on the target Linux distribution before deployment.

Releases are published only when both architecture binaries have verifiable upstream provenance and pass the QUIC checks. Check the [Releases page](https://github.com/CoCreateJS/nodejs/releases) for available versions.

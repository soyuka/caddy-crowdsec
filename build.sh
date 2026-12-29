#!/usr/bin/env bash
# Build Caddy with the CrowdSec HTTP bouncer module (github.com/hslatman/caddy-crowdsec-bouncer).
# Output: $OUT_DIR/caddy-<caddy>-crowdsec-<bouncer> and a .sha256 file next to it.
#
# Usage: ./build.sh
#   CADDY_VERSION    Caddy release to build (match your distro package to keep behaviour identical)
#   BOUNCER_VERSION  caddy-crowdsec-bouncer release
#   XCADDY_VERSION   xcaddy release used when xcaddy is not on PATH
#   OUT_DIR          output directory (default ./build)
#   GOOS / GOARCH    target platform (default linux/amd64)
#   USE_DOCKER=1     build in a throwaway caddy:<version>-builder container instead of the local Go toolchain
set -euo pipefail

CADDY_VERSION=${CADDY_VERSION:-v2.11.9}
BOUNCER_VERSION=${BOUNCER_VERSION:-v0.15.2}
XCADDY_VERSION=${XCADDY_VERSION:-v0.4.7}
OUT_DIR=${OUT_DIR:-$PWD/build}
GOOS=${GOOS:-linux}
GOARCH=${GOARCH:-amd64}

[[ $CADDY_VERSION == v* ]] || CADDY_VERSION=v$CADDY_VERSION
mkdir -p "$OUT_DIR"
OUT_DIR=$(cd "$OUT_DIR" && pwd)
name=caddy-$CADDY_VERSION-crowdsec-$BOUNCER_VERSION
bin=$OUT_DIR/$name
modules=(--with "github.com/hslatman/caddy-crowdsec-bouncer/http@$BOUNCER_VERSION")

if [[ ${USE_DOCKER:-0} == 1 ]]; then
	docker run --rm -e CGO_ENABLED=0 -e GOOS="$GOOS" -e GOARCH="$GOARCH" -e XCADDY_SETCAP=0 \
		-v "$OUT_DIR:/out" "caddy:${CADDY_VERSION#v}-builder" \
		xcaddy build "$CADDY_VERSION" --output "/out/$name" "${modules[@]}"
else
	xcaddy=$(command -v xcaddy || true)
	if [[ -z $xcaddy ]]; then
		env -u GOOS -u GOARCH GOBIN="$OUT_DIR/.bin" go install "github.com/caddyserver/xcaddy/cmd/xcaddy@$XCADDY_VERSION"
		xcaddy=$OUT_DIR/.bin/xcaddy
	fi
	CGO_ENABLED=0 GOOS=$GOOS GOARCH=$GOARCH XCADDY_SETCAP=0 \
		"$xcaddy" build "$CADDY_VERSION" --output "$bin" "${modules[@]}"
fi

if [[ $GOOS == "$(go env GOHOSTOS 2>/dev/null || uname -s | tr A-Z a-z)" && $GOARCH == "$(go env GOHOSTARCH 2>/dev/null || echo amd64)" ]]; then
	"$bin" version
	"$bin" list-modules | grep -qx http.handlers.crowdsec || { echo "crowdsec module missing" >&2; exit 1; }
fi
(cd "$OUT_DIR" && sha256sum "$name" > "$name.sha256")
cat "$bin.sha256"

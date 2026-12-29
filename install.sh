#!/usr/bin/env bash
# Install a Caddy binary built by this repository as /usr/bin/caddy.custom on a Debian/Ubuntu host
# that runs Caddy from the apt package.
#
# Layout (created on first run):
#   /usr/bin/caddy.default   stock apt binary (dpkg-divert), alternatives priority 10
#   /usr/bin/caddy.custom    this build, alternatives priority 50
#   /usr/bin/caddy           symlink managed by update-alternatives
# apt upgrades of the caddy package only refresh caddy.default. After one, rebuild at the
# same Caddy version and run this script again.
#
# Usage: sudo ./install.sh <path-to-binary>
#   The binary's .sha256 file must sit next to it. If gh is installed, the build provenance
#   attestation is verified too (set SKIP_ATTESTATION=1 to skip).
#   CADDYFILE   config validated before restart (default /etc/caddy/Caddyfile)
#   CADDY_USER  user the config is validated as (default caddy)
#   REPO        GitHub repository used for attestation (default soyuka/caddy-crowdsec)
set -euo pipefail

bin=${1:?usage: install.sh <path-to-binary>}
CADDYFILE=${CADDYFILE:-/etc/caddy/Caddyfile}
CADDY_USER=${CADDY_USER:-caddy}
REPO=${REPO:-soyuka/caddy-crowdsec}

if [[ $EUID -ne 0 ]]; then
	echo "run as root (sudo)" >&2
	exit 1
fi
[[ -f $bin ]] || { echo "$bin not found" >&2; exit 1; }
[[ -f $bin.sha256 ]] || { echo "$bin.sha256 not found" >&2; exit 1; }

(cd "$(dirname "$bin")" && sha256sum -c --quiet "$(basename "$bin").sha256")
echo "sha256 ok"

if [[ ${SKIP_ATTESTATION:-0} != 1 ]]; then
	if command -v gh >/dev/null; then
		gh attestation verify "$bin" --repo "$REPO"
	else
		echo "gh not found, skipping attestation verification" >&2
	fi
fi

dpkg-query -W caddy >/dev/null 2>&1 || { echo "the caddy apt package is not installed" >&2; exit 1; }

new=/usr/bin/caddy.custom.new
install -o root -g root -m 0755 "$bin" "$new"
trap 'rm -f "$new"' EXIT

if ! "$new" list-modules | grep -qx http.handlers.crowdsec; then
	echo "crowdsec module missing from $bin" >&2
	exit 1
fi

if [[ -f $CADDYFILE ]]; then
	runuser -u "$CADDY_USER" -- "$new" validate --config "$CADDYFILE" 2>&1 | tail -1
	[[ ${PIPESTATUS[0]} -eq 0 ]] || { echo "config validation failed, nothing changed" >&2; exit 1; }
fi

if ! dpkg-divert --list /usr/bin/caddy | grep -q caddy.default; then
	dpkg-divert --divert /usr/bin/caddy.default --rename /usr/bin/caddy
fi
update-alternatives --install /usr/bin/caddy caddy /usr/bin/caddy.default 10

if [[ -f /usr/bin/caddy.custom ]]; then
	cp -p /usr/bin/caddy.custom /usr/bin/caddy.custom.prev
fi
mv "$new" /usr/bin/caddy.custom
update-alternatives --install /usr/bin/caddy caddy /usr/bin/caddy.custom 50
update-alternatives --set caddy /usr/bin/caddy.custom

systemctl restart caddy
sleep 2
systemctl is-active caddy
/usr/bin/caddy version
echo "installed /usr/bin/caddy.custom (sha256 $(sha256sum /usr/bin/caddy.custom | awk '{print $1}'))"

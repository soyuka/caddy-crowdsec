# caddy-crowdsec

Pinned, reproducible builds of [Caddy](https://caddyserver.com) with the [CrowdSec HTTP bouncer module](https://github.com/hslatman/caddy-crowdsec-bouncer) (`github.com/hslatman/caddy-crowdsec-bouncer/http`), published as GitHub release binaries for linux/amd64 and linux/arm64, with sha256 files and build provenance attestations.

It is meant for hosts that run Caddy from the Debian/Ubuntu apt package and want to keep that package's systemd unit, user and config layout.

## Why

- The apt Caddy package ships no third-party modules.
- Third-party Docker images with the bouncer do not fit a host install managed by apt and systemd.
- The build is pinned (Caddy, bouncer, xcaddy and Go versions), built with `CGO_ENABLED=0 -trimpath -ldflags "-w -s"`, and attested by GitHub Actions, so you can check that a binary comes from this repository's workflow.

Releases are named `caddy-<caddy version>-crowdsec-<bouncer version>`, for example `caddy-v2.11.9-crowdsec-v0.15.2`. A weekly workflow builds the latest stable Caddy and bouncer if that release does not exist yet.

## Download and verify

```sh
tag=caddy-v2.11.9-crowdsec-v0.15.2
bin=$tag-linux-amd64   # or linux-arm64
gh release download "$tag" --repo soyuka/caddy-crowdsec --pattern "$bin*"
sha256sum -c "$bin.sha256"
gh attestation verify "$bin" --repo soyuka/caddy-crowdsec
```

## Install

Requires the `caddy` apt package to be installed.

```sh
sudo ./install.sh "$bin"
```

`install.sh` verifies the sha256 (and the attestation when `gh` is available), checks that the binary contains the crowdsec module, validates your Caddyfile with the new binary as the `caddy` user, installs it, and restarts Caddy. If anything fails before the install, nothing is changed. The previous custom binary is kept as `/usr/bin/caddy.custom.prev`.

Environment overrides: `CADDYFILE` (default `/etc/caddy/Caddyfile`), `CADDY_USER` (default `caddy`), `SKIP_ATTESTATION=1`.

### Layout

On first run the script sets up:

```
dpkg-divert --divert /usr/bin/caddy.default --rename /usr/bin/caddy
update-alternatives --install /usr/bin/caddy caddy /usr/bin/caddy.default 10
update-alternatives --install /usr/bin/caddy caddy /usr/bin/caddy.custom 50
```

`/usr/bin/caddy` becomes a symlink managed by `update-alternatives`, pointing at the custom build (priority 50). The diversion makes dpkg write the stock binary to `/usr/bin/caddy.default` on package upgrades, so apt never overwrites the custom build. The systemd unit keeps running `/usr/bin/caddy` and needs no change.

After an apt upgrade of Caddy, only `caddy.default` is refreshed. Rebuild at the same Caddy version (`CADDY_VERSION=<apt version> ./build.sh`, or pick the matching release) and run `install.sh` again.

### Rollback

```sh
sudo update-alternatives --set caddy /usr/bin/caddy.default
sudo systemctl restart caddy
```

Remove the `crowdsec` directives from the Caddyfile first, since the stock binary does not know them.

## Caddyfile

```caddyfile
{
	crowdsec {
		api_url http://127.0.0.1:8080
		api_key {file./etc/caddy/crowdsec-bouncer.key}
	}
	order crowdsec first
}

(edge) {
	log
	crowdsec
}

example.com {
	import edge
	reverse_proxy 127.0.0.1:3000
}
```

Register the bouncer key with `sudo cscli bouncers add caddy` and store it in `/etc/caddy/crowdsec-bouncer.key`, readable by the `caddy` user.

Notes:

- Bans are matched against Caddy's `client_ip`. Behind a CDN or proxy, set `trusted_proxies` in the global `servers` options, otherwise the proxy address is checked instead of the visitor's.
- The module fails open by default: if the CrowdSec API is unreachable, requests go through.

See the [bouncer documentation](https://github.com/hslatman/caddy-crowdsec-bouncer) for all options.

## Build locally

```sh
./build.sh
```

Needs Go (the workflow uses 1.27.4); xcaddy is installed from source if missing. Output goes to `build/caddy-<caddy>-crowdsec-<bouncer>` with a `.sha256` next to it.

| Variable | Default |
|---|---|
| `CADDY_VERSION` | `v2.11.9` |
| `BOUNCER_VERSION` | `v0.15.2` |
| `XCADDY_VERSION` | `v0.4.7` |
| `OUT_DIR` | `./build` |
| `GOOS` / `GOARCH` | `linux` / `amd64` |
| `USE_DOCKER=1` | build in the official `caddy:<version>-builder` container |

Binary hashes only match across machines with the same Go version.

## Credits

[Caddy](https://github.com/caddyserver/caddy) by Matthew Holt and contributors, [caddy-crowdsec-bouncer](https://github.com/hslatman/caddy-crowdsec-bouncer) by Herman Slatman, [xcaddy](https://github.com/caddyserver/xcaddy).

## License

MIT. Caddy and the bouncer module are Apache 2.0 licensed.

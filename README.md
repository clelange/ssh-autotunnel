# SSH AutoTunnel

[![CI](https://github.com/clelange/ssh-autotunnel/actions/workflows/ci.yml/badge.svg)](https://github.com/clelange/ssh-autotunnel/actions/workflows/ci.yml)

SSH AutoTunnel is a macOS app for starting SSH SOCKS5 tunnels with automatic password/TOTP handling, health-aware PAC routing, network-aware proxy policy, and local automation.

The app is designed for SSH servers that require interactive 2FA, including CERN LxPlus/lxtunnel and PSI Hop NG or Tier-3 style workflows.

## Features

- Main window controls for connecting profile hops, tunnels, and interactive SSH sessions, plus a menu-bar quick menu.
- Choose a host beside **Interactive SSH**. Search aliases from your SSH config and its includes, or enter a hostname. The app remembers your choice per profile. Alternate hosts use their OpenSSH account and port through the profile’s configured hop, or connect directly on a Direct Network. Choose **Profile default** to return to the usual interactive login.
- Built-in connection templates for CERN LxPlus, PSI CMS Tier-3, and PSI General credentials with optional tunnel target creation.
- Native Keychain-backed password and TOTP support.
- Configurable SSH host-key policy per profile, defaulting to accepting new keys while rejecting changed keys.
- `ssh-auto2fa` Keychain service checks before importing legacy preset profiles.
- `~/.ssh/config` import for literal `Host` entries, including common user, port, jump-host, and identity options.
- SSH SOCKS5 tunnels using `/usr/bin/ssh -N -D`.
- Pooled app-owned SSH ControlMaster hop connections with readable fail-closed adapter aliases, verified ownership, and structured conflict reporting.
- Read-only recursive OpenSSH config audit with reviewed, backup-protected fixes for existing equivalent single-hop `ProxyJump` targets.
- Local PAC server with fail-closed routing when a tunnel is unhealthy.
- Optional fallback to an existing PAC from an HTTP(S) URL or local file.
- Local blocking proxy that shows an explanatory page for HTTP requests when a PAC-matched tunnel is down.
- SOCKS5 handshake health checks so PAC only routes through working tunnels.
- Network-aware automatic reconnect for previously healthy connections, with bounded `5s → 30s → 2m` retries, jitter, endpoint rate limits, and a hard stop after three failed attempts.
- Optional macOS Automatic Proxy Configuration for the active network service.
- Durable system PAC snapshots so the previous macOS proxy state can be restored after app restart or quit.
- Direct-network policies that pause selected tunnels and use normal network access when organizational resources are reachable without a jump host, across Wi-Fi, Ethernet, or VPN.
- Settings and diagnostics windows.
- Port validation for PAC/API/blocking/SOCKS settings, with local server restart when valid listener ports change.
- Local API and CLI helper for tunnel control, profile management, PAC, diagnostics, system proxy, and imports.
- Redacted configuration export/import and support bundle generation for backup, migration, and troubleshooting.
- Settings actions for exporting, validating, importing, and generating support-bundle JSON files with native macOS file panels.
- Shortcuts/App Intents for tunnel, profile management, PAC, diagnostics, system proxy, import, export, and support-bundle actions.
- Automatic recovery from malformed configuration files by backing them up and recreating defaults.

## Build and Run

The app targets macOS 26 and SwiftPM tools 6.2 or newer.

```sh
./script/build_and_run.sh
```

Useful checks:

```sh
swift build
swift test
./script/build_and_run.sh --verify
./script/package_local.sh --verify
```

## Local Package

Create an unsigned/ad-hoc-signed local zip with the app bundle and CLI helper:

```sh
./script/package_local.sh
```

The archive is written to `dist/package/SSH-AutoTunnel-local.zip` with a matching `.sha256` checksum. CI verifies this package and uploads both files as short-lived GitHub Actions artifacts.

## App Updates

Official builds include **SSH AutoTunnel → Check for Updates…** and **Settings → Updates**. Automatic daily checks are opt-in; you choose when to download and install. Installing restarts the app and asks before stopping active connections. Updates and the signed feed are hosted on GitHub Releases.

Versions through 0.7.0 need one manual upgrade to a release that includes the updater. Development and local tester builds do not check for updates.

## Developer ID Release

Create a Developer ID-signed DMG for distribution outside the Mac App Store:

```sh
CODESIGN_IDENTITY="<Developer ID Application SHA-1>" ./script/package_release.sh --verify
NOTARY_PROFILE="ssh-autotunnel-notary" CODESIGN_IDENTITY="<Developer ID Application SHA-1>" ./script/package_release.sh --notarize
```

The release DMG is written to `dist/release/SSH-AutoTunnel-<version>.dmg` with a matching `.sha256` checksum. See [Docs/ReleaseDistribution.md](Docs/ReleaseDistribution.md) for notary credential setup and GitHub Releases commands.

Open the DMG and drag `SSHAutoTunnel.app` onto its `Applications` link. The app bundle is the complete installation and includes the CLI helper it uses internally. Terminal access is optional: after installing and launching the app from `/Applications`, open **Settings → Local API → Command Line Tool** to install `/usr/local/bin/ssh-autotunnelctl`.

Use [Docs/TesterQAChecklist.md](Docs/TesterQAChecklist.md) for manual tester-build validation.

## Local Endpoints

When running, the app serves loopback-only endpoints:

- PAC: `http://127.0.0.1:18483/proxy.pac`
- Status page: `http://127.0.0.1:18483/status`
- Local API: `http://127.0.0.1:18484`
- Blocking proxy: `127.0.0.1:18485`

The PAC returns `SOCKS5 127.0.0.1:<profile-port>` for matching tunnels that pass the local SOCKS5 handshake probe, `DIRECT` for unmatched hosts, and `PROXY 127.0.0.1:18485` for matched domains whose tunnel is down. If an existing PAC URL or local PAC file is configured in Settings, unmatched hosts and direct fallback decisions delegate to that PAC instead of `DIRECT`. The blocking proxy can show an explanatory HTML page for plain HTTP requests; HTTPS requests fail cleanly at the proxy because the app does not intercept TLS certificates.

The app may append a `v=` query parameter to the PAC URL to make macOS and browsers re-fetch the PAC after tunnel status changes.

## CLI

The CLI helper talks to the local API. The app always invokes its embedded helper directly and does not require `ssh-autotunnelctl` on the shell `PATH`. The examples below use the SwiftPM development command; release users who install the optional command-line tool from Settings can run the same commands without the `swift run` prefix.

```sh
swift run ssh-autotunnelctl status
swift run ssh-autotunnelctl status --json
swift run ssh-autotunnelctl pac-url
swift run ssh-autotunnelctl reload-pac
swift run ssh-autotunnelctl apply-system-pac
swift run ssh-autotunnelctl restore-system-proxy
swift run ssh-autotunnelctl import-ssh-auto2fa
swift run ssh-autotunnelctl import-ssh-config
swift run ssh-autotunnelctl check-ssh-config --json
swift run ssh-autotunnelctl check-ssh-auto2fa --json
swift run ssh-autotunnelctl diagnostics --json
swift run ssh-autotunnelctl export-config ./ssh-autotunnel-config.json
swift run ssh-autotunnelctl validate-config ./ssh-autotunnel-config.json
swift run ssh-autotunnelctl import-config ./ssh-autotunnel-config.json
swift run ssh-autotunnelctl support-bundle ./ssh-autotunnel-support.json
swift run ssh-autotunnelctl profile-template > profile.json
swift run ssh-autotunnelctl create-profile ./profile.json
swift run ssh-autotunnelctl update-profile ./profile.json
swift run ssh-autotunnelctl delete-profile "Old tunnel"
swift run ssh-autotunnelctl pac-rule-template > pac-rule.json
swift run ssh-autotunnelctl create-pac-rule ./pac-rule.json
swift run ssh-autotunnelctl update-pac-rule ./pac-rule.json
swift run ssh-autotunnelctl delete-pac-rule "Old routing"
swift run ssh-autotunnelctl network-rule-template > network-rule.json
swift run ssh-autotunnelctl create-network-rule ./network-rule.json
swift run ssh-autotunnelctl update-network-rule ./network-rule.json
swift run ssh-autotunnelctl delete-network-rule "Old direct network"
swift run ssh-autotunnelctl use-direct-current-network "PSI General"
swift run ssh-autotunnelctl connect "CERN LxPlus"
swift run ssh-autotunnelctl connect-hop "PSI General"
swift run ssh-autotunnelctl disconnect-hop "PSI General"
swift run ssh-autotunnelctl reconnect-hop "PSI General"
swift run ssh-autotunnelctl disconnect "CERN LxPlus"
```

## Configuration

Runtime configuration is stored in:

```text
~/Library/Application Support/SSHAutoTunnel/config.json
```

The app support directory is kept private to the current user, and `config.json` is written with user-only permissions because it contains the local API token.

Use `ssh-autotunnelctl export-config` to write a portable configuration export. The export intentionally omits the local API token and never contains Keychain secret values. Importing an export first writes a private `config.json.pre-import-*` backup, keeps the newest 10 pre-import backups, preserves the current machine's local API token, validates port conflicts and profile references, stops tunnels removed by the import, and restarts local servers when listener ports change.

Use `ssh-autotunnelctl validate-config` to dry-run a configuration export through the same schema, profile-reference, and port-conflict checks without changing the current configuration.

Both `validate-config` and `import-config` also accept a raw `config.json` backup file, including the private `config.json.pre-import-*` backups created before imports. Raw backups are converted to the redacted export format before they are sent to the local API, so the current machine's local API token is still preserved.

Use `ssh-autotunnelctl support-bundle` to write a redacted JSON bundle containing the portable configuration export plus diagnostics such as active ports, network fingerprint, runtime profile status, and file permission checks. Home-directory paths in diagnostics are shortened to `~`.

When `export-config` or `support-bundle` writes to a file path, the CLI applies user-only file permissions to the generated JSON file.

The Settings window exposes the same configuration export, validation, import, and support-bundle workflows with native macOS open/save panels. Settings imports also validate first and create a private pre-import backup before replacing the current configuration.

New installs open the main dashboard. Use **New Connection** to create a profile from a built-in template, or start from a blank profile. CERN LxPlus credentials can create a tunnel profile targeting `lxtunnel.cern.ch`, PSI General credentials can create a `login.psi.ch` tunnel through `hopx.psi.ch`, and PSI CMS Tier-3 credentials can be stored without a tunnel until a final worker/UI host is known.

Template-created credentials use these Keychain service names:

- `cern-lxplus-password`
- `cern-lxplus-otp-secret`
- `psit3-password`
- `psit3-otp-secret`
- `psi-general-password`
- `psi-general-otp-secret`

Existing `ssh-auto2fa` Keychain service names can still be checked and imported from settings:

- `cern-lxplus-otp-secret`
- `psit3-password`
- `psit3-otp-secret`

Settings, Shortcuts, and the CLI can also import literal `Host` entries from `~/.ssh/config`. Wildcard and negated host patterns are skipped because they do not map to one concrete tunnel profile.

Settings can generate a managed OpenSSH include for jump-host profiles and install it as `~/.ssh/config.d/ssh-autotunnel.conf`. It publishes readable names such as `ssh-autotunnel-hop-psi-cms-tier-3` while retaining endpoint hashes as compatibility aliases. A readable alias attaches to the app-owned ControlMaster socket; it does not translate to a direct fallback server. If that master is unavailable because the hop is disconnected, the app is stopped, or the app was uninstalled, OpenSSH deliberately falls through to a reserved `.invalid` hostname and fails closed. Restore the original `ProxyJump` before removing the integration if direct hop access is required.

**Check SSH Config** recursively follows `Include` files and reports safe replacements, manual recommendations, managed-integration status, and information without executing `Match exec` or inferring routes from domain suffixes. Existing equivalent single-hop `ProxyJump` targets can be selected only after the managed include is installed and current. Reviewed application shows a complete per-file diff, rechecks the configuration fingerprint and file metadata, creates private backups, and writes atomically. The API action `checkSSHConfig` and `ssh-autotunnelctl check-ssh-config` expose the report read-only; fixes remain Settings-only.

Shortcuts/App Intents expose tunnel connect/disconnect/reconnect, status, diagnostics, imports, export validation, exports, support bundles, system PAC apply/restore, and profile/PAC/network rule management. Shortcuts can also list configured profiles, PAC rules, and network rules as typed results, use picker-based profile/rule parameters for selected-item actions, and return the current PAC URL, diagnostics summary, network fingerprint, redacted configuration JSON, validation summaries, and redacted support-bundle JSON as automation values.

For external automation, generate a profile JSON template with `ssh-autotunnelctl profile-template`, edit it, then pass it to `create-profile` or `update-profile`. The template command does not require the app to be running.

PAC routing rules can be managed the same way with `ssh-autotunnelctl pac-rule-template`, `create-pac-rule`, `update-pac-rule`, and `delete-pac-rule`.

Direct-network policies can be managed with `ssh-autotunnelctl network-rule-template`, `create-network-rule`, `update-network-rule`, and `delete-network-rule`. `use-direct-current-network` asks the running app to create a policy from the current DNS search domain, Wi-Fi SSID, or gateway; pass a profile name to scope it to one tunnel. The older `trust-current-network` spelling remains an alias.

## Development Notes

See `AGENTS.md` for progress tracking, validation expectations, known gaps, and the repository workflow.

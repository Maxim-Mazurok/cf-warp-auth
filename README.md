# Cloudflare WARP reauthentication helper

A macOS LaunchAgent and shell script that periodically ask `warp-cli` to start the Cloudflare Access reauthentication flow in the logged-in user's session.

The script checks every 30 minutes by default and rate-limits actual attempts to once every 6 hours. The CLI command may open a browser; a successful command exit does not prove that the user completed authentication or that the WARP session was refreshed.

## Status

This is an experimental personal utility. The saved May 7, 2026 log contains only `--dry-run` executions. The LaunchAgent was not installed on the machine when this repository was prepared, so scheduled operation has not been demonstrated.

The notes in [`docs/warp-reauth-findings.md`](docs/warp-reauth-findings.md) record the investigation and setup commands. Paths use `~` in the instructions. The LaunchAgent runs the script through the current user's shell so it can resolve `$HOME` without embedding a username.

## Files

- `bin/warp-reauth-refresh.sh` — checks WARP status, rate-limits attempts, invokes `warp-cli debug access-reauth`, and logs output with the refresh URL redacted.
- `launchd/com.example.warp-reauth.plist` — LaunchAgent configuration using the current user's home directory.
- `docs/warp-reauth-findings.md` — investigation notes and setup instructions.

The local Cloudflare WARP installer package is intentionally excluded from Git. Obtain WARP from Cloudflare through the appropriate distribution channel.

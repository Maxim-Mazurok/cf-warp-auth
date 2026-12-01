# Cloudflare WARP Reauthentication Findings

## What WARP Is Doing

The installed package is `Cloudflare_WARP_2026.3.846.0.pkg`. It installs:

- `/Applications/Cloudflare WARP.app`
- `/Library/LaunchDaemons/com.cloudflare.1dot1dot1dot1.macos.warp.daemon.plist`
- `/usr/local/bin/warp-cli`

The daemon is root-run and launches:

```text
/Applications/Cloudflare WARP.app/Contents/Resources/CloudflareWARP
```

The GUI app registers the URL scheme:

```text
com.cloudflare.warp
```

Binary strings and daemon task dumps show the notification path as a WARP daemon/UI event named:

```text
TeamsReauth
reauth_zt_notification
teamsReauthRequired
daemon_teams_auth
```

So the macOS notification is only the user-visible frontend for a WARP/Cloudflare Access reauthentication flow. It is not the best automation hook.

## Direct Reauth Hook

The installed CLI exposes:

```sh
/Applications/Cloudflare\ WARP.app/Contents/Resources/warp-cli debug access-reauth
```

Running it returned:

```text
A browser should have opened at the following URL:

https://<team-name>.cloudflareaccess.com/cdn-cgi/access/refresh-identity
```

Cloudflare documents the same `refresh-identity` URL as the manual way to refresh a Cloudflare One Client/WARP session. Reauthenticating resets the client session duration and refreshes IdP group information.

## Recommended Automation

Run the CLI refresh command periodically from the logged-in user's LaunchAgent context. This matters because Microsoft Enterprise SSO/Company Portal integration is a user-session/browser integration; a root LaunchDaemon or fully headless process is less likely to have the brokered SSO state.

Install:

```sh
chmod +x ~/cf-warp-auth/bin/warp-reauth-refresh.sh
mkdir -p ~/Library/LaunchAgents
cp ~/cf-warp-auth/launchd/com.example.warp-reauth.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.example.warp-reauth.plist
launchctl enable gui/$(id -u)/com.example.warp-reauth
launchctl kickstart -k gui/$(id -u)/com.example.warp-reauth
```

Manual test:

```sh
~/cf-warp-auth/bin/warp-reauth-refresh.sh --force
tail -n 20 ~/Library/Logs/warp-reauth.log
```

The default schedule checks every 30 minutes but only attempts reauthentication every 6 hours. Adjust `WARP_REAUTH_MIN_INTERVAL_SECONDS` in the plist if your Cloudflare policy uses a shorter session duration.

## Alternatives Considered

- Notification scraping/clicking: brittle and unnecessary. The daemon and GUI expose the underlying flow, and the CLI can trigger it directly.
- Querying Notification Center storage: possible but version-dependent, privacy-sensitive, and still only gets back to the same UI click.
- Headless Playwright/Chromium: usually unreliable for Microsoft Intune/Enterprise SSO because the SSO broker depends on Apple/Microsoft integration with Safari, Edge, Chrome with the Microsoft SSO extension, MSAL, or allowlisted native apps. A pure headless browser will not generally get the same brokered token behavior.
- Opening the documented refresh URL directly: works, but `warp-cli debug access-reauth` is preferable because it asks WARP for the correct team URL and uses WARP's own browser-opening path.
- Admin-side fix: increase Cloudflare client session duration, change Gateway/Access policy session duration, or use a service-oriented access pattern for the autonomous agent if your security team supports that.

# blockblockgo v1.4.2

Update checker hotfix.

## Fixed

- **"Update check failed (HTTP 0)" no longer stops update checks on networks
  that block or reroute GitHub's API.** When `api.github.com` cannot be reached,
  is rate-limited or returns an error, the checker now falls back to github.com's
  public release feed and release page on desktop and Android, so checking for
  updates and one-press updating keep working.
- **Proxies and VPNs configured on Windows are now used.** Browsers follow the
  Windows system proxy automatically, but Godot's HTTP client does not. The
  updater now detects the Windows proxy (and `HTTPS_PROXY`/`HTTP_PROXY`) and
  retries through it when a direct connection fails. Update downloads use the
  same route.
- **Network failures now explain themselves.** Instead of a bare "HTTP 0", the
  update dialog says what went wrong in plain language (couldn't find GitHub /
  couldn't connect / timed out / secure connection rejected) and lists likely
  causes such as a firewall, VPN, proxy, wrong clock or antivirus HTTPS
  scanning. Technical result codes appear underneath for troubleshooting.
  Server errors still keep their status code, and rate limits and missing
  releases keep their own explanations.

## Notes

- If your current copy shows **"Update check failed (HTTP 0)"**, its old checker
  cannot detect this release: download v1.4.2 once by hand from the release
  page. After that, **CHECK FOR UPDATES** and **UPDATE NOW** will work normally.
- Everything from v1.4.1 is included: the Impossible Edition premature
  game-over fix, v1.4.0's Tournament mode, 2–8 player multiplayer and Power-Up
  as a multiplayer mode.

**https://trexcorcoran-design.github.io/blockblock-go/** — reload the page to
get this update; saves, names and settings are kept.

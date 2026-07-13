# Gamepad Framework — working rules

Controller-first FiveM framework. No dependencies (no ESX/QBCore/MySQL);
player data persists as JSON files inside the resources under
`resources/[gamepad]/`. See [README.md](README.md) and [CONTROLS.md](CONTROLS.md).

Repo root = FXServer's server-data dir:
`s:\GTA 5 Servers\FiveM Resource Development\FiveM-Gampad-Framework`

## Restarting the dev server (do this after ANY resource change)

Run the one canonical launcher, in the current shell, and confirm it prints `OK:`:

```powershell
& 's:\GTA 5 Servers\FiveM Resource Development\FiveM-Gampad-Framework\dev-server.ps1'
```

It kills any old server, starts a new one WITH NO WINDOW, and verifies port
30120 is listening. If it prints `OK:` you're done; if `FAIL:`/`WARN:`, read
`server.log`, fix the resource, run it again.

NON-NEGOTIABLE — a server console window must NEVER appear on the user's desktop:

- ✅ ONLY start the server with `dev-server.ps1` (uses a `CreateNoWindow`
  console — FXServer has no window to show).
- ❌ NEVER launch `run.cmd`, `cmd /c ...FXServer`, `Start-Process`, or
  `Win32_Process.Create` — each attaches a visible console FXServer force-shows
  (the "Cfx.re Server (FXServer/gta5)" window). `-WindowStyle Hidden` and
  `ShowWindow=0` do NOT stop it.
- ❌ NEVER use `-ExecutionPolicy Bypass` (blocked) — just `& '...\dev-server.ps1'`.
- After it runs, glance for a stray window; the script hides any as a backstop.

Tip: for a single edit you can `restart <resource>` in the live server console
— but this dev server runs windowless, so a full `dev-server.ps1` run is normal.

Note: a WiFi/network change sends the server a SIGHUP and it exits. That's not a
bug — just re-run `dev-server.ps1`.

## End-of-work recap (required after any code change)

End the final response with these exact sections (skip only for pure
conversation, docs-only edits, or trivial one-liners the user watched happen):

- **What was added** — plain list of what changed.
- **How it works** — simply, light on jargon; reader is the server owner.
- **How to try it** — concrete in-game steps (buttons, places).
- **Honest feedback** — what's solid vs. fragile/janky, no sugar-coating.
- **Recommendations** — what I'd add/change/remove next, with reasoning.

## Keep player-facing guidance fresh

After renaming/replacing a feature or changing its controls, sweep ALL the
places that teach it (loading-screen tips, controls lists, CONTROLS/README docs,
notify/help strings) so guidance never goes stale.

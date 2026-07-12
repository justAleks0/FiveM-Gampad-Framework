# Gamepad Framework for FiveM

A controller-first framework for FiveM servers. Every menu, editor and
interaction is designed to be driven entirely from a gamepad (keyboard works
too, but the pad comes first). No dependencies — no ESX, no QBCore, no MySQL.
Player data persists as JSON files inside the resources themselves.

Built for small / single-player servers: everything works solo and over LAN,
including for clients that connect without a Cfx license identifier.

## What's inside

| Resource | What it does |
|---|---|
| **gamepad-core** | Sky-camera spawn selector (D-pad to cycle, A to spawn) with automatic **Last Location** persistence, controller/keyboard input detection, per-input-device aim-assist enforcement, vibration on damage |
| **gp-radial** | Hold-**R3** + flick-right-stick radial menu (R3's "look behind" is repurposed). Context-aware: resources register *providers* that decide what entries appear each time it opens |
| **gp-appearance** | Full character editor navigated with the D-pad (opens automatically on first join), JSON persistence, plus uniform exports so job resources can dress/undress players without losing their saved look |
| **gp-holster** | Draw/holster animation when selecting weapons from the weapon wheel |
| **gp-economy** | Cash HUD (top-right), `AddMoney`/`GetBalance` exports, JSON-persisted balances |
| **gp-phone** | Controller-driven smartphone (press **D-pad Up**): threaded **Messages** between players, **Contacts**, a **Bank** app that transfers cash via gp-economy, a **Me** ID card and switchable wallpapers. Each player gets a `555-XXXX` number; contacts and texts persist as JSON |
| **gp-admin** | Hold **Select/Share** ~½ s → admin hub → live **Points Editor**: reposition any registered marker/blip/spawn in-game, changes broadcast live and survive restarts |

Full player-facing control reference: [CONTROLS.md](CONTROLS.md).

## Requirements

- FXServer (Windows or Linux). Get builds from the
  [official changelog API](https://changelogs-live.fivem.net/api/changelog/versions/win32/server)
  — use the `recommended_download` URL. (Don't trust the raw runtime.fivem.net
  directory listing; it has served years-stale builds.)
- OneSync enabled (`set onesync on`).
- No database, no other frameworks.

## Install

1. Copy `resources/[gamepad]` into your server's `resources/` folder
   (keep the `[gamepad]` category folder).
2. Merge `server.cfg.example` into your `server.cfg` — at minimum the seven
   `ensure` lines, `set onesync on`, and your own `sv_licenseKey`.
3. Put your admin name/identifier in `resources/[gamepad]/gp-admin/config.lua`.
4. Start the server. Data files (`appearances.json`, `balances.json`,
   `lastlocations.json`, `point_overrides.json`, `phones.json`) are created
   automatically on first use — a fresh copy needs none of them.

Start order matters only in that `gamepad-core` should come first; the
`server.cfg.example` ensures them in a known-good order.

## Configuration

- `gamepad-core/config.lua` — spawn points (add one per hub as your server
  grows), default ped model, respawn delay, aim-assist mode per input device,
  vibration toggle.
- `gp-admin/config.lua` — `AdminConfig.Admins` (player names or full
  identifier strings) and `AdminConfig.Points`, the list of points the in-game
  Points Editor can move.
- `gp-appearance`, `gp-economy`, `gp-holster`, `gp-radial`, `gp-phone` work out
  of the box. `gp-phone/config.lua` tweaks the open button, number prefix and
  wallpapers.

## Building on top of it (API)

**Radial menu entries** — register a provider from any client script; it runs
every time the menu opens, so return only what fits the player's current
context:

```lua
exports['gp-radial']:AddProvider(function()
    return {
        { label = 'Order Taxi', event = 'myjob:orderTaxi', args = nil },
    }
end)
```

**Money** (server side):

```lua
exports['gp-economy']:AddMoney(src, 250)
local cash = exports['gp-economy']:GetBalance(src)
```

**Uniforms** (client side) — dress the player for a job without touching their
saved appearance, then restore it:

```lua
exports['gp-appearance']:ApplyUniform(uniformTable)
exports['gp-appearance']:Restore()
```

**Admin checks** — `exports['gp-admin']:IsAdmin()` on the client (self) or
`exports['gp-admin']:IsAdmin(src)` on the server.

**Input** — `exports['gamepad-core']:IsUsingGamepad()` and
`exports['gamepad-core']:IsGameplayReady()` (true once the player has picked a
spawn and control has been handed over).

**Movable points** — add a `{ key, label }` entry to `AdminConfig.Points`,
then listen for the `gp-admin:overrides` client event (fired on join and on
every live change) and apply `overrides[yourKey]` (`x, y, z, h`) to your
marker/blip. See how `gamepad-core` handles `spawn_legion` for a template.

**Duty flag** — fire `TriggerEvent('gp:dutyChanged', true/false)` when a
player clocks in/out of a job; `gp-appearance` hides its editor entry while on
duty so the uniform can't be overwritten.

## Data & privacy notes

- Player data is keyed by `license:` identifier when available; LAN clients
  without one fall back to their first identifier (usually `ip:`) or name.
- The `.gitignore` keeps player data JSONs and logs out of the repo, so the
  repo stays a clean template no matter how much you play on a live copy.
- Never commit a real `sv_licenseKey` — keep it in your live `server.cfg`
  only. `server.cfg.example` ships with a placeholder.

## Packing a release

`pack.ps1` builds `dist/gamepad-framework.zip` containing the resources, docs
and example config, with player data excluded — ready to upload anywhere:

```powershell
powershell -ExecutionPolicy Bypass -File pack.ps1
```

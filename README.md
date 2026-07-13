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
| **gp-appearance** | Full character editor navigated with the D-pad; opens automatically on first join, and after that you must visit the in-world **Plastic Surgeon** (map blip + walk-up marker) to change your look. JSON persistence, plus uniform exports so job resources can dress/undress players without losing their saved look |
| **gp-holster** | Draw/holster animation when selecting weapons from the weapon wheel |
| **gp-ragdoll** | Realistic limp-body ragdoll on death, and drops whatever you were holding (gun, phone) so it falls with physics |
| **gp-aircontrol** | Steer your body while falling — push the Left Stick / WASD to glide, camera-relative, toward a safer landing instead of dropping straight down. Gentle by design; leaves skydiving/parachuting to the game |
| **gp-crash** | Crashes with consequences, scaled to how hard you hit: the **panel you strike crumples** in, **tyres blow out**, **windows shatter**, and on a bad hit the **hood and a door tear off** and the **fuel tank ruptures** (bleeds the gp-vehiclehud tank dry). Plus a **seatbelt** (D-pad Down / **B**) that (un)buckles you so a hard stop throws you through the windscreen, impact **injury** that feeds gp-blood/gp-ems, engines that **die for good** (and smoke) on a bad hit, and camera shake / blur / rumble scaled to the impact |
| **gp-vehiclehud** | In-car HUD that fades in when you sit in a vehicle: **speedometer** + gear, **fuel** gauge, **engine** health, **seatbelt** indicator (reads gp-crash), and a **street name + compass**. Ships a standalone **fuel system** — every car carries a networked tank that drains as you drive (harder on the throttle), a low-fuel warning, engine sputter at empty, and **gas-station refuelling** (drive onto a forecourt, hold to fill, pay per percent via gp-economy) |
| **gp-blood** | Wound/blood decals when you're hurt, heavy wounds on the corpse, and a blood pool that spreads under the body on death |
| **gp-ems** | No instant respawn — on death an **AI ambulance + paramedics** drive to you, load you, take you to a hospital bed and heal you up. Station / drop-off / bed are placeable in the admin **Points Editor** |
| **gp-cordon** | Emergency **cordon zones** — an incident (death, shooting, crash) seals off the area: civilian AI reroutes around it, and civilian players who linger inside get warned then penalised. Exposes a central registry other systems can query |
| **gp-economy** | Cash HUD (top-right), `AddMoney`/`GetBalance` exports, JSON-persisted balances |
| **gp-jobs** | Employment seed: pays a paycheck every 2 minutes — a job's rate if employed, or flat **state support** (default $50) while unemployed. No jobs exist yet; `SetJob`/`GetJob`/`GetJobInfo` exports are ready for job resources to build on |
| **gp-phone** | Controller-driven smartphone (press **D-pad Up**): threaded **Messages** between players, **Contacts**, a **Bank** app that transfers cash via gp-economy, a **Me** ID card and switchable wallpapers. Each player gets a `555-XXXX` number; contacts and texts persist as JSON |
| **gp-taxi** | Order an NPC cab from the phone (call **Downtown Cab Co.**) or the radial menu. The cab drives to you, takes you to your map waypoint, and charges a distance-based fare via gp-economy |
| **gp-admin** | Hold **Select/Share** ~½ s → GTA-Online-style admin hub. **Self** (heal, godmode, noclip, teleport-to-waypoint, give cash), **World** (time/weather/freeze, server-wide & live), **Players** (go to / bring / heal / kick), **Points Editor** (reposition any registered marker/blip/spawn, broadcast live and persisted), **Admins** (promote/demote online players live). Owner + config admins are protected |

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
2. Merge `server.cfg.example` into your `server.cfg` — at minimum the
   `ensure` lines, `set onesync on`, and your own `sv_licenseKey`.
3. Set `AdminConfig.Owner` (and any extra `AdminConfig.Admins`) in
   `resources/[gamepad]/gp-admin/config.lua`. The owner can never be
   demoted/kicked in-game and can promote others live from the Admins menu.
4. Start the server. Data files (`appearances.json`, `balances.json`,
   `lastlocations.json`, `point_overrides.json`, `world_state.json`,
   `admins.json`, `phones.json`) are created
   automatically on first use — a fresh copy needs none of them.

Start order matters only in that `gamepad-core` should come first; the
`server.cfg.example` ensures them in a known-good order.

## Configuration

- `gamepad-core/config.lua` — spawn points (add one per hub as your server
  grows), default ped model, respawn delay, aim-assist mode per input device,
  vibration toggle.
- `gp-admin/config.lua` — `AdminConfig.Owner` (protected super-admin),
  `AdminConfig.Admins` (extra baked-in admins, names or full identifiers),
  `AdminConfig.Points` (points the Points Editor can move), and the
  `TimePresets` / `WeatherPresets` shown in the World menu. Admins promoted
  in-game are stored separately in `gp-admin/admins.json`.
- `gp-appearance` — the Plastic Surgeon lives inside the hospital. Vanilla GTA
  hospitals are empty shells, so `resources/[map]/pillbox_hospital` ships a clean
  walk-in interior (it re-activates the vanilla Central LS Medical Center
  interior — see its folder for the upstream source). It's a third-party map,
  not framework code: keep it out of any release you pack, and swap in a
  different hospital MLO if you prefer. To reposition the surgeon inside the
  interior, walk to the spot, run `/surgeonhere`, and paste the printed line
  into the `SURGEON` block at the top of `gp-appearance/client.lua`
  (`SURGEON.ipl` force-loads an IPL if a replacement MLO needs one).
- `gp-economy`, `gp-holster`, `gp-radial`, `gp-phone` work out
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

**Menu lock** — any full-screen menu should call
`exports['gamepad-core']:SetMenuOpen('your-key', true/false)` around itself and
check `exports['gamepad-core']:IsMenuOpen()` before opening, so menus never
stack on top of each other. Kept separate from `IsGameplayReady` on purpose:
actions triggered from inside a menu (ordering a cab mid phone-call) still fire.

**Movable points** — add a `{ key, label }` entry to `AdminConfig.Points`,
then listen for the `gp-admin:overrides` client event (fired on join and on
every live change) and apply `overrides[yourKey]` (`x, y, z, h`) to your
marker/blip. See `gamepad-core` (`spawn_legion`) and `gp-appearance`
(`surgeon`, which drags a live blip via `SetBlipCoords`) for templates.

**Duty flag** — fire `TriggerEvent('gp:dutyChanged', true/false)` when a
player clocks in/out of a job; the `gp-appearance` Plastic Surgeon refuses
service while on duty so the uniform can't be overwritten.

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

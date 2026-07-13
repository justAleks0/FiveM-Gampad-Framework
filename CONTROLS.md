# Gamepad Server — Controls

## Everyone

| Action | Gamepad | Keyboard |
|---|---|---|
| Choose spawn (on join only) | **D-pad Left/Right** to cycle Legion Square / Last Location, **A** to spawn | **Arrow Left/Right**, **Enter** |
| When you die | No respawn button — an **AI ambulance** is dispatched, drives to you, loads you, takes you to a hospital bed and heals you up. Just wait it out. | Same |
| Open radial menu | Hold **R3** (right-stick click), flick **Right Stick** to pick, release to confirm. R3 no longer looks behind. | Hold **Arrow Down**, cycle with **Arrow Left/Right**, release to confirm |
| Draw / holster weapon | Weapon wheel (**LB**) — animation plays automatically | Weapon wheel (**Tab**) |
| Change your looks | Visit the **Plastic Surgeon** at the hospital (**H** blip on the map), stand on the marker and press **D-pad Right / E**. Opens automatically on first join. | `/appearance` (only works at the hospital) |
| Open phone | **D-pad Up** (or radial menu → **Phone**, or `/phone`) | **Up Arrow** |
| Steer while falling | Once you're actually falling (off a ledge/roof), lean with the **Left Stick** toward where you're looking to glide that way — or push back to brake. Gentle nudge, not a jetpack; skydiving/parachuting is unchanged | **WASD** (camera-relative) |
| Seatbelt (in a vehicle) | Tap **D-pad Down** to buckle/unbuckle. Unbelted, a hard crash throws you through the windscreen; belted, the belt soaks up most of the hit. A notification confirms on/off. The **HUD belt icon** goes red and pulses while you're unbuckled | **B** (rebindable in Settings → Key Bindings → "Toggle seatbelt") |
| Refuel at a gas station | Drive onto a **⛽ station forecourt** (marked on the map), then **hold** the refuel button to fill the tank — either from the **driver's seat** (stopped) or **on foot standing next to your car** at a pump. You pay per percent from your wallet as it rises; release, or a full tank / empty wallet, stops it | **Hold E** (D-pad Right on a pad) |

### Vehicle HUD

Whenever you're sitting in a car it fades in (bottom-right + a compass strip up
top) and fades out when you leave:

| Readout | What it shows |
|---|---|
| **Speedometer** | Big central dial + digital speed and current **gear** (**R**/**N** shown when reversing/neutral). Units set in `gp-vehiclehud/config.lua` (mph default) |
| **Fuel** | Left ring — tank percent; turns amber then **red** as it runs low, and you get a "Low fuel" warning. At empty the engine sputters and dies |
| **Engine** | Right ring — engine health; amber/red as it takes damage (crashes hurt it via gp-crash) |
| **Seatbelt** | Green when buckled, red + pulsing when not |
| **Street + compass** | Top-centre: a moving compass tape with your **heading** and the **street** you're on |

### Phone controls

Your character physically pulls the phone out and holds it while it's open,
and puts it away when you close it. Drive the whole phone with the D-pad — no
mouse. Text is typed with the game's on-screen keyboard (works on controller
too).

| Action | Gamepad | Keyboard |
|---|---|---|
| Move / highlight | **D-pad** | **Arrow keys** |
| Open app / select / send | **A** | **Enter** |
| Back (from home screen: close) | **B** | **Backspace / Esc** |
| Delete highlighted contact | **X** | **X** |

Apps: **Messages** (text any `555-XXXX` number; conversations are saved),
**Contacts**, **Bank** (send cash to another player's number — they must be
online), **Me** (a live portrait of your character, your number + wallet;
press **A** for more details — gender, health, armor, location, player ID),
**Settings** (wallpaper + ringtone). In **Contacts**, the pinned
**🚕 Downtown Cab Co.** entry is a *call* — press **A** to dial it: your
character holds the phone to their ear, it rings twice, then a dispatcher
picks up and you have an actual conversation. Use the **D-pad** to pick your
reply, **A** to say it; choose "send a cab" to dispatch one. Press **B** at
any time to hang up. Pick your ringtone in **Settings**.

### Taxi

| Action | How |
|---|---|
| Order a cab | Phone → **Contacts** → call **Downtown Cab Co.** (talk to the dispatcher, pick "send a cab"), or radial menu → **Order Taxi** (or `/taxi`) |
| Choose destination | Once you're in the cab, **set a waypoint** on the map — the driver takes you there |
| Pay | Fare is charged automatically on arrival (distance-based) |
| Cancel | Radial menu → **Cancel Taxi**, or just don't get in (the cab leaves) |

### Character editor controls

| Action | Gamepad | Keyboard |
|---|---|---|
| Switch category | **D-pad Up / Down** | **Arrow Up / Down** |
| Change value | **D-pad Left / Right** (hold to scroll fast) | **Arrow Left / Right** |
| Rotate character | **Left Stick** | **A / D** |
| Save | **A** | **Enter** |
| Discard changes | **B** | **Backspace** |

## Money

| Action | How |
|---|---|
| Wallet | Cash shows top-right |

## Admin (owner + admins listed in gp-admin/config.lua)

Only the **owner** (`AdminConfig.Owner`) and listed/promoted admins can open
this. The owner is protected — can't be kicked or demoted in-game.

| Action | How |
|---|---|
| Open admin menu | **Hold Select/Share** (the Back button) for ~½ s — like the GTA Online interaction menu. Keyboard: hold **M**. A quick tap still switches the camera as normal. Admin tools are NOT in the radial menu |
| Navigate | **D-Pad Up/Down** move, **Left/Right** adjust (time/weather), **A** select, **B** back/close |
| **Self** | Heal & armor, toggle **Godmode**, toggle **Noclip** (turning it on closes the menu; fly with **Left-stick/WASD**, **RT/Space** up, **LT/Ctrl** down, hold **A/Shift** for speed; hold **Select** to reopen the menu and switch it off), **Teleport to waypoint**, give yourself cash |
| **World** | Cycle **Time** and **Weather** with Left/Right then **A** to apply, or **Freeze time** — all server-wide and live for everyone |
| **Players** | Pick an online player → **Go to them**, **Bring to me**, **Heal**, or **Kick** |
| **Points Editor** | Pick a point → the menu closes and a **see-through ghost** of it appears (a person, a car, or a ground ring). **Aim** with the camera to position it, **D-Pad Left/Right** to rotate, **A** to place, **B** to cancel. Nothing is placed until you confirm. **X** on the list resets a point to default. Applies live for everyone and survives restarts. Also `/adminpoints`. Tip: turn on **Noclip** first to fly up and place things from above |
| **Admins** | Pick an online player → **A** promotes/demotes them live. Owner and config-baked admins show `[owner]`/`[config]` and are protected |

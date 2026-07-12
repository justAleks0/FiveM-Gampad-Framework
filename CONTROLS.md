# Gamepad Server — Controls

## Everyone

| Action | Gamepad | Keyboard |
|---|---|---|
| Choose spawn (on join and after death) | **D-pad Left/Right** to cycle Legion Square / Last Location, **A** to spawn | **Arrow Left/Right**, **Enter** |
| Open radial menu | Hold **R3** (right-stick click), flick **Right Stick** to pick, release to confirm. R3 no longer looks behind. | Hold **Arrow Down**, cycle with **Arrow Left/Right**, release to confirm |
| Draw / holster weapon | Weapon wheel (**LB**) — animation plays automatically | Weapon wheel (**Tab**) |
| Character editor | Radial menu → **Appearance** (opens automatically on first join) | `/appearance` |
| Open phone | **D-pad Up** (or radial menu → **Phone**, or `/phone`) | **Up Arrow** |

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
**Settings** (wallpaper).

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

## Admin (names listed in gp-admin/config.lua)

| Action | How |
|---|---|
| Open admin menu | **Hold Select/Share** (the Back button) for ~½ s — like the GTA Online interaction menu. Keyboard: hold **M**. A quick tap still switches the camera as normal. Admin tools are NOT in the radial menu |
| Move any point (markers, blips, spawns) | Stand where the point should be → hold **Select** → **Points Editor** (or `/adminpoints`) → pick the point with D-pad → **A** to set it there. Changes apply live for everyone and survive restarts |

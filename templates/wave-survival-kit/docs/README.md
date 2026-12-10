# Wave Survival Starter Kit

A complete, playable wave survival game for Roblox Studio. Waves, bosses, endless mode, saving,
a shop with Robux products, daily login rewards and a HUD, all wired together and driven by one
settings file. Press Play and it works in an empty baseplate. Then swap in your own map and enemies.

## What's inside

| Part | What it does |
| --- | --- |
| `Config` | Every setting in one place: waves, enemies, bosses, rewards, prices, Robux ids |
| `Game` | Wires the systems together. You don't need to edit it |
| `Modules/WaveSystem` | Intermission, waves, a boss every N waves, endless scaling, simple chase AI |
| `Modules/PlayerData` | Saving with retries, autosave, session locking and leaderstats. Never overwrites a save after a failed load |
| `Modules/Shop` | Coin items, gamepasses and developer products. Prices live on the server, and a Robux purchase can't pay twice or get lost |
| `Modules/DailyRewards` | 7-day login streak, once per UTC day, resets on a missed day |
| `World` | Fallback arena and block enemies so the kit runs with nothing imported |
| `WaveKitHud` | Wave banner, coin toasts, Daily panel, Shop panel and the starter blaster |

Everything is server-authoritative: the client can only ask, and the server checks.
All code is plain, commented, `--!strict` Luau. No obfuscation, no `require(assetId)`, no
`loadstring`, nothing downloaded at runtime.

## Install

### From the Toolbox (model)

1. Open **Toolbox > Inventory > My Models**, and click **Wave Survival Starter Kit** to insert it.
2. Press **Play**. The `Installer` script moves the kit into place and starts it.

That's it for testing. For a permanent install (recommended before you publish your game):

1. Drag `WaveSurvivalKit > ServerScriptService > WaveSurvivalKit` into **ServerScriptService**.
2. Drag `WaveSurvivalKit > StarterPlayerScripts > WaveKitHud` into **StarterPlayer > StarterPlayerScripts**.
3. Delete the leftover `WaveSurvivalKit` model from Workspace.
4. Add a **Script** in ServerScriptService with this one line:
   ```lua
   require(game.ServerScriptService.WaveSurvivalKit.Game).Start()
   ```

### From the place file (.rbxl)

Open `WaveSurvivalKit.rbxl` in Studio and press Play. Everything is already in place.

## Make it your game

Open `ServerScriptService > WaveSurvivalKit > Config`. Every line has a comment. The common changes:

- **Harder or easier waves:** `Config.Waves` (`BaseCount`, `CountPerWave`, `BossEvery`, `NormalWaves`).
- **Your own enemies:** create a Folder named `WaveEnemies` in **ServerStorage** and put your enemy
  Models in it. Each needs a `Humanoid` and a `HumanoidRootPart`. Name them to match
  `Config.Enemies` and `Config.Bosses`. Optional: a `TouchDamage` number attribute on a model.
- **Your own map:** add a Folder named `EnemySpawns` anywhere in Workspace with Parts where enemies
  should appear, and an optional Part named `BossSpawn`. When `EnemySpawns` exists, the demo arena isn't built.
- **Your own weapons:** set `Config.GiveBlaster = false`. Kills still pay coins as long as your
  weapon adds the standard `creator` ObjectValue to the enemy's Humanoid (most weapon kits do).
- **Shop items:** add entries to `Config.ShopItems`. They show up in the Shop panel automatically.
- **Daily rewards:** edit `Config.DailyRewards`.

## Turn on saving in Studio

Saving uses DataStores. In Studio they need a published place:

1. **File > Publish to Roblox**.
2. **Game Settings > Security > Enable Studio Access to API Services**.

Without this, the kit still runs in Studio with in-memory data (you'll see a warning in Output),
so you can test everything except rejoining.

To test saving: **Test > Clients and Servers > 2 players**, earn coins, leave and rejoin.

## Set up Robux purchases

1. Go to **Creator Dashboard > your experience > Monetization**.
2. Create a **Pass** (for VIP) and a **Developer Product** (for the coin pack).
3. Paste their ids into `Config.VipGamePassId` and `Config.CoinPackProductId`.

While an id is `0`, the button shows "Not for sale yet" instead of prompting.

## Test the daily streak

Set `Config.TestDayOffset` to `1`, `2`, `3`... between test runs to pretend days have passed.
**Set it back to `0` before you publish.**

## Use the systems from your own scripts

```lua
local Game = require(game.ServerScriptService.WaveSurvivalKit.Game)
Game.Store:Update(player, function(data) data.Coins += 25 end)
local data = Game.Store:Get(player) -- nil until loaded
Game.Shop:HasPass(player, "VIP")
```

Wave state for your own UI is in attributes on `ReplicatedStorage.WaveState`:
`Phase`, `Wave`, `Countdown`, `EnemiesLeft`, `IsBossWave`, `BossName`.

## FAQ

**Can I use this in a game I sell or make money from?** Yes. See `LICENSE.md`.

**Can I use it in client commissions?** Yes, inside the client's game. You can't resell the kit itself.

**Does it work on mobile?** Yes: the blaster fires where you tap, and the panels fit a phone in
landscape. The HUD uses fixed pixel sizes, so check your layout with Studio's Device Emulator
and resize in `WaveKitHud` if you add more buttons. Gamepads aren't supported by the starter HUD.

**My enemies don't move.** Check that each enemy model has a `Humanoid` and a `HumanoidRootPart`,
and that the parts aren't anchored.

## Support

Use the support contact on the store page. Please include what you changed in `Config` and
any red errors from the Output window.

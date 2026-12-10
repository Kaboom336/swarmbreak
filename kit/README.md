# Roblox Showcase Kit

Four standalone, server-secure systems pulled out of Swarm Break and rebuilt to drop into any game.
Each module is one file, `--!strict`, commented, and unit-tested.

| Module | What it does | Selling point |
| --- | --- | --- |
| `src/PlayerData.luau` | Loads, autosaves and saves player data, with leaderstats | Never overwrites a save after a failed load; session lock stops server-hop data loss; retries |
| `src/WaveSystem.luau` | Intermission, waves, bosses every N waves, endless scaling | One settings table tunes everything; any UI reads state from attributes |
| `src/Shop.luau` | Coin shop, gamepasses, developer products | Prices live on the server; Robux receipts can't pay twice or get lost |
| `src/DailyRewards.luau` | 7-day login rewards with a streak | Pays once per UTC day; streak resets on a missed day; test clock for recording |

## Try the demo

The demo place wires all four together: a small arena, block enemies, a blaster, a wave banner,
a Daily panel and a Shop panel.

1. Build it: `rojo build default.project.json -o ShowcaseKit.rbxl` (or use the prebuilt file), then open it in Studio.
   Live-sync instead: `rojo serve`, then Plugins > Rojo > Connect.
2. Press Play. Click Daily to claim, shoot enemies for coins, open Shop to buy the Speed Coil.
3. To test saving: File > Publish to Roblox, then Game Settings > Security > Enable Studio Access to API Services.
   Then Test > Clients and Servers > 2 players. Leave and rejoin, and your coins are still there.
4. To show the streak growing, set `TestDayOffset` in `demo/server/Main.server.luau` to 1, 2, 3 between runs.
5. Robux prompts need real ids: create a gamepass and a developer product in Creator Dashboard and
   replace the `Id = 0` values in `Main.server.luau`.

## Use it in a client's game

1. Copy the module(s) into `ServerScriptService`.
2. Copy the setup block from the top of each module into a server Script and change the settings.
3. Add the fields each module needs to your PlayerData Template (each module's header lists them).

## Checks

```
lune run tests/run.luau          # unit tests (no Studio needed)
stylua --check src tests demo    # formatting
selene src demo                  # lint
rojo build default.project.json -o ShowcaseKit.rbxl
```

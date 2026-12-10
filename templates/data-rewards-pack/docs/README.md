# Safe Player Data + Daily Rewards

Two drop-in server modules for any Roblox game: data saving that doesn't lose progress, and a
7-day login reward streak. Plain, commented, `--!strict` Luau, with an example setup script and
an optional claim button.

## What's inside

| Part | What it does |
| --- | --- |
| `PlayerData` | Loads, autosaves and saves player data, with leaderstats |
| `DailyRewards` | 7-day login streak with rewards you choose |
| `ExampleSetup` | A Script (disabled) showing both modules set up together |
| `DailyButton` | Optional LocalScript: a simple "Claim day N" button |

### Why PlayerData is safe

- **Never overwrites real data with a blank save.** If a load fails, that player is marked
  "not loaded" and nothing is written for them.
- **Session lock** stops data loss when players hop servers quickly.
- **Retries** failed DataStore calls with backoff, autosaves on a timer, and saves everyone on shutdown.
- **Template merging:** add a new field later and old saves get it automatically.
- **Studio friendly:** without API access it runs with in-memory data so you can still test.

### How DailyRewards works

- One claim per UTC day. Claiming the next day grows the streak, missing a day resets it.
- Day 8 starts over at day 1 (or set `HoldLastReward = true` to keep paying the last reward).
- The server decides everything. The client can only ask for the status or to claim.
- `TestDayOffset` lets you test day 2, 3, 4... without waiting.

## Install

1. Insert the model from **Toolbox > Inventory > My Models**.
2. Drag `PlayerData`, `DailyRewards` and `ExampleSetup` into **ServerScriptService**.
3. Select `ExampleSetup` and tick **Enabled** in Properties.
4. Optional: drag `DailyButton` into **StarterPlayer > StarterPlayerScripts**.
5. Delete the empty model left in Workspace and press **Play**.

## Use it

```lua
-- anywhere on the server, after store:Start()
store:Update(player, function(data)
	data.Coins += 10
end)

local data = store:Get(player) -- nil until the player's data has loaded
```

From your own UI (LocalScript):

```lua
local remote = game.ReplicatedStorage:WaitForChild("DailyRewards")
local status = remote:InvokeServer("Status") -- { Ok, Claimable, Day, Streak, Rewards, NextIn }
local result = remote:InvokeServer("Claim")  -- { Ok, Day, Streak, Reward } or { Ok = false, Message }
```

## Turn on saving in Studio

1. **File > Publish to Roblox**.
2. **Game Settings > Security > Enable Studio Access to API Services**.

## Settings

`PlayerData.new({ ... })`

| Setting | Default | Meaning |
| --- | --- | --- |
| `StoreName` | required | DataStore name. Change it to start everyone fresh |
| `Template` | required | Default data for new players |
| `Leaderstats` | none | Number fields to show on the player list |
| `AutosaveSeconds` | 60 | How often to save |
| `Retries` | 4 | Attempts per DataStore call |

`DailyRewards.new({ ... })`

| Setting | Meaning |
| --- | --- |
| `Store` | A started PlayerData store |
| `Rewards` | List of reward tables, one per day |
| `Grant` | `function(player, reward, data)` that gives the reward |
| `HoldLastReward` | Keep paying the last reward after the track ends |
| `TestDayOffset` | Testing only. Keep `0` when you publish |

Your Template needs `LastClaimDay = 0` and `Streak = 0` for DailyRewards.

## Support

Use the support contact on the store page. Include any red errors from the Output window.

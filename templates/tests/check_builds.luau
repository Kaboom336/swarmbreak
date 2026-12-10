-- Checks the built files have the layout the docs promise: lune run tests/check_builds.luau <dist dir>
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local dist = process.args[1] or "dist"
local failed = 0
local function check(ok: boolean, what: string)
	print((if ok then "ok   " else "FAIL ") .. what)
	if not ok then
		failed += 1
	end
end
local function find(root: any, path: string): any
	local node = root
	for name in string.gmatch(path, "[^/]+") do
		node = node and node:FindFirstChild(name)
	end
	return node
end
local function noBannedCalls(root: any, label: string)
	for _, d in root:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			local src = d.Source
			-- Creator Store rules: no loadstring, no require(assetId), no getfenv/setfenv.
			local bad = string.find(src, "loadstring%s*%(")
				or string.find(src, "require%s*%(%s*%d")
				or string.find(src, "[gs]etfenv")
			check(not bad, label .. ": " .. d:GetFullName() .. " has no banned calls")
		end
	end
end

-- Wave Survival Starter Kit: model
local wm = roblox.deserializeModel(fs.readFile(dist .. "/WaveSurvivalKit.rbxm"))[1]
check(wm.ClassName == "Model" and wm.Name == "WaveSurvivalKit", "wave model root")
check(find(wm, "Installer") and find(wm, "Installer").ClassName == "Script", "wave model Installer is a Script")
for _, m in { "PlayerData", "WaveSystem", "Shop", "DailyRewards" } do
	local inst = find(wm, "ServerScriptService/WaveSurvivalKit/Modules/" .. m)
	check(inst and inst.ClassName == "ModuleScript", "wave model module " .. m)
end
for _, m in { "Config", "Game", "World" } do
	local inst = find(wm, "ServerScriptService/WaveSurvivalKit/" .. m)
	check(inst and inst.ClassName == "ModuleScript", "wave model " .. m)
end
local hud = find(wm, "StarterPlayerScripts/WaveKitHud")
check(hud and hud.ClassName == "LocalScript", "wave model HUD is a LocalScript")
local scripts = 0
for _, d in wm:GetDescendants() do
	if d.ClassName == "Script" then
		scripts += 1
	end
end
check(scripts == 1, "wave model has exactly one Script (the Installer), so nothing else runs in Workspace")
noBannedCalls(wm, "wave model")

-- Wave Survival Starter Kit: place
local place = roblox.deserializePlace(fs.readFile(dist .. "/WaveSurvivalKit.rbxl"))
local sss = place:GetService("ServerScriptService")
check(find(sss, "WaveSurvivalKit/Start") ~= nil, "wave place has Start script")
check(find(place:GetService("StarterPlayer"), "StarterPlayerScripts/WaveKitHud") ~= nil, "wave place has HUD")

-- Safe Player Data + Daily Rewards: model
local dm = roblox.deserializeModel(fs.readFile(dist .. "/SafeDataDailyRewards.rbxm"))[1]
check(dm.Name == "SafeDataDailyRewards", "data model root")
check(find(dm, "PlayerData").ClassName == "ModuleScript", "data model PlayerData")
check(find(dm, "DailyRewards").ClassName == "ModuleScript", "data model DailyRewards")
local ex = find(dm, "ExampleSetup")
check(ex and ex.ClassName == "Script" and ex.Disabled == true, "data model ExampleSetup ships disabled")
check(find(dm, "DailyButton").ClassName == "LocalScript", "data model DailyButton")
noBannedCalls(dm, "data model")

print(if failed == 0 then "All build checks passed" else failed .. " build checks failed")
if failed > 0 then
	process.exit(1)
end

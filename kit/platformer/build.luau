-- Builds the Platformer before/after demo: the official Platformer template + the kit.
--   lune run build.luau <template.rbxl> <out.rbxl>     (run from kit/platformer)
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Instance = roblox.Instance

local templatePath, outPath = process.args[1], process.args[2]
assert(templatePath and outPath, "usage: lune run build.luau <template.rbxl> <out.rbxl>")
local game = roblox.deserializePlace(fs.readFile(templatePath))

local function script(className: string, name: string, path: string, parent)
	local s = Instance.new(className)
	s.Name = name
	s.Source = fs.readFile(path)
	s.Parent = parent
	return s
end

local sss = game:GetService("ServerScriptService")
local kit = Instance.new("Folder")
kit.Name = "Kit"
kit.Parent = sss
for _, m in { "Monetization", "Onboarding", "Shop" } do
	script("ModuleScript", m, "../src/" .. m .. ".luau", kit)
end
local upgrade = Instance.new("Folder")
upgrade.Name = "MonetizationUpgrade"
upgrade.Parent = sss
script("Script", "PlatformerUpgrade", "server/PlatformerUpgrade.server.luau", upgrade)
script("ModuleScript", "Stands", "server/Stands.luau", upgrade)

local sps = game:GetService("StarterPlayer"):FindFirstChildOfClass("StarterPlayerScripts")
script("LocalScript", "MonetizationHud", "../demo/client/MonetizationHud.client.luau", sps)
script("LocalScript", "OnboardingClient", "../demo/client/OnboardingClient.client.luau", sps)
script("LocalScript", "BeforeShop", "client/BeforeShop.client.luau", sps)

game:GetService("Workspace"):SetAttribute("DemoMode", "After")
fs.writeFile(outPath, roblox.serializePlace(game))
print("Built " .. outPath)

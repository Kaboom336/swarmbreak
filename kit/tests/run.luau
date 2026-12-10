-- Test runner for the showcase kit (Lune, no Studio needed): lune run tests/run.luau
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local function loadModule(name: string)
	local path = "src/" .. name .. ".luau"
	local env = setmetatable({ warn = function() end }, { __index = _G })
	return luau.load(fs.readFile(path), { debugName = path, environment = env })()
end

local passed, failed = 0, 0
local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("FAIL", name, err)
	end
end
local function eq(a, b, msg)
	if a ~= b then
		error(string.format("%s: expected %s, got %s", msg or "", tostring(b), tostring(a)), 2)
	end
end

for _, spec in fs.readDir("tests") do
	if spec:match("%.spec%.luau$") then
		luau.load(fs.readFile("tests/" .. spec), {
			debugName = spec,
			environment = setmetatable(
				{ test = test, eq = eq, load = loadModule },
				{ __index = _G }
			),
		})()
	end
end
print(string.format("Tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end

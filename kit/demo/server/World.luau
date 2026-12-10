--!strict
-- Demo only: builds a small arena, spawn points and block enemies in code, so the kit runs
-- in an empty place with nothing to import. In a client's game you'd use their own map and models.
local ServerStorage = game:GetService("ServerStorage")

local World = {}

local function part(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

function World.buildArena(): (Folder, BasePart)
	local arena = Instance.new("Folder")
	arena.Name = "Arena"

	part({
		Name = "Floor",
		Size = Vector3.new(160, 2, 160),
		Position = Vector3.new(0, -1, 0),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(58, 62, 74),
		Parent = arena,
	})
	for i, offset in
		{
			Vector3.new(0, 0, 80),
			Vector3.new(0, 0, -80),
			Vector3.new(80, 0, 0),
			Vector3.new(-80, 0, 0),
		}
	do
		part({
			Name = "Wall" .. i,
			Size = if offset.X == 0 then Vector3.new(160, 12, 2) else Vector3.new(2, 12, 160),
			Position = offset + Vector3.new(0, 6, 0),
			Material = Enum.Material.Metal,
			Color = Color3.fromRGB(40, 44, 54),
			Parent = arena,
		})
	end
	-- A few pillars so the chase looks like real pathing around cover.
	for _, pos in
		{
			Vector3.new(25, 5, 25),
			Vector3.new(-25, 5, 25),
			Vector3.new(25, 5, -25),
			Vector3.new(-25, 5, -25),
		}
	do
		part({
			Size = Vector3.new(6, 10, 6),
			Position = pos,
			Material = Enum.Material.Concrete,
			Color = Color3.fromRGB(90, 96, 110),
			Parent = arena,
		})
	end

	local spawns = Instance.new("Folder")
	spawns.Name = "EnemySpawns"
	spawns.Parent = arena
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		part({
			Name = "Spawn" .. i,
			Size = Vector3.new(6, 0.4, 6),
			Position = Vector3.new(math.cos(angle) * 65, 0.2, math.sin(angle) * 65),
			Material = Enum.Material.Neon,
			Color = Color3.fromRGB(150, 70, 255),
			CanCollide = false,
			Parent = spawns,
		})
	end
	local bossSpawn = part({
		Name = "BossSpawn",
		Size = Vector3.new(12, 0.4, 12),
		Position = Vector3.new(0, 0.2, 60),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 60, 60),
		CanCollide = false,
		Parent = arena,
	})

	local playerSpawn = Instance.new("SpawnLocation")
	playerSpawn.Anchored = true
	playerSpawn.Size = Vector3.new(8, 1, 8)
	playerSpawn.Position = Vector3.new(0, 0.5, -10)
	playerSpawn.Parent = arena

	arena.Parent = workspace
	return spawns, bossSpawn
end

-- One block enemy: a body, a head and a Humanoid. scale makes bosses big.
local function enemy(
	name: string,
	color: Color3,
	health: number,
	speed: number,
	scale: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1.2) * scale
	root.Color = color
	root.Material = Enum.Material.SmoothPlastic
	root.Parent = model
	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.4, 1.2, 1.2) * scale
	head.Color = color:Lerp(Color3.new(1, 1, 1), 0.25)
	head.CFrame = root.CFrame * CFrame.new(0, 1.6 * scale, 0)
	head.Parent = model
	local eye = Instance.new("Part")
	eye.Name = "Eye"
	eye.Size = Vector3.new(0.9, 0.25, 0.1) * scale
	eye.Material = Enum.Material.Neon
	eye.Color = Color3.fromRGB(255, 170, 40)
	eye.CanCollide = false
	eye.CFrame = head.CFrame * CFrame.new(0, 0.1 * scale, -0.62 * scale)
	eye.Parent = model
	for _, p in { head, eye } do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = root
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 1.5 * scale
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.WalkSpeed = speed
	humanoid.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("TouchDamage", math.floor(8 * scale))
	return model
end

function World.buildEnemies(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Enemies"
	enemy("Walker", Color3.fromRGB(110, 120, 90), 60, 10, 1).Parent = folder
	enemy("Runner", Color3.fromRGB(60, 170, 170), 30, 20, 0.8).Parent = folder
	enemy("Tank", Color3.fromRGB(70, 140, 70), 180, 7, 1.4).Parent = folder
	enemy("Brute", Color3.fromRGB(150, 40, 40), 1200, 9, 3).Parent = folder
	enemy("Queen", Color3.fromRGB(140, 60, 200), 2000, 8, 3.4).Parent = folder
	folder.Parent = ServerStorage
	return folder
end

-- A shop stand on the map: a glowing pad, a spinning item, a price sign and a Buy prompt.
-- Paid items people can SEE sell better than items hidden behind a menu button.
function World.buildShopStand(
	name: string,
	title: string,
	price: string,
	color: Color3,
	position: Vector3
): (BasePart, ProximityPrompt)
	local stand = Instance.new("Model")
	stand.Name = "Stand_" .. name
	local pad = part({
		Name = "Pad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.6, 9, 9),
		CFrame = CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Neon,
		Color = color,
		Parent = stand,
	})
	local item = part({
		Name = "Item",
		Size = Vector3.new(1.6, 1.6, 1.6),
		Position = position + Vector3.new(0, 3.5, 0),
		Material = Enum.Material.Neon,
		Color = color,
		CanCollide = false,
		Parent = stand,
	})
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.new(0, 220, 0, 70)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 80
	billboard.Parent = item
	for i, text in { title, price } do
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(1, 0, 0.5, 0)
		l.Position = UDim2.new(0, 0, (i - 1) * 0.5, 0)
		l.Font = Enum.Font.GothamBlack
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = if i == 1 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 210, 70)
		l.TextStrokeTransparency = 0.3
		l.Parent = billboard
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Buy " .. title
	prompt.ObjectText = price
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	stand.Parent = workspace
	-- Spin the item so the eye catches it.
	task.spawn(function()
		local base = item.Position
		local t = 0
		while item.Parent do
			t += task.wait()
			item.CFrame = CFrame.new(base + Vector3.new(0, math.sin(t * 2) * 0.4, 0))
				* CFrame.Angles(t, t * 1.3, 0)
		end
	end)
	return pad, prompt
end

return World

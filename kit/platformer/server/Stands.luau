--!strict
-- Shop stands on the map: a glowing pad, a spinning item, a price sign and a Buy prompt.
local Stands = {}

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

-- A shop stand on the map: a glowing pad, a spinning item, a price sign and a Buy prompt.
-- Paid items people can SEE sell better than items hidden behind a menu button.
function Stands.build(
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

return Stands

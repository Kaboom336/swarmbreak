--!strict
--[[
	Onboarding: a show-don't-tell first 90 seconds.

	What it does
	  - Walks a new player through a short list of steps. Each step has a few words of text
	    and, optionally, a target in the world; the client draws a glowing beam to it.
	  - A step finishes when the player walks up to its target (Radius), or when your code
	    calls onboarding:Complete(player, "StepId") (first kill, first purchase, ...).
	  - Logs every step to Roblox's onboarding funnel, so Creator Dashboard > Analytics >
	    Funnels shows exactly where new players drop off.
	  - Saves "done" in player data, so returning players never see it again.
	  - autoEquip(player, "Sword"): put the first tool in their hand on spawn. One less click.

	Setup (server Script):
		local onboarding = Onboarding.new({
			Store = store,                     -- anything with Update(player, fn(data))
			Steps = {
				{ Id = "Kill", Text = "Shoot an enemy!" },
				{ Id = "Shop", Text = "Check out the Speed Coil", Target = workspace.ShopPad, Radius = 10 },
			},
		})
		onboarding:Start()
		-- later, from your own code:
		onboarding:Complete(player, "Kill")

	Client: add OnboardingClient.client.luau (in kit/demo/client) to StarterPlayerScripts.
	It reads the player's attributes OnboardingText and the ObjectValue OnboardingTarget.

	Your Template needs: OnboardingDone = false.
]]

local Onboarding = {}
Onboarding.__index = Onboarding

export type Step = {
	Id: string,
	Text: string,
	Target: Instance?, -- a BasePart or Model to point at
	Radius: number?, -- finish when the player is this close to Target
}

export type Options = {
	Store: any,
	Steps: { Step },
	OnFinished: ((Player) -> ())?,
	LogFunnel: boolean?, -- default true

	-- For tests only.
	Apply: ((Player, Step?) -> ())?,
}

function Onboarding.new(options: Options)
	return setmetatable({ _options = options, _step = {} :: { [Player]: number } }, Onboarding)
end

-- Index of a step id, or nil. Pure.
function Onboarding.indexOf(steps: { Step }, id: string): number?
	for i, step in steps do
		if step.Id == id then
			return i
		end
	end
	return nil
end

-- Current step for a player, or nil when done / not started.
function Onboarding.Current(self: any, player: Player): Step?
	local i = self._step[player]
	return if i then self._options.Steps[i] else nil
end

function Onboarding._apply(self: any, player: Player, step: Step?)
	if self._options.Apply then
		self._options.Apply(player, step)
		return
	end
	player:SetAttribute("OnboardingText", if step then step.Text else nil)
	local target = player:FindFirstChild("OnboardingTarget") :: ObjectValue?
	if not target then
		local value = Instance.new("ObjectValue")
		value.Name = "OnboardingTarget"
		value.Parent = player
		target = value
	end
	(target :: ObjectValue).Value = if step then step.Target else nil
end

function Onboarding._log(self: any, player: Player, index: number)
	if self._options.LogFunnel == false or self._options.Apply then
		return
	end
	local step = self._options.Steps[index]
	pcall(function()
		game:GetService("AnalyticsService")
			:LogOnboardingFunnelStepEvent(player, index, if step then step.Id else "Finished")
	end)
end

-- Begin the steps for a player (skipped if their data says they've finished).
function Onboarding.Begin(self: any, player: Player)
	local done = false
	local loaded = self._options.Store:Update(player, function(data)
		done = data.OnboardingDone == true
	end)
	if not loaded or done then
		return
	end
	self._step[player] = 1
	self:_log(player, 1)
	self:_apply(player, self._options.Steps[1])
end

-- Finish a step. Steps can only be finished in order; finishing a later step skips ahead.
function Onboarding.Complete(self: any, player: Player, id: string)
	local current = self._step[player]
	local index = Onboarding.indexOf(self._options.Steps, id)
	if not current or not index or index < current then
		return
	end
	local nextIndex = index + 1
	if nextIndex > #self._options.Steps then
		self._step[player] = nil
		self._options.Store:Update(player, function(data)
			data.OnboardingDone = true
		end)
		self:_log(player, nextIndex)
		self:_apply(player, nil)
		if self._options.OnFinished then
			self._options.OnFinished(player)
		end
		return
	end
	self._step[player] = nextIndex
	self:_log(player, nextIndex)
	self:_apply(player, self._options.Steps[nextIndex])
end

-- Put a tool from the player's Backpack straight into their hand.
function Onboarding.autoEquip(player: Player, toolName: string)
	local char = player.Character or player.CharacterAdded:Wait()
	local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
	local backpack = player:WaitForChild("Backpack", 5)
	local tool = backpack and backpack:WaitForChild(toolName, 5)
	if hum and tool and tool:IsA("Tool") then
		hum:EquipTool(tool)
	end
end

-- Hook up joins and distance checks. Call once, after your data module has started.
function Onboarding.Start(self: any)
	local Players = game:GetService("Players")

	local function onJoin(player: Player)
		-- Wait for data to load (Update returns false until then), max ~10 seconds.
		for _ = 1, 40 do
			if self._options.Store:Update(player, function() end) then
				break
			end
			task.wait(0.25)
		end
		if player.Parent then
			self:Begin(player)
		end
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		task.spawn(onJoin, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		self._step[player] = nil
	end)

	-- Walk-up steps: check distance a few times a second.
	task.spawn(function()
		while true do
			task.wait(0.25)
			for player, i in self._step do
				local step = self._options.Steps[i]
				local target = step and step.Target
				local root = player.Character
					and player.Character:FindFirstChild("HumanoidRootPart")
				if target and step.Radius and root and root:IsA("BasePart") then
					local pos = if target:IsA("BasePart")
						then target.Position
						elseif target:IsA("Model") then target:GetPivot().Position
						else nil
					if pos and (root.Position - pos).Magnitude <= step.Radius then
						self:Complete(player, step.Id)
					end
				end
			end
		end
	end)
end

return Onboarding

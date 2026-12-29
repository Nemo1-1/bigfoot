--!strict
-- Heavy Bigfoot footsteps, heard by every player (3D sounds at the feet).
-- Each client watches every Bigfoot's animation tracks (they replicate from the owner) and
-- plays a step when a foot touches down: walk cycles plant a foot at 0% and 50% of the cycle,
-- turn-in-place steps land at 50% and 93% of the turn.
-- A step is layered from short one-shots whose hit comes in the first ~0.03 s (measured with
-- AudioAnalyzer), so the sound lands right on the foot contact:
--   * dirt step - always (one of three takes, picked at random so steps don't repeat),
--   * grass step - on top when the foot is on grassy ground,
--   * a faint low thump underneath for weight.
-- Pitches are lowered a little for a big, heavy creature.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Pose = require(script.Parent.Parent.BigfootPose)

local DIRT_IDS = { -- Dirt_step_05 / _06 / _08
	"rbxassetid://83249973538428",
	"rbxassetid://134689890007261",
	"rbxassetid://76283126098927",
}
local GRASS_ID = "rbxassetid://114178506366446" -- grass_01
local THUMP_ID = "rbxassetid://9113524242" -- Body Impact 3 (Pro Sound Effects)

local DIRT_VOLUME, DIRT_PITCH = 0.22, 0.8
local GRASS_VOLUME, GRASS_PITCH = 0.9, 0.85 -- this take is recorded quietly
local THUMP_VOLUME, THUMP_PITCH = 0.1, 0.9
local LAYER_LENGTH = 0.35 -- seconds of each layer to keep before fading the tail out
local PITCH_JITTER = 0.04
local HEAR_MIN, HEAR_MAX = 10, 110 -- studs: full volume within MIN, silent beyond MAX
local MIN_WALK_WEIGHT = 0.3 -- walk tracks must carry this much weight to make steps

-- Surfaces that get the grass layer on top of the dirt step (forest ground has undergrowth too).
local GRASSY: { [Enum.Material]: boolean } = {
	[Enum.Material.Grass] = true,
	[Enum.Material.LeafyGrass] = true,
	[Enum.Material.Ground] = true,
	[Enum.Material.Mud] = true,
}

-- Animation name -> foot contacts as a fraction of the track length, and which foot lands.
local CONTACTS: { [string]: { { at: number, foot: string } } } = {
	Bigfoot_WalkForward = { { at = 0, foot = "RightFoot" }, { at = 0.5, foot = "LeftFoot" } },
	Bigfoot_WalkBackward = { { at = 0, foot = "RightFoot" }, { at = 0.5, foot = "LeftFoot" } },
	Bigfoot_WalkLeft = { { at = 0, foot = "RightFoot" }, { at = 0.5, foot = "LeftFoot" } },
	Bigfoot_WalkRight = { { at = 0, foot = "RightFoot" }, { at = 0.5, foot = "LeftFoot" } },
	-- Crouch walks: the original sneak clips (contacts measured by anim/sneak_export.py).
	Bigfoot_CrouchForward = { { at = 0.35, foot = "RightFoot" }, { at = 0.74, foot = "LeftFoot" } },
	Bigfoot_CrouchBackward = { { at = 0.13, foot = "LeftFoot" }, { at = 0.7, foot = "RightFoot" } },
	Bigfoot_CrouchLeft = { { at = 0.65, foot = "RightFoot" }, { at = 0.78, foot = "LeftFoot" } },
	Bigfoot_CrouchRight = { { at = 0.48, foot = "RightFoot" }, { at = 0.87, foot = "LeftFoot" } },
	Bigfoot_TurnLeft = { { at = 0.5, foot = "LeftFoot" }, { at = 0.93, foot = "RightFoot" } },
	Bigfoot_TurnRight = { { at = 0.5, foot = "RightFoot" }, { at = 0.93, foot = "LeftFoot" } },
}
local WALKS = {
	Bigfoot_WalkForward = true,
	Bigfoot_WalkBackward = true,
	Bigfoot_WalkLeft = true,
	Bigfoot_WalkRight = true,
	Bigfoot_CrouchForward = true,
	Bigfoot_CrouchBackward = true,
	Bigfoot_CrouchLeft = true,
	Bigfoot_CrouchRight = true,
}

type Watched = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	animator: Animator,
	byId: { [string]: string }, -- AnimationId -> animation name
	feet: { [string]: Attachment },
	lastPhase: { [AnimationTrack]: number },
	pose: Pose.Rig,
}

local BigfootFootstepController = {}

local watched: { [Model]: Watched } = {}
local random = Random.new()

local function crossed(last: number, now: number, at: number): boolean
	if now >= last then
		return last < at and now >= at
	end
	-- wrapped around the end of a looped track
	return last < at or now >= at
end

local function playLayer(parent: Instance, id: string, volume: number, pitch: number)
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = pitch * (1 + random:NextNumber(-PITCH_JITTER, PITCH_JITTER))
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = HEAR_MIN
	sound.RollOffMaxDistance = HEAR_MAX
	sound.Parent = parent
	sound:Play()
	-- Keep only the hit: fade the tail quickly so steps don't smear into each other.
	task.delay(LAYER_LENGTH, function()
		for _ = 1, 8 do
			sound.Volume *= 0.55
			task.wait(0.025)
		end
		sound:Destroy()
	end)
end

local function step(w: Watched, foot: string)
	local attachment = w.feet[foot]
	local bone = w.pose.bones[foot]
	if bone and bone:IsA("Bone") then
		attachment.WorldPosition = bone.TransformedWorldCFrame.Position
	end
	local run = w.pose.run
	playLayer(
		attachment,
		DIRT_IDS[random:NextInteger(1, #DIRT_IDS)],
		DIRT_VOLUME * (1 + 0.3 * run),
		DIRT_PITCH - 0.08 * run
	)
	if GRASSY[w.humanoid.FloorMaterial] then
		playLayer(attachment, GRASS_ID, GRASS_VOLUME, GRASS_PITCH)
	end
	playLayer(attachment, THUMP_ID, THUMP_VOLUME * (1 + 1.1 * run), THUMP_PITCH - 0.12 * run)
end

local function nameOf(w: Watched, track: AnimationTrack): string?
	local animation = track.Animation
	if animation and w.byId[animation.AnimationId] then
		return w.byId[animation.AnimationId]
	end
	-- Studio fallback: unpublished animations are loaded under their own names.
	return if CONTACTS[track.Name] then track.Name else nil
end

local function update(w: Watched, dt: number)
	local tracks = w.animator:GetPlayingAnimationTracks()
	-- Walk tracks run in sync while blending, so take steps from the heaviest one only;
	-- otherwise a diagonal walk would play every step twice.
	local walkWeight, leadWalk = 0, nil :: AnimationTrack?
	for _, track in tracks do
		local name = nameOf(w, track)
		if name and WALKS[name] then
			walkWeight += track.WeightCurrent
			if not leadWalk or track.WeightCurrent > leadWalk.WeightCurrent then
				leadWalk = track
			end
		end
	end
	Pose.step(w.pose, w.character, w.root, leadWalk, dt)
	local seen: { [AnimationTrack]: boolean } = {}
	for _, track in tracks do
		local name = nameOf(w, track)
		local contacts = name and CONTACTS[name]
		if contacts and track.Length > 0 then
			seen[track] = true
			local phase = track.TimePosition / track.Length
			local last = w.lastPhase[track]
			w.lastPhase[track] = phase
			local audible = if WALKS[name :: string]
				then walkWeight >= MIN_WALK_WEIGHT and track == leadWalk
				else track.WeightCurrent >= 0.5
			if
				last
				and audible
				and not w.root.Anchored
				and w.humanoid.FloorMaterial ~= Enum.Material.Air
			then
				for _, contact in contacts do
					if crossed(last, phase, contact.at) then
						step(w, contact.foot)
					end
				end
			end
		end
	end
	for track in w.lastPhase do
		if not seen[track] then
			w.lastPhase[track] = nil
		end
	end
end

local function watch(character: Model)
	if watched[character] or character:GetAttribute("Role") ~= "Bigfoot" then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local animator = humanoid and humanoid:WaitForChild("Animator", 10) :: Animator?
	if not (humanoid and root and animator) then
		return
	end
	local byId: { [string]: string } = {}
	local saves = character:FindFirstChild("AnimSaves")
	if saves then
		for _, sequence in saves:GetChildren() do
			local id = sequence:GetAttribute("AnimationId")
			if typeof(id) == "string" then
				byId[id] = sequence.Name
			end
		end
	end
	local feet: { [string]: Attachment } = {}
	local impact = Instance.new("Attachment")
	impact.Name = "Strike"
	impact.Parent = root
	for _, name in { "DashHitAt", "GrabHitAt" } do
		character:GetAttributeChangedSignal(name):Connect(function()
			local grabbing = name == "GrabHitAt"
			impact.Position = if grabbing then Vector3.new(1.55, -4, -3) else Vector3.new(0, 0, -3)
			playLayer(impact, THUMP_ID, 0.6, if grabbing then 0.68 else 0.86)
			if grabbing then
				playLayer(impact, DIRT_IDS[random:NextInteger(1, #DIRT_IDS)], 0.32, 0.66)
			end
		end)
	end
	for _, foot in { "LeftFoot", "RightFoot" } do
		local attachment = Instance.new("Attachment")
		attachment.Name = foot .. "Step"
		attachment.Parent = root
		feet[foot] = attachment
	end
	watched[character] = {
		character = character,
		humanoid = humanoid,
		root = root,
		animator = animator,
		byId = byId,
		feet = feet,
		lastPhase = {},
		pose = Pose.new(root),
	}
	character.AncestryChanged:Connect(function(_, parent)
		if not parent then
			watched[character] = nil
		end
	end)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		task.defer(watch, character)
	end)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end

function BigfootFootstepController.start()
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	RunService.PreAnimation:Connect(function()
		for _, w in watched do
			Pose.reset(w.pose)
		end
	end)
	RunService.PreSimulation:Connect(function(dt)
		for _, w in watched do
			if w.humanoid.Health > 0 then
				update(w, dt)
			end
		end
	end)
end

return BigfootFootstepController

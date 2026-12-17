-- The player slaps the sleeping chef awake (GDD 10 chef wake-up): a procedural R15 animation, bends over and
-- slaps twice (forehand, backhand). It overrides the joints' Transform (Motor6D or AnimationConstraint) after the
-- Animator each frame, blended in and out over the running animation, so no animation asset is needed. Every
-- client plays it on the waker's character (ChefWoke), the hits come at Config.Chefs.SlapHits.
-- Studio only: workspace attribute "SlapSpeed" (e.g. 0.2) plays it in slow motion, "SlapFreeze" (seconds) holds
-- that moment of it, for posing.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local HITS = Config.Chefs.SlapHits
local BLEND_IN = 0.16
local HOLD_UNTIL = 0.74 -- then it straightens up
local BLEND_OUT = 0.3
local DURATION = HOLD_UNTIL + BLEND_OUT

local rad = math.rad
local function angles(x: number, y: number, z: number): CFrame
	return CFrame.Angles(rad(x), rad(y), rad(z))
end

-- bent over, knees bent, the left hand on the knee
local LEAN = {
	Root = CFrame.new(0, -0.6, 0) * angles(-28, 0, 0),
	Waist = angles(-45, 0, 0),
	LeftHip = angles(40, 0, 0),
	RightHip = angles(40, 0, 0),
	LeftKnee = angles(-45, 0, 0),
	RightKnee = angles(-45, 0, 0),
	LeftShoulder = angles(40, 0, -10),
	LeftElbow = angles(30, 0, 0),
	Neck = angles(10, 0, 0),
}

-- the slapping arm, keyframes (seconds, shoulder, elbow): the hand passes the chef's head (in front of the
-- player, low) at the hits, HITS[1] forehand from the right, HITS[2] backhand from the left
local function arm(shoulder: CFrame, elbow: CFrame)
	return { shoulder = shoulder, elbow = elbow }
end
local REST = arm(CFrame.identity, CFrame.identity)
local WINDUP = arm(angles(-100, 0, 40), angles(40, 0, 0)) -- raised high on the right
local HIT = arm(angles(80, 0, -35), angles(5, 0, 0))
local FOLLOW_LEFT = arm(angles(80, 0, -80), angles(30, 0, 0))
local BACK_WINDUP = arm(angles(-100, 0, -45), angles(70, 0, 0)) -- up across the chest, left
local FOLLOW_RIGHT = arm(angles(75, 0, 30), angles(15, 0, 0))
local ARM_KEYS = {
	{ t = 0, pose = REST },
	{ t = HITS[1] - 0.1, pose = WINDUP },
	{ t = HITS[1], pose = HIT, hit = true },
	{ t = HITS[1] + 0.08, pose = FOLLOW_LEFT },
	{ t = HITS[2] - 0.07, pose = BACK_WINDUP },
	{ t = HITS[2], pose = HIT, hit = true },
	{ t = HITS[2] + 0.1, pose = FOLLOW_RIGHT },
	{ t = HOLD_UNTIL, pose = FOLLOW_RIGHT },
}

type Joint = Motor6D | AnimationConstraint

local Slap = {}

local active: { [Model]: () -> () } = {} -- character → stop

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function studioNumber(name: string): number?
	if not RunService:IsStudio() then
		return nil
	end
	local value = workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else nil
end

local function findJoints(character: Model): { [string]: Joint }
	local joints = {}
	for _, joint in character:GetDescendants() do
		if (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) and not joints[joint.Name] then
			joints[joint.Name] = joint :: any
		end
	end
	return joints
end

local function armPose(t: number): (CFrame, CFrame)
	for i = 1, #ARM_KEYS - 1 do
		local a, b = ARM_KEYS[i], ARM_KEYS[i + 1]
		if t <= b.t then
			-- the swings into a hit are fast and end hard (ease in), the rest is smooth
			local x = math.clamp((t - a.t) / (b.t - a.t), 0, 1)
			local alpha = if b.hit then x * x else smooth(x)
			return a.pose.shoulder:Lerp(b.pose.shoulder, alpha), a.pose.elbow:Lerp(b.pose.elbow, alpha)
		end
	end
	local last = ARM_KEYS[#ARM_KEYS].pose
	return last.shoulder, last.elbow
end

-- Plays the slap on a character. onHit(i) is called at each hit. Returns the length in seconds.
function Slap.play(character: Model, onHit: ((index: number) -> ())?): number
	local previous = active[character]
	if previous then
		previous()
	end
	local joints = findJoints(character)
	if not joints.RightShoulder or not joints.Waist then
		-- not R15: no animation, just the hits
		for i, at in HITS do
			task.delay(at, function()
				if onHit then
					onHit(i)
				end
			end)
		end
		return DURATION
	end

	local t = 0
	local nextHit = 1
	local connection: RBXScriptConnection
	local function stop()
		connection:Disconnect()
		if active[character] == stop then
			active[character] = nil
		end
	end
	active[character] = stop

	-- PreSimulation runs after the Animator has written this frame's Transforms
	connection = RunService.PreSimulation:Connect(function(dt)
		if not character.Parent then
			stop()
			return
		end
		local freeze = studioNumber("SlapFreeze")
		t = if freeze then freeze else t + dt * (studioNumber("SlapSpeed") or 1)
		while nextHit <= #HITS and t >= HITS[nextHit] do
			if onHit then
				task.spawn(onHit, nextHit)
			end
			nextHit += 1
		end
		if t >= DURATION then
			stop()
			return
		end

		local weight = smooth(t / BLEND_IN) * (1 - smooth((t - HOLD_UNTIL) / BLEND_OUT))
		local shoulder, elbow = armPose(t)
		local function apply(name: string, pose: CFrame)
			local joint = joints[name]
			if joint then
				joint.Transform = joint.Transform:Lerp(pose, weight)
			end
		end
		for name, pose in LEAN do
			apply(name, pose)
		end
		apply("RightShoulder", shoulder)
		apply("RightElbow", elbow)
	end)
	return DURATION / (studioNumber("SlapSpeed") or 1)
end

Slap.Duration = DURATION

return Slap

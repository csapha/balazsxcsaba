-- Shared UI sounds (taken from the Snowboard game's Audio module; no music here yet, GDD 11).
local SoundService = game:GetService("SoundService")

local Audio = {}

type Entry = { id: number | string, volume: number, pitch: number?, speed: number? }

-- Only the shared UI feedback lives here (every button clicks the same, every window opens the same).
-- Every moment of the game (merge, reveals, mini games, rewards...) has its OWN sound in WorldSfx.Slots,
-- none of them is heard anywhere else.
local SOUNDS: { [string]: Entry } = {
	Click = { id = 15675059323, volume = 0.5, pitch = 0.04 },
	Hover = { id = 15675032796, volume = 0.18, pitch = 0.06 },
	Open = { id = 15675037413, volume = 0.4 },
	Close = { id = 15675028888, volume = 0.3 },
	Error = { id = 15675075163, volume = 0.4 },
	Coins = { id = 1210852193, volume = 0.4 }, -- money flies into the counter (the original money sound)
}

local folder = Instance.new("Folder")
folder.Name = "UiSounds"
folder.Parent = SoundService

-- One SoundGroup per volume slider (UI/SettingsWindow, Shared/Settings).
local GROUPS = {
	Effects = "sfx", -- every one-shot sound: UI (this module) and WorldSfx.play / play2D
	Ambience = "sfxAmbience", -- loops: sizzle, snore (WorldSfx.loop)
}
local groups: { [string]: SoundGroup } = {}
for name in GROUPS do
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Parent = SoundService
	groups[name] = g
end
local group = groups.Effects

local templates: { [string]: Sound } = {}
for name, entry in SOUNDS do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = if type(entry.id) == "string" then entry.id else "rbxassetid://" .. entry.id
	sound.Volume = entry.volume
	sound.SoundGroup = group
	sound.Parent = folder
	templates[name] = sound
end

local random = Random.new()
local lastPlayed: { [string]: number } = {}
local MIN_GAP = 0.04

-- The SoundGroup of a volume slider: "Effects" | "Ambience".
function Audio.group(name: string): SoundGroup
	return groups[name] or groups.Effects
end

-- All volumes from the settings (0..1 each, UI/SettingsWindow).
function Audio.applySettings(settings: { [string]: any })
	for name, key in GROUPS do
		groups[name].Volume = math.clamp(settings[key] or 1, 0, 1)
	end
end

-- the ids in use (WorldSfx checks that none of its sounds repeats one)
function Audio.ids(): { [number]: string }
	local ids = {}
	for name, entry in SOUNDS do
		if type(entry.id) == "number" then
			ids[entry.id] = name
		end
	end
	return ids
end

function Audio.play(name: string, speed: number?)
	local template = templates[name]
	local now = os.clock()
	if not template or now - (lastPlayed[name] or 0) < MIN_GAP then
		return
	end
	lastPlayed[name] = now
	local entry = SOUNDS[name]
	local jitter = entry.pitch or 0
	local sound = template:Clone()
	sound.PlaybackSpeed = (speed or entry.speed or 1) + random:NextNumber(-jitter, jitter)
	sound.Parent = folder
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

return Audio

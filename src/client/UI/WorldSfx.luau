-- World sounds (GDD 11.1): 3D sounds that come from a place in the world (an oven, the counter, a chef), so they fade
-- with distance and pan left / right. They go through Audio's SoundGroups, so the Settings sliders cover them:
-- one-shots → "Effects" (Sound Effects slider), loops → "Ambience" (Ambience slider).
--
-- Every slot has a few Creator Store candidates (the first one is used). In Studio the SFX TEST panel
-- (SfxTestController) flips through them to listen; the choice is printed to the output, then put first here.
--
--   WorldSfx.play(slot, where, speed?)   one shot at a part / an attachment / a position
--   WorldSfx.loop(slot, parent)          a looping Sound (returns it; the caller sets Volume and destroys it)
--   WorldSfx.babble(where, mood?)        gibberish: 3-5 short blips at random pitches, like a voice
--   WorldSfx.play2D(slot, speed?)        a flat sound (reveals, fanfares): heard the same everywhere
--   WorldSfx.arpeggio(slot, level, big?) a rising three-note chime, higher for a higher level (merge)
local SoundService = game:GetService("SoundService")

local WorldSfx = {}

export type Candidate = { id: number, name: string, volume: number, speed: number? }
type Slot = {
	candidates: { Candidate },
	pitch: number?, -- random ± on every play
	minDistance: number?, -- full volume closer than this (studs)
	maxDistance: number?, -- silent further than this
	gap: number?, -- at least this many seconds between two plays of the slot
	voices: number?, -- at most this many of the slot sounding at once
	flat: boolean?, -- a 2D sound (UI, reveals): no position, the same volume everywhere (WorldSfx.play2D)
}

-- stylua: ignore
WorldSfx.Slots = {
	-- the oil in the ovens: one quiet loop per plot (WorldSoundController)
	Sizzle = { minDistance = 10, maxDistance = 70, candidates = {
		{ id = 9112875878, name = "PSE Splatty Rain (porch drizzle, CU splashes)", volume = 0.3, speed = 1.25 },
		{ id = 114525456512961, name = "sizzling pan", volume = 0.35 },
		{ id = 93132518920784, name = "Frying Halloumi Cheese", volume = 0.35 },
		{ id = 85228748948024, name = "AcidRain-Sizzle", volume = 0.3 },
	} },
	-- a schnitzel done (the oven's squash-pop)
	Crunch = { pitch = 0.08, minDistance = 6, maxDistance = 45, gap = 0.12, voices = 4, candidates = {
		{ id = 9113660664, name = "PSE Cactus Crunches", volume = 0.4 },
		{ id = 85966377291898, name = "crunch", volume = 0.35 },
		{ id = 99444504938110, name = "eating_sound1", volume = 0.35 },
		{ id = 9117409740, name = "PSE Crunchy Cellophane (crushed almonds)", volume = 0.3 },
	} },
	-- schnitzel handed in at the counter / sold to a guest
	Register = { pitch = 0.04, minDistance = 8, maxDistance = 60, gap = 0.25, candidates = {
		{ id = 9113728049, name = "PSE Cash Register 2 (drawer)", volume = 0.5 },
		{ id = 101396758527961, name = "Cash Register Cha Ching (HD)", volume = 0.45 },
		{ id = 91609406292294, name = "retro cash register ka-ching", volume = 0.45 },
		{ id = 134810204798705, name = "Cash Register", volume = 0.45 },
	} },
	-- a sleeping chef (looped while asleep)
	Snore = { minDistance = 6, maxDistance = 40, candidates = {
		{ id = 9113862562, name = "PSE Comic Snoring Male 1", volume = 0.45 },
		{ id = 9113862741, name = "PSE Comic Snoring Male 4", volume = 0.45 },
		{ id = 72969831580223, name = "Cartoon snoring", volume = 0.45 },
		{ id = 9113861981, name = "PSE Comic Snoring Female 6", volume = 0.45 },
	} },
	-- the wake-up slap that does it (on top of the existing Impact)
	Bonk = { pitch = 0.05, minDistance = 8, maxDistance = 60, candidates = {
		{ id = 132937320140224, name = "cartoon-bonk", volume = 0.6 },
		{ id = 3765689841, name = "Cartoon Bonk", volume = 0.6 },
		{ id = 9119982876, name = "PSE Temple Block (wooden ping)", volume = 0.7 },
		{ id = 9120892416, name = "PSE Wood Hits Wood (lodge pole)", volume = 0.7 },
	} },
	-- the chef right after waking up
	Huh = { pitch = 0.06, minDistance = 8, maxDistance = 50, candidates = {
		{ id = 117050163238484, name = "Huh", volume = 0.5 },
		{ id = 9118864904, name = "PSE Seahorse Whine 12 (short yelps)", volume = 0.4 },
	} },
	-- stepping on a pad of your plot (Buy, Merge, Collector, counter)
	Step = { pitch = 0.05, minDistance = 6, maxDistance = 30, gap = 0.1, candidates = {
		{ id = 128012336339494, name = "ContactClick", volume = 0.5 },
		{ id = 102332462894815, name = "Click", volume = 0.5 },
		{ id = 9120914426, name = "PSE Wood Impacts (2x4 planks)", volume = 0.45 },
		{ id = 130553659280040, name = "toggle button off", volume = 0.5 },
	} },
	-- one syllable of the guests' gibberish (babble plays it 3-5 times at random pitches)
	Blip = { minDistance = 6, maxDistance = 40, candidates = {
		{ id = 401086498, name = "GuiClick", volume = 0.45 },
		{ id = 9118865866, name = "PSE Seahorse Whine 6 (gobbling)", volume = 0.25, speed = 1.6 },
	} },

	-- Every sound below is heard in ONE place only: no two slots (and no Audio UI sound) share an id.
	-- WorldSfx checks this in Studio at start and warns about a duplicate.

	-- GDD 11.1 merge: "whoosh" as the oven pops out → the slam → the mallet "THUD" → a level-up arpeggio (MergeNote)
	MergeWhoosh = { flat = true, pitch = 0.05, gap = 0.1, candidates = {
		{ id = 15674975792, name = "the old Whoosh", volume = 0.5 },
		{ id = 122522591098602, name = "Whosh 1", volume = 0.5 },
	} },
	MergeSlam = { flat = true, pitch = 0.05, gap = 0.1, candidates = {
		{ id = 9116416708, name = "the old Swoosh (slowed)", volume = 0.55, speed = 0.8 },
		{ id = 134771142550830, name = "TrialSwing4 (CC0 swish)", volume = 0.5 },
		{ id = 100127162594668, name = "dash forward and slam down", volume = 0.5 },
	} },
	MergeThud = { pitch = 0.05, minDistance = 10, maxDistance = 70, gap = 0.08, candidates = {
		{ id = 9113526471, name = "PSE Body Impact 10 (whompy, slappy)", volume = 0.8 },
		{ id = 108651576485023, name = "HugeHit", volume = 0.6 },
		{ id = 9114810557, name = "PSE Hobby Horse 1 (hard wood drop)", volume = 0.7 },
	} },
	-- one note, played three times at rising pitches (the arpeggio); the level moves it up a semitone each
	MergeNote = { flat = true, gap = 0, candidates = {
		{ id = 17669541424, name = "mixkit game magic hint", volume = 0.4 },
		{ id = 1301186018, name = "Checkpoint", volume = 0.4 },
		{ id = 85136174740939, name = "bells", volume = 0.35 },
	} },
	-- the "NEW OVEN DISCOVERED!" banner
	OvenDiscover = { flat = true, gap = 0.3, candidates = {
		{ id = 1842130722, name = "APM Strike Up the Band (the old Discover)", volume = 0.5 },
		{ id = 1841439465, name = "APM Dance It Like Dali (sting b)", volume = 0.5 },
		{ id = 9039636406, name = "APM Can You Feel the Love? (sting b)", volume = 0.5 },
	} },
	-- a bought oven lands on its slot
	OvenLand = { pitch = 0.06, minDistance = 10, maxDistance = 70, gap = 0.05, voices = 3, candidates = {
		{ id = 9125484526, name = "the old Impact", volume = 0.8 },
		{ id = 9113770042, name = "PSE Chair Drop 4 (solid wood)", volume = 0.7 },
		{ id = 9114810704, name = "PSE Hobby Horse 3 (hard wood drop)", volume = 0.7 },
	} },
	-- rare schnitzels (your own plot): more epic with the rarity
	RareSilver = { flat = true, pitch = 0.03, gap = 0.3, candidates = {
		{ id = 3199238931, name = "Pick up gem", volume = 0.45 },
		{ id = 135385970610304, name = "Twinkle08", volume = 0.45 },
	} },
	RareGold = { flat = true, gap = 0.3, candidates = {
		{ id = 72113358333237, name = "W18 Level Up Fanfare", volume = 0.5 },
		{ id = 990817803, name = "Level up", volume = 0.5 },
	} },
	RareDiamond = { flat = true, gap = 0.3, candidates = {
		{ id = 9116395089, name = "the old Chime", volume = 0.6 },
		{ id = 124113820339492, name = "INSTRUMENT Wind Chime", volume = 0.5 },
	} },
	RareNagyi = { flat = true, gap = 0.5, candidates = {
		{ id = 1841800152, name = "APM Hot Trot (sting b)", volume = 0.6 },
		{ id = 4757565956, name = "TaDa", volume = 0.6 },
		{ id = 113873042296189, name = "APM Feel Like That (stinger)", volume = 0.55 },
	} },
	-- a guest pays and leaves happy (your own guests only): the old money ding
	SaleDing = { flat = true, pitch = 0.1, gap = 0.08, candidates = {
		{ id = 9126073001, name = "the old Ding", volume = 0.45 },
	} },
	-- "COLLECT!" in the offline earnings window
	OfflineCollect = { flat = true, candidates = {
		{ id = 125620971196322, name = "slot machine win", volume = 0.5 },
		{ id = 119620526223720, name = "Explosion Prize", volume = 0.5 },
		{ id = 72777587539927, name = "Egyptian Prize", volume = 0.5 },
	} },
	-- a random event starts (the banner) / its reward billboard
	EventBell = { flat = true, gap = 0.5, candidates = {
		{ id = 2305346708, name = "Door open bell", volume = 0.55 },
		{ id = 138055982608959, name = "bell1", volume = 0.55 },
		{ id = 15675043410, name = "the old Stinger", volume = 0.6 },
		{ id = 9116650718, name = "PSE Metal Hits 8", volume = 0.5 },
	} },
	EventReward = { flat = true, gap = 0.3, candidates = {
		{ id = 9113849583, name = "PSE Coin Throws (multiple coins)", volume = 0.45 },
		{ id = 139825402019264, name = "GainCash", volume = 0.45 },
	} },
	-- each event's own signature, right after the bell (slot name: "Event" .. the event's id in Config.Events)
	EventLunchRush = { flat = true, candidates = {
		{ id = 5234256061, name = "Dinnerbell Chime", volume = 0.5 },
		{ id = 124105719784708, name = "crowd walla", volume = 0.5 },
		{ id = 77356361714971, name = "Bell", volume = 0.5 },
	} },
	EventGoldenOil = { flat = true, candidates = {
		{ id = 140136504646947, name = "Rare Find", volume = 0.5 },
		{ id = 88071028894192, name = "heal chime", volume = 0.5 },
		{ id = 73232090200005, name = "Custard Boiling (bubbling)", volume = 0.5 },
	} },
	EventPanirStorm = { flat = true, candidates = {
		{ id = 224339308, name = "Gust of Wind", volume = 0.55 },
		{ id = 108464210062590, name = "wind2", volume = 0.55 },
		{ id = 91467741639547, name = "Env_Thunder1", volume = 0.5 },
	} },
	EventCritic = { flat = true, candidates = {
		{ id = 1843676373, name = "APM The God Flow (stinger)", volume = 0.5 },
		{ id = 1846885714, name = "APM Action Sting (m)", volume = 0.5 },
		{ id = 1841250601, name = "APM Tightening Grip", volume = 0.5 },
	} },
	EventGrandma = { flat = true, candidates = {
		{ id = 9120918199, name = "PSE Wood Knock 5 (knock on the door)", volume = 0.6 },
		{ id = 1841172210, name = "APM Nursery Time", volume = 0.5 },
		{ id = 9042730364, name = "APM A Thousand Valleys (glockenspiel)", volume = 0.5 },
	} },
	EventBlackout = { flat = true, candidates = {
		{ id = 9125609743, name = "PSE Hotel Light Switch 6 (clicks)", volume = 0.6 },
		{ id = 135847326073354, name = "electricity power down 01", volume = 0.55 },
		{ id = 9119387345, name = "PSE Spacecraft Hull Buckle 12 (deep boom)", volume = 0.55 },
	} },
	-- rebirth: a big whoosh, then the bass drop and the choir "aaah" together; the plot's thump when it collapses
	RebirthWhoosh = { flat = true, candidates = {
		{ id = 71049606259264, name = "wooowshsh", volume = 0.6 },
		{ id = 9119421599, name = "PSE Space Ship Pass By (soft airy)", volume = 0.6 },
		{ id = 9114240232, name = "PSE Electric Car Pass By 16", volume = 0.55 },
	} },
	RebirthDrop = { flat = true, candidates = {
		{ id = 127498975133197, name = "Boombox - Hit SFX", volume = 0.6 },
		{ id = 9047100306, name = "APM Hustler Sting 2 (big drop, brass)", volume = 0.5 },
	} },
	RebirthChoir = { flat = true, candidates = {
		{ id = 93480931522119, name = "Heaven Choir 2", volume = 0.5 },
		{ id = 108348404006308, name = "Heaven Choir 1", volume = 0.5 },
	} },
	RebirthCollapse = { flat = true, candidates = {
		{ id = 9120849469, name = "PSE Wood Drop 1 (boards falling)", volume = 0.6 },
		{ id = 9118770617, name = "PSE Sand Silt 2 (soft falling clumps)", volume = 0.6 },
		{ id = 17242447420, name = "block_cluster_3", volume = 0.6 },
	} },
	-- rebirth tree: a skill bought, and the ripple when the tree opens
	SkillBuy = { flat = true, gap = 0.2, candidates = {
		{ id = 79679432766240, name = "W18 Quest Complete Chime", volume = 0.5 },
		{ id = 131158134113693, name = "Skybound Quest Complete", volume = 0.5 },
		{ id = 138121518391022, name = "quest complete", volume = 0.5 },
	} },
	TreeRipple = { flat = true, gap = 0.03, candidates = {
		{ id = 9117577553, name = "PSE Plastic Impacts 7 (light tap)", volume = 0.25 },
		{ id = 98465636306655, name = "like press sound", volume = 0.25 },
	} },
	-- egg hatching: a crack on every shake, a pop when it opens, a fanfare on top for an announced rarity
	EggCrack = { flat = true, pitch = 0.06, gap = 0.05, candidates = {
		{ id = 9113959343, name = "PSE Crack Egg Crunchy 11", volume = 0.55 },
		{ id = 9113959332, name = "PSE Crack Egg Crunchy 9", volume = 0.55 },
		{ id = 126409451844008, name = "egg crack 2", volume = 0.55 },
	} },
	EggPop = { flat = true, candidates = {
		{ id = 99223312095049, name = "W18 Chest Open Sparkle", volume = 0.55 },
		{ id = 127925310892841, name = "Game Collect 1", volume = 0.5 },
	} },
	EggRare = { flat = true, candidates = {
		{ id = 9048764753, name = "APM Magical Meetup - Hit4", volume = 0.5 },
		{ id = 1848271884, name = "APM Fairytown Waltz - Tag2", volume = 0.5 },
	} },
	-- the aura reel: it starts, ticks past every tile, drum roll on an Epic+, stops (knock + cymbal), the reveal
	ReelStart = { flat = true, candidates = {
		{ id = 9114239952, name = "PSE Electric Car Pass By 12 (airy whirr)", volume = 0.45 },
		{ id = 119611082558157, name = "wind1", volume = 0.45 },
	} },
	ReelTick = { flat = true, pitch = 0.03, gap = 0.02, candidates = {
		{ id = 9116321214, name = "PSE Locking Wrench 8 (snap)", volume = 0.45 },
		{ id = 8545699159, name = "Ratchet", volume = 0.45 },
		{ id = 114030580225727, name = "ui tap variant 03", volume = 0.45 },
	} },
	Drumroll = { flat = true, candidates = {
		{ id = 4398694764, name = "Drumroll", volume = 0.5 },
		{ id = 9042819203, name = "APM Drumline (sting c)", volume = 0.45 },
		{ id = 120301655619697, name = "APM Short roll to cymbal crash", volume = 0.5 },
	} },
	ReelStop = { flat = true, candidates = {
		{ id = 9125573605, name = "PSE Gavel Hit Wood 6", volume = 0.7 },
		{ id = 9113304873, name = "PSE Baseball Bat Impacts 22 (dull thunk)", volume = 0.7 },
		{ id = 9117575903, name = "PSE Plastic Impacts 13", volume = 0.6 },
	} },
	Cymbal = { flat = true, candidates = {
		{ id = 867306119, name = "Crash Cymbal", volume = 0.45 },
		{ id = 109456914727969, name = "170_Crash_Cymbal", volume = 0.45 },
		{ id = 83634029246363, name = "Cymbal crash", volume = 0.45 },
	} },
	AuraRare = { flat = true, candidates = {
		{ id = 9039712090, name = "the old Golden", volume = 0.6 },
		{ id = 1842440874, name = "APM There Can Only Be One (SFX 4)", volume = 0.5 },
		{ id = 9045751375, name = "APM 1812 Overture (sting b)", volume = 0.55 },
	} },
	AuraNew = { flat = true, candidates = {
		{ id = 9048770070, name = "APM Seven Leaf Clover - Hit3", volume = 0.5 },
		{ id = 1848287311, name = "APM The Little Things - Hit", volume = 0.5 },
		{ id = 92190950860261, name = "Pet_Rolled_3", volume = 0.5 },
	} },
	AuraLevel = { flat = true, candidates = {
		{ id = 97403843726304, name = "Correct", volume = 0.5 },
		{ id = 77640919029435, name = "Pet_Rolled_2", volume = 0.5 },
	} },
	AuraEquip = { flat = true, candidates = {
		{ id = 113813942754476, name = "Green aura", volume = 0.5 },
		{ id = 80273888863922, name = "StrengthBuff", volume = 0.5 },
		{ id = 85191360569634, name = "magic spell 03", volume = 0.5 },
	} },
	-- pets: equip, make golden
	PetEquip = { flat = true, candidates = {
		{ id = 81162780896743, name = "glimmer", volume = 0.5 },
		{ id = 107776239979304, name = "starpick", volume = 0.5 },
	} },
	PetGolden = { flat = true, candidates = {
		{ id = 138190748214493, name = "gold magic", volume = 0.5 },
		{ id = 4612374495, name = "bling diamond pickup 3", volume = 0.5 },
	} },
	-- the Catch it! mini game: a schnitzel to catch appears, it is caught
	CatchSpawn = { flat = true, gap = 0.2, candidates = {
		{ id = 1844278029, name = "the old New", volume = 0.45 },
		{ id = 3406813517, name = "Power_Up", volume = 0.45 },
		{ id = 84872960927850, name = "PowerUp.mp3", volume = 0.45 },
	} },
	CatchCaught = { flat = true, gap = 0.1, candidates = {
		{ id = 6792280577, name = "SpecialCoin", volume = 0.5 },
		{ id = 85343009717356, name = "VC spin chime 4", volume = 0.5 },
		{ id = 3422389728, name = "yay", volume = 0.5 },
	} },
	-- the chef is slapped awake (every slap; the last one also Bonk + Huh)
	ChefSlap = { flat = true, pitch = 0.05, candidates = {
		{ id = 106505135656508, name = "Slap to the face with ouch", volume = 0.5 },
		{ id = 9113526084, name = "PSE Body Impact 3 (slappy vinyl)", volume = 0.6 },
	} },
	-- shop: a purchase thank-you, a Tenderize (the mallet shakes the server), a season pass tier
	Purchase = { flat = true, candidates = {
		{ id = 94590027038118, name = "the old Victory", volume = 0.6 },
		{ id = 1525651753, name = "Generic Purchase Sound", volume = 0.5 },
		{ id = 1846251701, name = "APM Fortune Fun Win", volume = 0.5 },
	} },
	Tenderize = { flat = true, candidates = {
		{ id = 9114753510, name = "PSE Hammer Hits Wood 3", volume = 0.7 },
		{ id = 9125574353, name = "PSE Gavel Triple Impact", volume = 0.7 },
		{ id = 175233098, name = "hammer hitting nail into wood", volume = 0.6 },
	} },
	SeasonTier = { flat = true, candidates = {
		{ id = 93360393539898, name = "Achievement Unlock", volume = 0.5 },
		{ id = 113307491257691, name = "achievement-unlocked", volume = 0.5 },
		{ id = 4612373884, name = "Achievement_unlocked", volume = 0.5 },
	} },
	-- an offer toast slides in
	Toast = { flat = true, candidates = {
		{ id = 17208361335, name = "Roblox GUI - Notification High", volume = 0.45 },
		{ id = 107978604605265, name = "UI Notification Double Ding", volume = 0.45 },
		{ id = 98797174600699, name = "Notification Info", volume = 0.45 },
	} },
	-- tutorial: a new step, the camera fly-over, "Nice!"
	TutorialStep = { flat = true, candidates = {
		{ id = 106553517979212, name = "UI Notification (CoreCraft)", volume = 0.45 },
		{ id = 130467592920597, name = "Notification", volume = 0.45 },
	} },
	TutorialFly = { flat = true, candidates = {
		{ id = 9114239617, name = "PSE Electric Car Pass By 9", volume = 0.45 },
		{ id = 130945366711915, name = "wind gust", volume = 0.45 },
	} },
} :: { [string]: Slot }

-- Studio check: a sound is heard in one place only (GDD 11: every moment has its own)
if game:GetService("RunService"):IsStudio() then
	local Audio = require(script.Parent.Audio)
	local owner: { [number]: string } = {}
	for id, name in Audio.ids() do
		owner[id] = "Audio." .. name
	end
	for slot, entry in WorldSfx.Slots do
		for _, candidate in entry.candidates do
			local other = owner[candidate.id]
			if other then
				warn(`[WorldSfx] sound {candidate.id} is used twice: {other} and {slot}`)
			end
			owner[candidate.id] = slot
		end
	end
end

local picks: { [string]: number } = {}
local lastPlayed: { [string]: number } = {}
local sounding: { [string]: number } = {}
local random = Random.new()

local folder = Instance.new("Folder")
folder.Name = "WorldSfx"
folder.Parent = workspace

local Audio = require(script.Parent.Audio)

function WorldSfx.candidate(slot: string): Candidate?
	local entry = WorldSfx.Slots[slot]
	return entry and entry.candidates[picks[slot] or 1]
end

-- Studio audition (SfxTestController): which candidate a slot uses from now on.
function WorldSfx.pick(slot: string, index: number)
	picks[slot] = index
end

function WorldSfx.picked(slot: string): number
	return picks[slot] or 1
end

local function makeSound(slot: string, parent: Instance, looped: boolean?): Sound?
	local entry = WorldSfx.Slots[slot]
	local candidate = WorldSfx.candidate(slot)
	if not entry or not candidate then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = slot
	sound.SoundId = "rbxassetid://" .. candidate.id
	sound.Volume = candidate.volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = entry.minDistance or 8
	sound.RollOffMaxDistance = entry.maxDistance or 60
	sound.SoundGroup = Audio.group(if looped then "Ambience" else "Effects")
	sound.Parent = parent
	return sound
end

-- A position gets an anchored, invisible holder part (a Sound plays where its parent part / attachment is).
local function holderAt(where: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = "SfxAt"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	part.CFrame = CFrame.new(where)
	part.Parent = folder
	return part
end

local function play(slot: string, where: Instance | Vector3, speed: number?, ignoreGap: boolean?): Sound?
	local entry = WorldSfx.Slots[slot]
	if not entry then
		return nil
	end
	local now = os.clock()
	if not ignoreGap and now - (lastPlayed[slot] or 0) < (entry.gap or 0.04) then
		return nil
	end
	if entry.voices and (sounding[slot] or 0) >= entry.voices then
		return nil
	end
	lastPlayed[slot] = now
	local holder: Instance = if typeof(where) == "Vector3" then holderAt(where) else where
	local sound = makeSound(slot, holder)
	if not sound then
		return nil
	end
	local candidate = WorldSfx.candidate(slot) :: Candidate
	local jitter = entry.pitch or 0
	sound.PlaybackSpeed = (speed or 1) * (candidate.speed or 1) * (1 + random:NextNumber(-jitter, jitter))
	sounding[slot] = (sounding[slot] or 0) + 1
	local done = false
	local function finish()
		if done then
			return
		end
		done = true
		sounding[slot] -= 1
		if holder ~= where then
			holder:Destroy()
		else
			sound:Destroy()
		end
	end
	sound.Ended:Once(finish)
	task.delay(8, finish) -- a sound that never loads or never ends
	sound:Play()
	return sound
end

function WorldSfx.play(slot: string, where: Instance | Vector3, speed: number?): Sound?
	return play(slot, where, speed)
end

local flatFolder = Instance.new("Folder")
flatFolder.Name = "FlatSfx"
flatFolder.Parent = SoundService

function WorldSfx.play2D(slot: string, speed: number?): Sound?
	return play(slot, flatFolder, speed)
end

-- three notes of a major chord going up; level 1 starts lowest, every level a semitone higher (up to an octave),
-- a big one (rainbow merge) adds the octave on top
local CHORD = { 0, 4, 7 }
function WorldSfx.arpeggio(slot: string, level: number, big: boolean?)
	local root = math.clamp(level - 1, 0, 12) - 5
	task.spawn(function()
		local notes = table.clone(CHORD)
		if big then
			table.insert(notes, 12)
		end
		for _, semitones in notes do
			play(slot, flatFolder, 2 ^ ((root + semitones) / 12), true)
			task.wait(0.09)
		end
	end)
end

function WorldSfx.loop(slot: string, parent: Instance): Sound?
	local sound = makeSound(slot, parent, true)
	if not sound then
		return nil
	end
	local candidate = WorldSfx.candidate(slot) :: Candidate
	sound.Looped = true
	sound.PlaybackSpeed = candidate.speed or 1
	-- start somewhere in the middle, so loops next to each other don't sound in step
	sound.TimePosition = random:NextNumber(0, 2)
	sound:Play()
	return sound
end

-- Gibberish: "happy" goes up at the end, "sad" goes down.
function WorldSfx.babble(where: Instance | Vector3, mood: ("happy" | "sad")?)
	local syllables = random:NextInteger(3, 5)
	local base = random:NextNumber(1.05, 1.35) -- every guest a slightly different voice
	task.spawn(function()
		for i = 1, syllables do
			local rise = if mood == "sad" then -0.07 * i else if i == syllables then 0.25 else 0
			play("Blip", where, base + rise + random:NextNumber(-0.12, 0.12), true)
			task.wait(random:NextNumber(0.07, 0.11))
		end
	end)
end

-- Only near the camera: far away sounds would be silent anyway, this saves the instances.
function WorldSfx.near(position: Vector3, distance: number): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - position).Magnitude < distance
end

return WorldSfx

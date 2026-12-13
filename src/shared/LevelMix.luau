-- Sütőszint-összetétel: melyik szintű schnitzelből mennyi van egy helyen (collector, játékos, pult).
-- Csak a vizuálhoz kell (melyik voxel modell látszik), nem mentjük: újrabelépéskor a sütőkből becsüljük.
-- Alak: { [szint]: súly }. A kliens egy attribútum-stringből kapja ("1:0.7500,5:0.2500").
local LevelMix = {}

export type Mix = { [number]: number }

function LevelMix.total(mix: Mix): number
	local total = 0
	for _, weight in mix do
		total += weight
	end
	return total
end

function LevelMix.isEmpty(mix: Mix): boolean
	return LevelMix.total(mix) <= 0
end

-- into += from × scale (helyben)
function LevelMix.add(into: Mix, from: Mix, scale: number?)
	local s = scale or 1
	for level, weight in from do
		into[level] = (into[level] or 0) + weight * s
	end
end

-- mix × factor (helyben); 0 alatt üres
function LevelMix.scale(mix: Mix, factor: number)
	for level, weight in mix do
		local scaled = weight * factor
		mix[level] = if scaled > 0 then scaled else nil
	end
end

function LevelMix.clear(mix: Mix)
	table.clear(mix)
end

-- Arányok stringként (4 tizedes): ugyanaz az összetétel ugyanazt a stringet adja, így az attribútum
-- csak akkor változik, ha tényleg más lett az arány.
function LevelMix.encode(mix: Mix): string
	local total = LevelMix.total(mix)
	if total <= 0 then
		return ""
	end
	local levels = {}
	for level, weight in mix do
		if weight > 0 then
			table.insert(levels, level)
		end
	end
	table.sort(levels)
	local parts = {}
	for _, level in levels do
		table.insert(parts, string.format("%d:%.4f", level, mix[level] / total))
	end
	return table.concat(parts, ",")
end

function LevelMix.decode(text: any): Mix
	local mix = {}
	if type(text) ~= "string" then
		return mix
	end
	for level, weight in string.gmatch(text, "(%d+):([%d%.]+)") do
		local l, w = tonumber(level), tonumber(weight)
		if l and w and w > 0 then
			mix[l] = w
		end
	end
	return mix
end

-- n darab szintje a súlyok arányában (legnagyobb maradék), a legmagasabb szint elöl.
-- Minden jelenlévő szint kap legalább egy darabot, ha elég darab van. Üres mix → mind 1-es szint.
function LevelMix.distribute(mix: Mix, n: number): { number }
	local result = {}
	if n <= 0 then
		return result
	end
	local total = LevelMix.total(mix)
	if total <= 0 then
		for _ = 1, n do
			table.insert(result, 1)
		end
		return result
	end

	local levels = {}
	for level, weight in mix do
		if weight > 0 then
			table.insert(levels, level)
		end
	end
	table.sort(levels, function(a, b)
		return a > b
	end)

	local counts, rests, used = {}, {}, 0
	for _, level in levels do
		local exact = mix[level] / total * n
		counts[level] = math.floor(exact)
		rests[level] = exact - counts[level]
		used += counts[level]
	end
	-- kis arányú szint se tűnjön el (ha van rá hely)
	if #levels <= n then
		for _, level in levels do
			if counts[level] == 0 then
				counts[level] = 1
				rests[level] = -1
				used += 1
			end
		end
	end
	-- maradék darabok a legnagyobb maradékú szinteknek; túllógás esetén a legnagyobb csoportokból vesz el
	local byRest = table.clone(levels)
	table.sort(byRest, function(a, b)
		return rests[a] > rests[b]
	end)
	local i = 1
	while used < n do
		local level = byRest[(i - 1) % #byRest + 1]
		counts[level] += 1
		used += 1
		i += 1
	end
	while used > n do
		local biggest = levels[1]
		for _, level in levels do
			if counts[level] > counts[biggest] then
				biggest = level
			end
		end
		counts[biggest] -= 1
		used -= 1
	end

	for _, level in levels do
		for _ = 1, counts[level] do
			table.insert(result, level)
		end
	end
	return result
end

export type Stages = {
	trayCount: Mix, -- sütések száma szintenként (a collector halma sütésenként egy darab)
	trayUnits: Mix, -- darabszám szintenként (ez megy tovább a játékoshoz / chefhez)
	carried: Mix,
	counter: Mix,
}

-- A szerver telek-állapotán tárolt összetételek (lustán létrehozva).
function LevelMix.stages(state: any): Stages
	local stages = state.levelMix
	if not stages then
		stages = { trayCount = {}, trayUnits = {}, carried = {}, counter = {} }
		state.levelMix = stages
	end
	return stages
end

-- Egy véletlen szint a súlyok szerint (üres → 1).
function LevelMix.pick(mix: Mix, rng: Random?): number
	local total = LevelMix.total(mix)
	if total <= 0 then
		return 1
	end
	local roll = (if rng then rng:NextNumber() else math.random()) * total
	local last = 1
	for level, weight in mix do
		last = level
		roll -= weight
		if roll <= 0 then
			return level
		end
	end
	return last
end

return LevelMix

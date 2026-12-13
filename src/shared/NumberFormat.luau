-- GDD 4.5: számformátum – 1.2K, 15.6M, 3.4B, 1.1T, 2.5Qa, 7.8Qi ... max 4 értékes jegy, legfeljebb 2 tizedes.
-- GDD 12.2 BigNum döntés (2026-11-15): nincs BigNum, a pénz sima double (max ~1.8e308, ~15 értékes jegy).
-- A rebirth követelmény ×1.6-tal nő, a szorzó csak lineárisan, így 1e63 (Vg) ~235 rebirth lenne – a gyakorlatban
-- elérhetetlen. Ha mégis: e felett tudományos alak (1.23e64), végtelen / NaN helyett "∞" / "0".
local SUFFIXES = {
	"K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc",
	"Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg",
}

local NumberFormat = {}

function NumberFormat.short(n: number): string
	if n ~= n then
		return "0"
	end
	local sign = if n < 0 then "-" else ""
	n = math.abs(n)
	if n == math.huge then
		return sign .. "∞"
	end
	if n >= 10 ^ (3 * (#SUFFIXES + 1)) then
		local exponent = math.floor(math.log10(n))
		local mantissa = math.floor(n / 10 ^ exponent * 100) / 100
		return sign .. string.format("%.2fe%d", mantissa, exponent)
	end

	if n < 1000 then
		return sign .. tostring(math.floor(n))
	end

	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES)
	local value = n / 10 ^ (3 * tier)
	local intDigits = #tostring(math.floor(value))
	local decimals = math.clamp(4 - intDigits, 0, 2) -- legfeljebb 2 tizedes: 9.32K, 15.6M, 123K
	local factor = 10 ^ decimals
	value = math.floor(value * factor) / factor -- lefelé kerekít, hogy ne legyen "1000K"

	local text = string.format(`%.{decimals}f`, value)
	if decimals > 0 then
		text = (text:gsub("0+$", ""))
		text = (text:gsub("%.$", ""))
	end
	return sign .. text .. SUFFIXES[tier]
end

function NumberFormat.money(n: number): string
	return "$" .. NumberFormat.short(n)
end

-- Ezres csoportosítás szóközzel (150 148), 1M felett rövid formátum.
function NumberFormat.grouped(n: number): string
	n = math.floor(n)
	if n >= 1e6 then
		return NumberFormat.short(n)
	end
	local text = tostring(n)
	local result = text:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (result:gsub("^ ", ""))
end

return NumberFormat

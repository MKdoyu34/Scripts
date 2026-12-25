--[[ MK-Agent / themes.lua
	Registry of 12 glass themes. Alphas are Roblox BackgroundTransparency values
	(0 = opaque, 1 = invisible).
]]

local Themes = {}

local function hex(code)
	return Color3.fromHex(code)
end

-- Colour columns: bg, sidebar, surface, surfaceAlt, border, sheen, text, muted, accent, accentSoft, userBubble
local function define(name, dark, colors, alphas)
	alphas = alphas or {}
	return {
		name = name,
		dark = dark,
		bg = hex(colors[1]),
		bgAlpha = alphas.bg or 0.12,
		sidebar = hex(colors[2]),
		sidebarAlpha = alphas.sidebar or 0.2,
		surface = hex(colors[3]),
		surfaceAlpha = alphas.surface or 0.22,
		surfaceAlt = hex(colors[4]),
		surfaceAltAlpha = alphas.surfaceAlt or 0.16,
		border = hex(colors[5]),
		borderAlpha = alphas.border or 0.84,
		sheen = hex(colors[6]),
		text = hex(colors[7]),
		muted = hex(colors[8]),
		accent = hex(colors[9]),
		accentSoft = hex(colors[10]),
		userBubble = hex(colors[11]),
		-- Text drawn on top of a solid accent fill.
		onAccent = hex(alphas.onAccent or "#FFFFFF"),
		danger = hex(alphas.danger or (dark and "#F87171" or "#C92A2A")),
		success = hex(alphas.success or (dark and "#4ADE80" or "#1E7F41")),
		warning = hex(alphas.warning or (dark and "#FBBF24" or "#9A6700")),
	}
end

Themes.Order = {
	"Dark", "Light", "Crimson", "Sunrise", "MoonLight", "Midnight OLED",
	"Ocean Glass", "Emerald", "Dracula", "Nord", "Rose Glass", "Cyberpunk",
}

Themes.Default = "Dark"

Themes.List = {
	["Dark"] = define("Dark", true, {
		"#15171C", "#101216", "#23262E", "#2E323C", "#FFFFFF", "#FFFFFF",
		"#ECEEF2", "#A0A6B4", "#3B7DF0", "#243A63", "#2A4373",
	}),
	["Light"] = define("Light", false, {
		"#F6F7F9", "#E9ECF1", "#FFFFFF", "#E1E5EC", "#1B2230", "#FFFFFF",
		"#171B24", "#525B6C", "#2563D9", "#CFDEFA", "#D3E1FB",
	}, { bg = 0.1, sidebar = 0.12, surface = 0.12, surfaceAlt = 0.1, border = 0.8 }),
	["Crimson"] = define("Crimson", true, {
		"#1C1013", "#150B0E", "#2F1A1F", "#40242A", "#FFC9D1", "#FFE3E7",
		"#F7E9EB", "#C09CA3", "#D8344F", "#54202B", "#642633",
	}),
	["Sunrise"] = define("Sunrise", true, {
		"#211712", "#19110D", "#35261D", "#473328", "#FFD9BD", "#FFEBDC",
		"#FAEEE5", "#C7AA98", "#F28A3C", "#5B3820", "#6A4126",
	}, { onAccent = "#24140A" }),
	["MoonLight"] = define("MoonLight", true, {
		"#1A1E2B", "#141823", "#282E40", "#353C52", "#D5DEFF", "#EEF1FF",
		"#E8ECF8", "#A0A9C4", "#A9B9F2", "#343F63", "#3A4770",
	}, { onAccent = "#161B2B" }),
	["Midnight OLED"] = define("Midnight OLED", true, {
		"#000000", "#000000", "#0F1013", "#1B1D22", "#FFFFFF", "#FFFFFF",
		"#F1F2F4", "#969CA8", "#E6E8EC", "#26292F", "#23262C",
	}, { bg = 0.1, sidebar = 0.1, surface = 0.14, onAccent = "#0A0B0D" }),
	["Ocean Glass"] = define("Ocean Glass", true, {
		"#0C1C27", "#08151E", "#14303F", "#1C4154", "#BDEBFF", "#DDF5FF",
		"#E4F4FA", "#8FB4C4", "#25A5CF", "#164659", "#1A5268",
	}, { bg = 0.16, sidebar = 0.24, surface = 0.26, onAccent = "#04161E" }),
	["Emerald"] = define("Emerald", true, {
		"#0D1B15", "#09140F", "#173025", "#204235", "#C4F5DE", "#E1FBEE",
		"#E6F5ED", "#93B5A5", "#2FB67C", "#194A35", "#1D553D",
	}, { onAccent = "#05170E" }),
	["Dracula"] = define("Dracula", true, {
		"#282A36", "#21222C", "#383A4C", "#44475A", "#F8F8F2", "#F8F8F2",
		"#F8F8F2", "#B3B8D0", "#BD93F9", "#4B4270", "#514779",
	}, { onAccent = "#21182F", danger = "#FF6E6E", success = "#50FA7B", warning = "#F1FA8C" }),
	["Nord"] = define("Nord", true, {
		"#2E3440", "#272C37", "#3B4252", "#465064", "#D8DEE9", "#ECEFF4",
		"#ECEFF4", "#B4BDCD", "#88C0D0", "#43596A", "#4A6175",
	}, { onAccent = "#1E2733", danger = "#E08790", success = "#A3BE8C", warning = "#EBCB8B" }),
	["Rose Glass"] = define("Rose Glass", false, {
		"#FBF1F3", "#F4E3E7", "#FFFFFF", "#F0DAE0", "#4A1F2D", "#FFFFFF",
		"#31171F", "#775361", "#BE3A63", "#F6D0DB", "#F7D5DF",
	}, { bg = 0.14, sidebar = 0.16, surface = 0.16, surfaceAlt = 0.12, border = 0.82 }),
	["Cyberpunk"] = define("Cyberpunk", true, {
		"#12101A", "#0C0A12", "#211C30", "#2F2845", "#F9F002", "#FDFB9A",
		"#F3F1FA", "#A9A1C2", "#F2E307", "#4A1E4C", "#5A2059",
	}, { border = 0.78, onAccent = "#14110A", danger = "#FF4F79", success = "#3CF2B4", warning = "#FFB02E" }),
}

function Themes.Get(name)
	return Themes.List[name] or Themes.List[Themes.Default]
end

return Themes

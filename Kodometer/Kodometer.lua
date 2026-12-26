-- Kodometer: how fast you're going, in the unit you like. The looks are in Styles.lua.

local _, ns = ...

local ICON = "Interface\\Icons\\Ability_Mount_Kodo_01"
local BASE_SPEED = 7 -- yards per second; normal running speed, shown as 100%
local UPDATE_EVERY = 0.1 -- seconds

-- The stacking buff. The racial itself (1259918) is a hidden passive that applies it.
local PLAINSRUNNING_BUFF = 1299038
local PLAINSRUNNING_MAX_STACKS = 30
local PLAINSRUNNING_PER_STACK = 2 -- % speed

local function Round(value) return math.floor(value + 0.5) end

local function Commas(value)
	local text = tostring(Round(value))
	local found
	repeat
		text, found = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
	until found == 0
	return text
end

-- label, tenths and drums (how many digits to show) are for the Drums style.
local UNITS = {
	percent = { name = "% speed", label = "%", drums = 3, convert = function(s) return s / BASE_SPEED * 100 end },
	second = { name = "Yards per second", label = "yd/s", drums = 3, tenths = true, convert = function(s) return s end },
	minute = { name = "Yards per minute", label = "yd/min", drums = 4, convert = function(s) return s * 60 end },
	hour = { name = "Yards per hour", label = "yd/h", drums = 6, convert = function(s) return s * 3600 end },
}
local UNIT_ORDER = { "percent", "second", "minute", "hour" }
local STYLES, STYLE_ORDER = ns.STYLES, ns.STYLE_ORDER
local SIZES = { { "Small", 0.8 }, { "Normal", 1 }, { "Large", 1.3 }, { "Huge", 1.7 } }

local db, char -- saved settings, and this character's records
local broker -- feed for Titan Panel and other broker displays
local isTauren = false
local inCombat = false

local function Print(text) print("|cffd8a657Kodometer:|r " .. text) end

local function FormatSpeed(speed)
	local unit = UNITS[db.unit]
	local value = unit.convert(speed)
	local number = unit.tenths and ("%.1f"):format(value) or Commas(value)
	return number .. (unit.label == "%" and "" or " ") .. unit.label
end

-- The game can make your own speed and buffs "secret", for example in combat. Addons may display
-- a secret value, but any arithmetic or comparison on it is an error.
local function CanRead(value)
	return not canaccessvalue or canaccessvalue(value)
end

-- Current Plainsrunning stacks, or nil if the game won't say.
local function PlainsrunningStacks()
	local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, PLAINSRUNNING_BUFF)
	if not ok or not CanRead(aura) then return nil end
	if not aura then
		-- While buffs are restricted, no result doesn't mean no buff.
		if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret(PLAINSRUNNING_BUFF) then return nil end
		return 0
	end
	local stacks = aura.applications
	if not CanRead(stacks) then return nil end
	return math.min(math.max(stacks or 1, 1), PLAINSRUNNING_MAX_STACKS)
end

---------------------------------------------------------------------------------------------------
-- The readout

local frame = CreateFrame("Button", "KodometerFrame", UIParent, "BackdropTemplate")
frame:SetPoint("CENTER", 0, -180)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
frame:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 10,
	insets = { left = 2, right = 2, top = 2, bottom = 2 },
})

-- The text sits on its own frame, above whatever the style draws.
local textLayer = CreateFrame("Frame", nil, frame)
textLayer:SetAllPoints()
textLayer:SetFrameLevel(frame:GetFrameLevel() + 10)
local text = textLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetSize(120, 18)

local bar = CreateFrame("StatusBar", nil, frame)
bar:SetPoint("BOTTOMLEFT", 5, 5)
bar:SetPoint("BOTTOMRIGHT", -5, 5)
bar:SetHeight(8)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetMinMaxValues(0, PLAINSRUNNING_MAX_STACKS)
bar:SetValue(0)
local barBackground = bar:CreateTexture(nil, "BACKGROUND")
barBackground:SetAllPoints()
barBackground:SetColorTexture(0, 0, 0, 0.5)

local state = {} -- what the styles draw from; described in Styles.lua
local views = {} -- each style's art, made the first time it's used
local style, view

local function ShowStacks(stacks)
	if not stacks then
		bar:SetAlpha(0.35) -- keep the last known value, dimmed
		return
	end
	bar:SetAlpha(1)
	bar:SetValue(stacks)
	state.maxed = stacks == PLAINSRUNNING_MAX_STACKS
	if state.maxed then
		bar:SetStatusBarColor(1, 0.82, 0)
	else
		bar:SetStatusBarColor(0.45, 0.75, 0.35)
	end
end

local function Record(speed, elapsed)
	if speed <= 0 or UnitOnTaxi("player") or UnitInVehicle("player") then return end
	char.distance = char.distance + speed * elapsed
	local key = IsMounted() and "topMounted" or "topFoot"
	if speed > char[key] then char[key] = speed end
end

local function Update(elapsed)
	local speed = GetUnitSpeed("player")
	local readable = CanRead(speed)
	state.speed = readable and speed or nil
	state.unit = UNITS[db.unit]
	state.travel = UnitOnTaxi("player") and "taxi" or IsSwimming() and "swim" or nil
	text:SetShown(not (readable and style.replacesText))
	if readable then
		local shown = FormatSpeed(speed)
		text:SetText(shown)
		text:SetTextColor(1, 1, 1)
		if broker and broker.text ~= shown then broker.text = shown end
		Record(speed, elapsed)
	else
		-- Converting a secret speed isn't allowed, but it is already in yards per second.
		text:SetText(string.format("%.1f yd/s", speed))
		text:SetTextColor(0.7, 0.7, 0.7)
		-- Broker displays may compare or measure their text, so never give them a secret.
		if broker and broker.text ~= "--" then broker.text = "--" end
	end
	if isTauren then ShowStacks(PlainsrunningStacks()) end
end

local function IsReadoutVisible()
	return db.showFrame and not (inCombat and db.hideInCombat)
end

local sinceUpdate = 0
local function OnUpdate(_, elapsed)
	sinceUpdate = sinceUpdate + elapsed
	if sinceUpdate >= UPDATE_EVERY then
		Update(sinceUpdate)
		sinceUpdate = 0
	end
	if IsReadoutVisible() then style.Animate(view, elapsed, state) end
end

local function ApplyLayout()
	style = STYLES[db.style]
	if view then view:Hide() end
	view = views[db.style]
	if not view then
		view = CreateFrame("Frame", nil, frame)
		view:SetPoint("TOP")
		view:SetSize(style.width, style.height)
		style.Build(view)
		views[db.style] = view
	end
	view:Show()
	text:ClearAllPoints()
	text:SetPoint(style.text[1], frame, style.text[1], style.text[2], style.text[3])
	frame:SetWidth(style.width)
	frame:SetScale(db.scale)
	frame:SetBackdropColor(0, 0, 0, db.background and 0.6 or 0)
	frame:SetBackdropBorderColor(0.6, 0.5, 0.35, db.background and 1 or 0)

	local showBar = isTauren and db.showBar
	bar:SetShown(showBar)
	frame:SetHeight(style.height + (showBar and 12 or 0))
	-- Hiding the readout by alpha keeps OnUpdate, and so Titan and the odometer, running.
	local visible = IsReadoutVisible()
	frame:SetAlpha(visible and 1 or 0)
	frame:EnableMouse(visible)
end

---------------------------------------------------------------------------------------------------
-- Options

local function SetUnit(unit)
	db.unit = unit
	Update(0)
end

local function SetStyle(key)
	db.style = key
	ApplyLayout()
	Update(0)
end

local function SetScale(scale)
	db.scale = scale
	ApplyLayout()
end

local function After(order, current)
	for i, key in ipairs(order) do
		if key == current then return order[i % #order + 1] end
	end
end

local function Toggle(key)
	db[key] = not db[key]
	ApplyLayout()
end

local function ResetPosition()
	db.position = nil
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER", 0, -180)
end

local function ResetRecords()
	char.distance, char.topFoot, char.topMounted = 0, 0, 0
end

local function OpenMenu(owner)
	MenuUtil.CreateContextMenu(owner, function(_, root)
		root:CreateTitle("Kodometer")
		for _, unit in ipairs(UNIT_ORDER) do
			root:CreateRadio(UNITS[unit].name, function() return db.unit == unit end, function() SetUnit(unit) end)
		end
		root:CreateDivider()
		local looks = root:CreateButton("Look")
		for _, key in ipairs(STYLE_ORDER) do
			looks:CreateRadio(STYLES[key].name, function() return db.style == key end, function() SetStyle(key) end)
		end
		local sizes = root:CreateButton("Size")
		for _, size in ipairs(SIZES) do
			sizes:CreateRadio(size[1], function() return db.scale == size[2] end, function() SetScale(size[2]) end)
		end
		root:CreateCheckbox("Background", function() return db.background end, function() Toggle("background") end)
		root:CreateCheckbox("Show readout", function() return db.showFrame end, function() Toggle("showFrame") end)
		root:CreateCheckbox("Hide in combat", function() return db.hideInCombat end, function() Toggle("hideInCombat") end)
		root:CreateCheckbox("Lock position", function() return db.locked end, function() Toggle("locked") end)
		if isTauren then
			root:CreateCheckbox("Plainsrunning bar", function() return db.showBar end, function() Toggle("showBar") end)
		end
		root:CreateDivider()
		root:CreateButton("Reset position", ResetPosition)
		root:CreateButton("Reset distance and top speeds", ResetRecords)
	end)
end

local function FillTooltip(tooltip)
	tooltip:AddLine("Kodometer")
	local stacks = isTauren and PlainsrunningStacks()
	if stacks then
		tooltip:AddDoubleLine("Plainsrunning", ("+%d%% (%d/%d)"):format(
			stacks * PLAINSRUNNING_PER_STACK, stacks, PLAINSRUNNING_MAX_STACKS), 1, 1, 1, 1, 1, 1)
	end
	tooltip:AddDoubleLine("Top speed on foot", FormatSpeed(char.topFoot), 1, 1, 1, 1, 1, 1)
	tooltip:AddDoubleLine("Top speed mounted", FormatSpeed(char.topMounted), 1, 1, 1, 1, 1, 1)
	tooltip:AddDoubleLine("Distance travelled", Commas(char.distance) .. " yd", 1, 1, 1, 1, 1, 1)
	if not CanRead((GetUnitSpeed("player"))) then
		tooltip:AddLine("The game is hiding your speed from addons, so only yards per second can be shown "
			.. "and nothing is recorded.", 1, 0.5, 0.3, true)
	end
	tooltip:AddLine("Left-click: change unit. Shift-click: change look. Right-click: options.", 0.6, 0.6, 0.6)
end

local function OnClick(owner, button)
	if button == "RightButton" then
		OpenMenu(owner)
	elseif IsShiftKeyDown() then
		SetStyle(After(STYLE_ORDER, db.style))
	else
		SetUnit(After(UNIT_ORDER, db.unit))
	end
end

frame:SetScript("OnClick", OnClick)
frame:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	FillTooltip(GameTooltip)
	GameTooltip:Show()
end)
frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
frame:SetScript("OnDragStart", function(self)
	if not db.locked then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local point, _, relativePoint, x, y = self:GetPoint()
	db.position = { point, relativePoint, x, y }
end)

SLASH_KODOMETER1 = "/kodometer"
SLASH_KODOMETER2 = "/kodo"
SlashCmdList.KODOMETER = function(message)
	local command = message:lower():match("^%s*(%S*)")
	if command == "%" then command = "percent" end
	if UNITS[command] then
		SetUnit(command)
		Print("showing " .. UNITS[command].name:lower() .. ".")
	elseif STYLES[command] then
		SetStyle(command)
	elseif command == "show" or command == "hide" then
		db.showFrame = command == "show"
		ApplyLayout()
	elseif command == "lock" then
		Toggle("locked")
		Print(db.locked and "locked." or "unlocked; drag to move it.")
	elseif command == "combat" then
		Toggle("hideInCombat")
		Print(db.hideInCombat and "hidden in combat." or "shown in combat.")
	elseif command == "bar" then
		Toggle("showBar")
		Print("Plainsrunning bar " .. (db.showBar and "on" or "off") .. (isTauren and "." or " (tauren only)."))
	elseif command == "reset" then
		ResetPosition()
	else
		Print("units: /kodo percent, second, minute, hour")
		Print("looks: /kodo " .. table.concat(STYLE_ORDER, ", "))
		Print("other: /kodo show, hide, combat, lock, bar, reset")
	end
end

---------------------------------------------------------------------------------------------------
-- Startup

local function WithDefaults(saved, defaults)
	saved = type(saved) == "table" and saved or {}
	for key, value in pairs(defaults) do
		if type(saved[key]) ~= type(value) then saved[key] = value end
	end
	return saved
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_DISABLED") -- entering combat
frame:RegisterEvent("PLAYER_REGEN_ENABLED") -- leaving combat
frame:SetScript("OnEvent", function(self, event)
	if event ~= "PLAYER_LOGIN" then
		inCombat = event == "PLAYER_REGEN_DISABLED"
		if db then ApplyLayout() end
		return
	end
	KodometerDB = WithDefaults(KodometerDB, { unit = "minute", style = "slim", scale = 1, background = true,
		locked = false, showBar = true, showFrame = true, hideInCombat = true })
	KodometerCharDB = WithDefaults(KodometerCharDB, { distance = 0, topFoot = 0, topMounted = 0 })
	db, char = KodometerDB, KodometerCharDB
	if not UNITS[db.unit] then db.unit = "minute" end
	if not STYLES[db.style] then db.style = "slim" end
	inCombat = UnitAffectingCombat("player") -- after a reload in the middle of a fight
	isTauren = select(2, UnitRace("player")) == "Tauren"

	if db.position then
		self:ClearAllPoints()
		self:SetPoint(db.position[1], UIParent, db.position[2], db.position[3], db.position[4])
	end

	-- Titan Panel brings this library. Without a broker display there's nothing to feed.
	local ldb = LibStub and LibStub("LibDataBroker-1.1", true)
	if ldb then
		broker = ldb:NewDataObject("Kodometer", {
			type = "data source", label = "Speed", text = "--", icon = ICON,
			OnClick = OnClick, OnTooltipShow = FillTooltip,
		})
	end

	ApplyLayout()
	Update(0)
	self:SetScript("OnUpdate", OnUpdate)
end)

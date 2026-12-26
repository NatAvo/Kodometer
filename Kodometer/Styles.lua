-- The looks the readout can have. Each style has:
--   name, width, height   height excludes the Plainsrunning bar, which is added below
--   text                  where the speed text goes: { point, x, y }
--   replacesText          true if the style draws the number itself while the speed is readable
--   Build(view)           creates its art once, on a frame of the style's size
--   Animate(view, elapsed, state)   runs every frame
--
-- state.speed is in yards per second, or nil while the game hides it. state.unit is the entry from
-- ns.UNITS, state.maxed is true at full Plainsrunning, and state.travel is "taxi", "swim" or nil.

local _, ns = ...

local ICON = "Interface\\Icons\\Ability_Mount_Kodo_01"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local BASE_SPEED = 7

local styles = {}
ns.STYLES = styles
ns.STYLE_ORDER = { "slim", "dial", "trail", "drums", "story" }

-- Moves a value smoothly towards its target, at the same pace whatever the frame rate.
local function Ease(current, target, elapsed, quickness)
	return current + (target - current) * (1 - math.exp(-quickness * elapsed))
end

local function MakeOval(parent, layer, width, height, r, g, b, a)
	local oval = parent:CreateTexture(nil, layer)
	oval:SetSize(width, height)
	oval:SetColorTexture(r, g, b, a or 1)
	local mask = parent:CreateMaskTexture()
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(oval)
	oval:AddMaskTexture(mask)
	return oval
end

---------------------------------------------------------------------------------------------------
-- Slim: just the number.

styles.slim = { name = "Slim", width = 130, height = 26, text = { "TOP", 0, -4 } }
function styles.slim.Build() end
function styles.slim.Animate() end

---------------------------------------------------------------------------------------------------
-- Dial: a needle gauge from 0% to 250% speed. Beyond that the needle trembles against its peg.

local DIAL_MAX = BASE_SPEED * 2.5
local DIAL_START, DIAL_SWEEP = 210, 240 -- degrees; clockwise from lower left
local DIAL_RADIUS = 44

local function DialPoint(fraction, radius)
	local angle = math.rad(DIAL_START - DIAL_SWEEP * fraction)
	return math.cos(angle) * radius, math.sin(angle) * radius
end

styles.dial = { name = "Dial", width = 108, height = 104, text = { "TOP", 0, -78 } }
function styles.dial.Build(view)
	local face = MakeOval(view, "BACKGROUND", DIAL_RADIUS * 2 + 6, DIAL_RADIUS * 2 + 6, 0.16, 0.11, 0.07)
	face:SetPoint("CENTER", view, "TOP", 0, -52)
	view.face = face

	for step = 0, 10 do -- a tick every 25%
		local major = step % 2 == 0
		local tick = view:CreateLine(nil, "ARTWORK")
		tick:SetThickness(major and 2 or 1)
		local x1, y1 = DialPoint(step / 10, DIAL_RADIUS - (major and 9 or 5))
		local x2, y2 = DialPoint(step / 10, DIAL_RADIUS)
		tick:SetStartPoint("CENTER", face, x1, y1)
		tick:SetEndPoint("CENTER", face, x2, y2)
		if step == 4 then -- normal running speed
			tick:SetColorTexture(1, 0.82, 0)
		elseif step >= 8 then -- epic mount speed and up
			tick:SetColorTexture(0.9, 0.3, 0.2)
		else
			tick:SetColorTexture(0.85, 0.78, 0.65)
		end
	end

	view.needle = view:CreateLine(nil, "OVERLAY")
	view.needle:SetThickness(2.5)
	view.needle:SetStartPoint("CENTER", face, 0, 0)
	MakeOval(view, "OVERLAY", 9, 9, 0.6, 0.5, 0.35):SetPoint("CENTER", face)
	view.displayed, view.clock = 0, 0
end
function styles.dial.Animate(view, elapsed, state)
	local target = state.speed or 0
	view.displayed = Ease(view.displayed, math.min(target / DIAL_MAX, 1), elapsed, 6)
	local fraction = view.displayed
	if target > DIAL_MAX then
		view.clock = view.clock + elapsed
		fraction = fraction + math.sin(view.clock * 45) * 0.008
	end
	local x, y = DialPoint(fraction, DIAL_RADIUS - 7)
	view.needle:SetEndPoint("CENTER", view.face, x, y)
	if state.maxed then
		view.needle:SetColorTexture(1, 0.82, 0)
	else
		view.needle:SetColorTexture(0.95, 0.35, 0.2)
	end
end

---------------------------------------------------------------------------------------------------
-- Trail: a kodo trots along, leaving hoofprints that pass at your pace.

local PRINTS, PRINT_GAP = 8, 20 -- an even number, so left and right feet keep alternating
local TRAIL_LENGTH = PRINTS * PRINT_GAP
local TRAIL_PIXELS_PER_YARD = 4

styles.trail = { name = "Trail", width = 200, height = 50, text = { "TOP", 0, -30 } }
function styles.trail.Build(view)
	local ground = CreateFrame("Frame", nil, view)
	ground:SetPoint("TOPLEFT", 5, -4)
	ground:SetPoint("TOPRIGHT", -5, -4)
	ground:SetHeight(26)
	ground:SetClipsChildren(true)
	view.ground = ground

	view.prints = {}
	for i = 1, PRINTS do
		local print = CreateFrame("Frame", nil, ground)
		print:SetSize(8, 8)
		-- Two toes, side by side, pointing the way you're going.
		print.toes = { MakeOval(print, "ARTWORK", 7, 3, 1, 1, 1), MakeOval(print, "ARTWORK", 7, 3, 1, 1, 1) }
		print.toes[1]:SetPoint("CENTER", 0, 2)
		print.toes[2]:SetPoint("CENTER", 0, -2)
		view.prints[i] = print
	end

	view.kodo = view:CreateTexture(nil, "OVERLAY")
	view.kodo:SetSize(24, 24)
	view.kodo:SetTexture(ICON)
	local mask = view:CreateMaskTexture()
	mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(view.kodo)
	view.kodo:AddMaskTexture(mask)
	view.travelled, view.stride = 0, 0
end
function styles.trail.Animate(view, elapsed, state)
	local speed = state.speed or 0
	view.travelled = (view.travelled + speed * TRAIL_PIXELS_PER_YARD * elapsed) % TRAIL_LENGTH
	for i, print in ipairs(view.prints) do
		local behind = (view.travelled + i * PRINT_GAP) % TRAIL_LENGTH
		print:SetPoint("CENTER", view.ground, "RIGHT", -24 - behind, i % 2 == 0 and 5 or -5)
		print:SetAlpha(1 - behind / TRAIL_LENGTH)
		for _, toe in ipairs(print.toes) do
			if state.maxed then
				toe:SetColorTexture(1, 0.82, 0)
			else
				toe:SetColorTexture(0.72, 0.55, 0.36)
			end
		end
	end
	local bounce = 0
	if speed > 0 then
		view.stride = view.stride + speed * elapsed
		bounce = math.abs(math.sin(view.stride)) * 3
	end
	view.kodo:SetPoint("CENTER", view.ground, "RIGHT", -13, bounce - 1)
end

---------------------------------------------------------------------------------------------------
-- Drums: rolling digits, like an old car's odometer.

local DRUMS, DRUM_WIDTH, DRUM_HEIGHT = 6, 17, 22

styles.drums = { name = "Drums", width = 166, height = 32, text = { "TOP", 0, -7 }, replacesText = true }
function styles.drums.Build(view)
	view.drums = {}
	for i = 1, DRUMS do -- 1 is the rightmost digit
		local drum = CreateFrame("Frame", nil, view)
		drum:SetSize(DRUM_WIDTH - 1, DRUM_HEIGHT)
		drum:SetClipsChildren(true)
		drum.back = drum:CreateTexture(nil, "BACKGROUND")
		drum.back:SetAllPoints()
		drum.now = drum:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
		drum.next = drum:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
		view.drums[i] = drum
	end
	view.label = view:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	view.displayed = 0
end
function styles.drums.Animate(view, elapsed, state)
	local unit, readable = state.unit, state.speed ~= nil
	view.label:SetText(readable and unit.label or "")

	local target = readable and math.floor(unit.convert(state.speed) * (unit.tenths and 10 or 1) + 0.5) or 0
	target = math.min(target, 10 ^ DRUMS - 1)
	if unit ~= view.lastUnit then
		view.lastUnit, view.displayed = unit, target -- a new unit isn't a change of speed, so don't roll
		-- Centre however many drums this unit uses.
		local edge = -54 - (DRUMS - unit.drums) * DRUM_WIDTH / 2
		view.label:SetPoint("TOPLEFT", view, "TOPRIGHT", edge + 3, -11)
		for i, drum in ipairs(view.drums) do
			drum:SetPoint("TOPRIGHT", edge - (i - 1) * DRUM_WIDTH, -5)
		end
	end
	view.displayed = Ease(view.displayed, target, elapsed, 7)
	if math.abs(view.displayed - target) < 0.02 then view.displayed = target end

	local turn = view.displayed % 1 -- how far this drum is towards its next digit
	local rest = math.floor(view.displayed)
	for i, drum in ipairs(view.drums) do
		drum:SetShown(readable and i <= unit.drums)
		local digit = rest % 10
		drum.now:SetText(digit)
		drum.next:SetText((digit + 1) % 10)
		drum.now:SetPoint("CENTER", 0, turn * DRUM_HEIGHT)
		drum.next:SetPoint("CENTER", 0, (turn - 1) * DRUM_HEIGHT)
		if i == 1 and unit.tenths then
			drum.back:SetColorTexture(0.55, 0.12, 0.08) -- tenths get the red drum
		else
			drum.back:SetColorTexture(0.08, 0.08, 0.08)
		end
		-- The next drum only turns while this one rolls over from 9 to 0.
		if digit ~= 9 then turn = 0 end
		rest = math.floor(rest / 10)
	end
end

---------------------------------------------------------------------------------------------------
-- Storyteller: your speed, in words.

local TALES = {
	hidden = { "Too swift for the scribes", "The spirits keep this secret" },
	taxi = { "Someone else is doing the work", "Enjoying the view", "Trusting the wyvern" },
	swim = { "Smells of wet kodo", "Hooves were not made for this" },
	-- The first entry whose limit (in % speed) isn't exceeded is used.
	{ limit = 0, "Rooted like a mesa", "Contemplating the grass", "Waiting for the zeppelin" },
	{ limit = 60, "Ambling", "In no hurry at all", "Admiring the flowers" },
	{ limit = 95, "Something is slowing us down", "Trudging onward" },
	{ limit = 115, "Trotting along", "A respectable pace", "Off to see the elders" },
	{ limit = 145, "The plains roll by", "Hooves finding their rhythm" },
	{ limit = 175, "Thundering across the plains", "The herd would be proud" },
	{ limit = 205, "Stampede!", "Small animals, beware" },
	{ limit = math.huge, "Faster than good sense", "The horizon is getting nervous" },
}

local function TaleFor(state)
	if not state.speed then return TALES.hidden end
	if state.travel then return TALES[state.travel] end
	local percent = state.speed / BASE_SPEED * 100
	for _, tale in ipairs(TALES) do
		if percent <= tale.limit then return tale end
	end
end

styles.story = { name = "Storyteller", width = 220, height = 42, text = { "TOP", 0, -21 } }
function styles.story.Build(view)
	view.words = view:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	view.words:SetPoint("TOP", 0, -7)
end
function styles.story.Animate(view, elapsed, state)
	local tale = TaleFor(state)
	if tale == view.tale then
		view.waiting = nil
		return
	end
	-- Let a new pace settle first, so speeding up doesn't flicker through every line.
	if view.tale and view.waiting ~= tale then
		view.waiting, view.waited = tale, 0
	end
	view.waited = (view.waited or 0) + elapsed
	if view.tale and view.waited < 0.4 then return end
	view.tale, view.waiting = tale, nil
	view.words:SetText(tale[math.random(#tale)])
end

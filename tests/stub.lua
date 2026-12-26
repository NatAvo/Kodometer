-- A guess at the parts of the WoW client that Kodometer uses. A pass here doesn't prove it works in game.
local function deny(what) return function() error("secret value: " .. what, 2) end end
SECRET = setmetatable({}, { __add = deny"+", __sub = deny"-", __mul = deny"*", __div = deny"/", __lt = deny"<",
	__le = deny"<=", __index = deny"index", __tostring = deny"tostring" })
function canaccessvalue(v) return not rawequal(v, SECRET) end
local realformat = string.format
string.format = function(f, ...)
	for i = 1, select("#", ...) do if rawequal((select(i, ...)), SECRET) then return SECRET end end
	return realformat(f, ...)
end

local methods = {}
function methods:SetScript(k, f) self.scripts[k] = f end
function methods:SetText(t) self.text = t end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetScale(s) assert(s > 0) self.scale = s end
function methods:GetFrameLevel() return 1 end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:SetEndPoint(_, _, x, y) self.x, self.y = x, y end
function methods:CreateLine() return NewFrame() end
function methods:CreateMaskTexture() return NewFrame() end
function methods:EnableMouse(m) self.mouse = m end
function methods:SetAlpha(a) self.alpha = a end
function methods:SetHeight(h) self.height = h end
function methods:SetShown(s) self.shown = s and true or false end
function methods:IsShown() return self.shown end
function methods:SetValue(v) assert(canaccessvalue(v), "SetValue got a secret"); self.value = v end
function methods:ClearAllPoints() self.point = nil end
function methods:SetPoint(...) self.point = { ... } end
function methods:GetPoint() return "TOP", nil, "TOP", 5, -6 end
function methods:CreateFontString() local f = NewFrame() TEXT = TEXT or f return f end -- the first is the readout's
function methods:CreateTexture() return NewFrame() end
function methods:StartMoving() self.moving = true end
function NewFrame() return setmetatable({ scripts = {}, shown = true, alpha = 1 },
	{ __index = function(_, k) return methods[k] or (k:match("^%u") and function() end) or nil end }) end
function CreateFrame(kind, _, parent) local f = NewFrame() f.parent = parent if kind == "StatusBar" then BAR = f elseif kind == "Button" then FRAME = f elseif parent == FRAME then VIEW = f end return f end

UIParent, SlashCmdList, PRINTED = {}, {}, {}
function print(t) PRINTED[#PRINTED + 1] = t end
TIP = {}
GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() end,
	AddLine = function(_, t) TIP[#TIP + 1] = t end, AddDoubleLine = function(_, l, r) TIP[#TIP + 1] = l .. ": " .. r end }
SPEED, STACKS, RACE, MOUNTED, TAXI, AURAS_SECRET = 0, nil, "Tauren", false, false, false
function GetUnitSpeed() return SPEED, SPEED, SPEED, SPEED end
function UnitRace() return RACE, RACE end
function IsMounted() return MOUNTED end
function UnitOnTaxi() return TAXI end
SWIMMING, SHIFT = false, false
function IsSwimming() return SWIMMING end
function IsShiftKeyDown() return SHIFT end
COMBAT = false
function UnitAffectingCombat() return COMBAT end
function UnitInVehicle() return false end
C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
	if AURAS_SECRET == "error" then error("restricted") end
	return id == 1299038 and STACKS and { applications = STACKS } or nil
end }
C_Secrets = { ShouldSpellAuraBeSecret = function() return AURAS_SECRET and true or false end }
MENU = {}
local root = { CreateTitle = function() end, CreateDivider = function() end }
root.CreateButton = function(_, n, f) MENU[n] = { set = f } return root end
root.CreateRadio = function(_, n, get, set) MENU[n] = { get = get, set = set } end
root.CreateCheckbox = root.CreateRadio
MenuUtil = { CreateContextMenu = function(o, f) f(o, root) end }
local lib = { NewDataObject = function(_, _, o) BROKER = o return o end }
if not NO_LDB then LibStub = function() return lib end end
function Tick(t) FRAME.scripts.OnUpdate(FRAME, t or 0.1) end
function Fight(on) FRAME.scripts.OnEvent(FRAME, on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end
function Login() FRAME.scripts.OnEvent(FRAME, "PLAYER_LOGIN") end

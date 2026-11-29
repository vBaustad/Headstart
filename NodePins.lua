-- Minimap node pins: hover a herb or ore dot on the minimap and it stays there as a pin of ours until you get to
-- it (the owner, 2026-11-20: Find Herbs and Find Minerals take turns, and a dot seen under the one is gone under the
-- other before you can get to it).
--   How a dot is read: the game draws the minimap's dots itself, and no API says where they are (C_Minimap,
--   build 69876's docs). What it does give is the name of what is under the mouse: Blizzard's minimap asks for it
--   every frame the mouse is over it (Minimap_OnUpdate: GameTooltip:SetMinimapMouseover), and
--   C_TooltipInfo.GetMinimapMouseover hands the same lines to us (no secrecy flag in the docs; a secret line is
--   passed over all the same). Where the mouse is from the minimap's middle, at the minimap's yards to its edge
--   (C_Minimap.GetViewRadius; turned by your facing where the minimap turns), is where the node is from you - to
--   within a few yards: a dot is a few pixels across, and a pixel is a couple of yards.
--   What is a node: a herb's node has the herb's name (Peacebloom), or the herb's name after a word (Forever's
--   "Stunted Silverleaf"); an ore's ends in Vein, Deposit or Chunk (Copper Vein, Small Obsidian Chunk). The herbs
--   are the client's own (item class 7, subclass 9 in build 70888, seeds left out); every node name in Questie's
--   Forever object list fits one of the two rules (28 herb nodes, 23 ore). Anything else under the mouse - a party
--   member, a flight master - is left alone. English names: on a client in another language no node is found.
--   Where a pin is kept: on the zone's map (a cave or a town inside it climbs to the zone), so it keeps its place
--   as you walk in and out of one. Gone when you are within REACH yards of it (you got there), after EXPIRE
--   seconds (someone else will have had it, or it has moved on), or with Clear. The same name hovered again near
--   its pin moves the pin. Kept over a reload (YippRouteDB.nodePinList), never more than MAX.
--   Free while off: no hook, frame or ticker until it is on; on, nothing runs per frame until there is a pin to
--   draw (a ticker while there is one) - the hook only listens while the mouse is over the minimap.
--   Account option nodePins (off until turned on: it puts something of ours on the minimap).
local _, YR = ...

local REACH = 12        -- yards: you got to it
local SAME = 20         -- yards: the same node hovered again
local EXPIRE = 900      -- seconds a pin lasts
local MAX = 40          -- pins kept at most
local SIZE = 12         -- a pin's size on the minimap
local DRAW_EVERY = 0.04 -- seconds between drawings while there is a pin
local HOVER_EVERY = 0.1 -- seconds between readings while the mouse is over the minimap

-- The herbs: the client's herb items (item ClassID 7, SubclassID 9; build 70888), seeds left out.
local HERBS = {}
for _, n in ipairs({ "Arthas' Tears", "Black Lotus", "Blindweed", "Blood Scythe", "Bloodvine", "Briarthorn", "Bruiseweed",
    "Death Lotus", "Demonsage", "Dreamfoil", "Earthroot", "Fadeleaf", "Firebloom", "Frilled Lichen", "Ghost Mushroom",
    "Golden Sansam", "Goldthorn", "Grave Moss", "Gromsblood", "Hive Thistle", "Icecap", "Khadgar's Whisker", "Kingsblood",
    "Liferoot", "Mageroyal", "Marefoil", "Mountain Silversage", "Peacebloom", "Plaguebloom", "Purple Lotus", "Rosecap",
    "Silverleaf", "Stranglekelp", "Stranglevine", "Sungrass", "Swiftthistle", "Wild Steelbloom", "Wildvine",
    "Wintersbite" }) do HERBS[n] = true end

local issecret = issecretvalue
local sqrt, cos, sin = math.sqrt, math.cos, math.sin
local part, holder, ticker, hooked
local icons = {}
local lastHover = -100

function YR.NodePinsOn() return YR.Option("nodePins") end

--- What a name under the mouse is: "herb", "ore", or nil.
function YR.NodeKind(name)
    if type(name) ~= "string" or name == "" then return nil end
    if HERBS[name] then return "herb" end
    if name:find(" Vein$") or name:find(" Deposit$") or name:find(" Chunk$") then return "ore" end
    for herb in pairs(HERBS) do
        if #name > #herb + 1 and name:sub(-#herb - 1) == " " .. herb then return "herb" end
    end
    return nil
end

-- A line as plain words: no colours, pictures or atlases.
local function Plain(s)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T[^|]*|t", ""):gsub("|A[^|]*|a", "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- ---------------------------------------------------------------------------
-- Where things are
-- ---------------------------------------------------------------------------
local function List()
    local l = YippRouteDB.nodePinList
    if type(l) ~= "table" then
        l = {}
        YippRouteDB.nodePinList = l
    end
    return l
end

-- The zone you are in, as a map: a cave's or a town's map climbs to its zone; a dungeon has none.
local ZONE = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
local DUNGEON = (Enum and Enum.UIMapType and Enum.UIMapType.Dungeon) or 4
local function ZoneMap()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo) then return nil end
    local id = C_Map.GetBestMapForUnit("player")
    for _ = 1, 6 do
        local info = id and C_Map.GetMapInfo(id)
        if type(info) ~= "table" or info.mapType == DUNGEON then return nil end
        if info.mapType == ZONE or not info.parentMapID or info.parentMapID == 0 then return id end
        id = info.parentMapID
    end
    return nil
end

-- You on that map (0-1), and the map's size in yards; nil where either can't be had.
local function Here(zone)
    local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(zone, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    if not (x and y) or (x == 0 and y == 0) then return nil end
    local ok, w, h = pcall(C_Map.GetMapWorldSize, zone)
    if not (ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0) then return nil end
    return x, y, w, h
end

-- The minimap: yards a unit of it, and your facing where it turns with you (else nil).
local function Scale()
    local mm = _G.Minimap
    local half = mm and mm:GetWidth() / 2
    local yards = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius()
    if not (half and half > 0 and type(yards) == "number" and yards > 0) then return nil end
    local turns = C_CVar and C_CVar.GetCVarBool and C_CVar.GetCVarBool("rotateMinimap")
    local facing = turns and GetPlayerFacing() or nil
    if turns and type(facing) ~= "number" then return nil end       -- (it turns, and we can't tell how far)
    return yards / half, facing
end

-- ---------------------------------------------------------------------------
-- Drawing the pins
-- ---------------------------------------------------------------------------
local function Icon(i)
    local t = icons[i]
    if t then return t end
    local f = CreateFrame("Frame", nil, holder)
    f:SetSize(SIZE, SIZE)
    f.ring = f:CreateTexture(nil, "BACKGROUND")
    f.ring:SetPoint("CENTER")
    f.ring:SetSize(SIZE + 4, SIZE + 4)
    f.ring:SetTexture(YR.Style and YR.Style.ART and (YR.Style.ART .. "circle") or "Interface\\Common\\Indicator-Gray")
    f.ring:SetVertexColor(0, 0, 0, 0.85)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetAllPoints()
    if f.icon.SetMask then f.icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    icons[i] = f
    return f
end

local KIND_ICON = { herb = 2383, ore = 2580 }      -- Find Herbs' and Find Minerals' own icons
local FALLBACK = { herb = 133939, ore = 136025 }
local function Texture(kind)
    local id = KIND_ICON[kind]
    local tex = id and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
    return tex or FALLBACK[kind] or 134400
end

local function HideFrom(n)
    for i = n, #icons do icons[i]:Hide() end
end

local function StopDrawing()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local Draw
local function StartDrawing()
    if not ticker and part and part.on and #List() > 0 then ticker = C_Timer.NewTicker(DRAW_EVERY, function() Draw() end) end
end

function Draw()
    local list = List()
    local now = time()
    for k = #list, 1, -1 do
        if now - (tonumber(list[k].t) or 0) > EXPIRE then table.remove(list, k) end
    end
    if #list == 0 then
        HideFrom(1)
        StopDrawing()
        return
    end
    local zone = ZoneMap()
    local px, py, w, h
    if zone then px, py, w, h = Here(zone) end
    local ypu, facing = Scale()
    if not (px and ypu and holder) then HideFrom(1) return end
    local half = _G.Minimap:GetWidth() / 2 - SIZE / 2
    -- (GetMinimapShape is not the game's: an addon that makes the minimap square defines it)
    local shape = _G.GetMinimapShape
    local square = type(shape) == "function" and shape() == "SQUARE"
    local c, s = facing and cos(facing), facing and sin(facing)
    local n = 0
    for k = #list, 1, -1 do
        local p = list[k]
        if p.map == zone then
            local east, north = (p.x - px) * w, (py - p.y) * h
            if east * east + north * north <= REACH * REACH then
                table.remove(list, k)                   -- you got to it
            else
                if facing then east, north = east * c + north * s, north * c - east * s end
                local sx, sy = east / ypu, north / ypu
                local inside = square and (math.abs(sx) <= half and math.abs(sy) <= half) or (sx * sx + sy * sy <= half * half)
                if inside then
                    n = n + 1
                    local f = Icon(n)
                    f:ClearAllPoints()
                    f:SetPoint("CENTER", _G.Minimap, "CENTER", sx, sy)
                    f.icon:SetTexture(Texture(p.kind))
                    f:Show()
                end
            end
        end
    end
    HideFrom(n + 1)
    if #list == 0 then StopDrawing() end
end

-- ---------------------------------------------------------------------------
-- Reading what is under the mouse
-- ---------------------------------------------------------------------------
local function Add(name, kind, zone, x, y, w, h)
    local list = List()
    for _, p in ipairs(list) do
        if p.name == name and p.map == zone and ((p.x - x) * w) ^ 2 + ((p.y - y) * h) ^ 2 <= SAME * SAME then
            p.x, p.y, p.t = x, y, time()
            return
        end
    end
    list[#list + 1] = { map = zone, x = x, y = y, name = name, kind = kind, t = time() }
    while #list > MAX do table.remove(list, 1) end
end

--- One reading: the nodes under the mouse, pinned where the mouse is. Returns how many were pinned.
function YR.NodePinsHover()
    if not (part and part.on) then return 0 end
    local data = C_TooltipInfo and C_TooltipInfo.GetMinimapMouseover and C_TooltipInfo.GetMinimapMouseover()
    if type(data) ~= "table" or type(data.lines) ~= "table" then return 0 end
    local found = {}
    for _, line in ipairs(data.lines) do
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and not (issecret and issecret(text)) then
            for piece in text:gsub("|n", "\n"):gmatch("[^\n]+") do
                local name = Plain(piece)
                local kind = YR.NodeKind(name)
                if kind then found[#found + 1] = { name, kind } end
            end
        end
    end
    if #found == 0 then return 0 end
    local zone = ZoneMap()
    if not zone then return 0 end
    local px, py, w, h = Here(zone)
    local ypu, facing = Scale()
    if not (px and ypu) then return 0 end
    local mm = _G.Minimap
    local scale = mm:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local mx, my = mm:GetCenter()
    if not (cx and mx and scale and scale > 0) then return 0 end
    local east, north = (cx / scale - mx) * ypu, (cy / scale - my) * ypu
    if facing then
        local c, s = cos(facing), sin(facing)
        east, north = east * c - north * s, east * s + north * c
    end
    if east * east + north * north <= REACH * REACH then return 0 end      -- (you are at it already)
    local x, y = px + east / w, py - north / h
    for _, f in ipairs(found) do Add(f[1], f[2], zone, x, y, w, h) end
    StartDrawing()
    Draw()
    return #found
end

local function Hook()
    if hooked or not (GameTooltip and GameTooltip.SetMinimapMouseover) then return end
    hooked = true
    -- Blizzard's minimap calls this every frame while the mouse is over it: read a few times a second
    hooksecurefunc(GameTooltip, "SetMinimapMouseover", function()
        if not (part and part.on) or GetTime() - lastHover < HOVER_EVERY then return end
        lastHover = GetTime()
        YR.NodePinsHover()
    end)
end

-- ---------------------------------------------------------------------------
-- On, off, clear
-- ---------------------------------------------------------------------------
--- How many pins there are now.
function YR.NodePinsCount() return #List() end

--- Every pin gone.
function YR.NodePinsClear()
    wipe(List())
    HideFrom(1)
    StopDrawing()
end

-- A pin saved by an older version or written by hand: kept only when it is whole.
local function Clean()
    local list, kept = List(), {}
    for _, p in ipairs(list) do
        if type(p) == "table" and type(p.map) == "number" and type(p.x) == "number" and type(p.y) == "number"
                and type(p.name) == "string" and (p.kind == "herb" or p.kind == "ore") and type(p.t) == "number" then
            kept[#kept + 1] = p
        end
    end
    while #kept > MAX do table.remove(kept, 1) end
    YippRouteDB.nodePinList = kept
end

function YR.StartNodePins()
    -- off: what was kept goes, so it isn't carried along unused
    if not YR.OptionSet("nodePins") then YippRouteDB.nodePinList = nil end
    part = YR.Part(YR.NodePinsOn, nil, nil, {
        start = function()
            Clean()
            if not holder then
                holder = CreateFrame("Frame", nil, _G.Minimap)
                holder:SetAllPoints()
                holder:SetFrameLevel((_G.Minimap:GetFrameLevel() or 0) + 5)
            end
            holder:Show()
            Hook()
            StartDrawing()
            Draw()
        end,
        stop = function()
            StopDrawing()
            if holder then holder:Hide() end
        end,
    })
end

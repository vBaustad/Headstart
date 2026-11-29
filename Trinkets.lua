-- Trinkets and gear sets, for levelling.
--   * Two trinket buttons on screen. Click one for the trinkets in your bags and click one of those to
--     put it in that slot; right-click a button to use the trinket in it. A click, not a hover: a list
--     that opens whenever the mouse goes past is in the way.
--   (Swap trinkets for me - by an order of your own - and the swaps when mounted or swimming were here too, until
--   2026-11-18: the owner had them taken out. Every change of trinket is yours now.)
--   * Gear sets: the game's own equipment sets, on keys (Key Bindings > AddOns > Headstart) and on
--     /headstart gear <name or number>.
-- Trinkets and armor can't be changed in a fight (only weapons can): a swap asked for in one happens
-- the moment it ends.
--   How the buttons look and behave (all account options, each as it was unless set): trinketBarSize
--   (a button's side, 38), trinketBarGap (6), trinketBarAlpha (1), trinketBarVertical, trinketBarShow
--   ("combat" / "nocombat"; anything else: always), trinketBarNumbers (the cooldown's seconds, on unless
--   turned off), trinketBarTips (on unless turned off), trinketBarLeft ("use": left-click uses and
--   right-click lists; anything else the other way round), trinketFlyHover (the list opens when the
--   mouse rests on a button), trinketFlyDir ("down" / "left" / "right"; anything else: up).
--   Account options (YippRouteDB, Settings, QoL, Trinkets & sets): trinketBar, trinketBarLocked, trinketBarCount (on
--   unless turned off), trinketBarPos.
local ADDON, YR = ...

local SLOTS = { 13, 14 }
local pending = {}             -- [slot] = item ID to put on when the fight ends

-- Something was asked for in a fight (a trinket, a gear set, the bar shown or laid out): the end of the
-- fight is listened for from then until it comes, and at no other time. On a frame of its own, made
-- the first time it's needed: the gear set keys work with the bar and every swap off.
local waiter
local function FightOver() YR.TrinketAfterFight() end
local function Wait()
    if not waiter then
        waiter = CreateFrame("Frame")
        waiter:SetScript("OnEvent", FightOver)
    end
    waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function Worn(slot) return GetInventoryItemID("player", slot) end

-- An item is a trinket or it isn't, for good: asked once per item.
local trinket = {}
local function IsTrinket(id)
    local known = trinket[id]
    if known == nil then
        local _, _, _, loc = C_Item.GetItemInfoInstant(id)
        known = loc == "INVTYPE_TRINKET"
        trinket[id] = known
    end
    return known
end

-- The bags are walked once for everything that asks where an item is, and how many trinkets are in
-- them: the answer is kept until the bags or your gear change. The game says when they do, and that
-- is listened for while the bar is on (`watching`). With it off nobody tells us, so the answer is good for the one
-- moment only (a second walk in the same moment is still saved).
local where, bagTrinkets, walked, walkedAt = {}, 0, false, -1
local watching = false

local function Bags()
    if walked and (watching or walkedAt == GetTime()) then return end
    walked, walkedAt = true, GetTime()
    for k in pairs(where) do where[k] = nil end
    bagTrinkets = 0
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not where[id] then
                where[id] = bag * 1000 + slot
                if IsTrinket(id) then bagTrinkets = bagTrinkets + 1 end
            end
        end
    end
end

--- Can't change gear right now: a fight, a cast, dead, or something on the cursor.
local function Busy()
    return InCombatLockdown() or UnitIsDeadOrGhost("player") or (UnitCastingInfo and UnitCastingInfo("player"))
        or (UnitChannelInfo and UnitChannelInfo("player")) or (GetCursorInfo and GetCursorInfo())
end

--- What waits to go on in a slot when the fight ends (an item ID), or nil.
function YR.TrinketQueued(slot) return pending[slot] end

--- Put this item in this slot: now, or when the fight ends.
function YR.TrinketEquip(id, slot)
    if not id then return end
    if Worn(slot) == id then pending[slot] = nil return end
    if InCombatLockdown() then
        -- gear can't be changed in a fight: it waits, and goes on the moment the fight ends. Said once,
        -- and shown on the slot's button (Paint), so you know the click was taken.
        if pending[slot] ~= id then
            pending[slot] = id
            local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or "that trinket"
            YR.Print(("%s will be equipped (%s slot) when the fight ends."):format(name, slot == 13 and "top" or slot == 14 and "bottom" or "its"))
        end
        Wait()
        return
    end
    if Busy() then
        pending[slot] = id
        -- (asked again whatever has happened since: if a fight began meanwhile, the branch above keeps it
        -- for the fight's end. Left alone in a fight, it was never put on at all - the Carrot stayed on.)
        C_Timer.After(1, function() if pending[slot] == id then YR.TrinketEquip(id, slot) end end)
        return
    end
    pending[slot] = nil
    local fn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if fn then fn(id, slot) end
end

-- ---------------------------------------------------------------------------
-- Gear sets: the game's own equipment sets
-- ---------------------------------------------------------------------------
local wantSet         -- a set asked for in a fight

--- The game's equipment sets, in its order: { { id, name } }.
function YR.GearSets()
    local out = {}
    local api = C_EquipmentSet
    if not (api and api.GetEquipmentSetIDs) then return out end
    for _, id in ipairs(api.GetEquipmentSetIDs() or {}) do
        local name = api.GetEquipmentSetInfo(id)
        if name then out[#out + 1] = { id = id, name = name } end
    end
    return out
end

--- Put on a set, by its number in the list or its name. In a fight: when it ends.
function YR.UseGearSet(which)
    local sets, pick = YR.GearSets(), nil
    local n = tonumber(which)
    if n then pick = sets[n] else
        for _, s in ipairs(sets) do if s.name:lower() == tostring(which or ""):lower() then pick = s end end
    end
    if not pick then
        YR.Print(#sets == 0 and "no equipment sets yet: make them in the character window's equipment manager."
            or ("no set %s. You have: %s."):format(tostring(which), (function()
                local names = {}
                for i, s in ipairs(sets) do names[#names + 1] = i .. " " .. s.name end
                return table.concat(names, ", ")
            end)()))
        return
    end
    if InCombatLockdown() then
        wantSet = pick.name
        YR.Print(("%s will be equipped when the fight ends."):format(pick.name))
        Wait()
        return
    end
    wantSet = nil
    C_EquipmentSet.UseEquipmentSet(pick.id)
    YR.Print(("equipment set: %s."):format(pick.name))
end

function Headstart_GearSet(n) YR.UseGearSet(n) end
BINDING_NAME_HEADSTART_GEARSET1 = "Equipment set 1"
BINDING_NAME_HEADSTART_GEARSET2 = "Equipment set 2"
BINDING_NAME_HEADSTART_GEARSET3 = "Equipment set 3"
BINDING_NAME_HEADSTART_GEARSET4 = "Equipment set 4"
BINDING_NAME_HEADSTART_GEARSET5 = "Equipment set 5"

-- ---------------------------------------------------------------------------
-- The buttons
-- ---------------------------------------------------------------------------
local bar, flyout
local buttons = {}

--- How the buttons look and behave, as set: read by the bar here and by the preview in Settings.
function YR.TrinketLook()
    local db = YippRouteDB
    local show = db.trinketBarShow
    local dir = db.trinketFlyDir
    return {
        size = math.max(24, math.min(64, tonumber(db.trinketBarSize) or 38)),
        gap = math.max(0, math.min(24, tonumber(db.trinketBarGap) or 6)),
        alpha = math.max(0.2, math.min(1, tonumber(db.trinketBarAlpha) or 1)),
        vertical = db.trinketBarVertical == true,
        show = (show == "combat" or show == "nocombat") and show or "always",
        numbers = db.trinketBarNumbers ~= false,
        tips = db.trinketBarTips ~= false,
        left = db.trinketBarLeft == "use" and "use" or "list",
        hover = db.trinketFlyHover == true,
        dir = (dir == "down" or dir == "left" or dir == "right") and dir or "up",
    }
end

--- A button under the mouse lights up: its edge in the accent colour and a soft fill over the icon - all there is
--- to see with tooltips off (the owner, 2026-11-13: "hover can just have a box glow"). The fill is made the first
--- time a button lights. b.edges: its border (S.Border).
function YR.TrinketGlow(b, on)
    local S = YR.Style
    if on and not b.glow then
        b.glow = b:CreateTexture(nil, "OVERLAY", nil, 1)
        b.glow:SetAllPoints(b.icon)
        b.glow:SetColorTexture(unpack(S.C.accentD))
    end
    if b.glow then b.glow:SetShown(on and true or false) end
    if b.edges then b.edges:Color(on and S.C.accent or S.C.lineHi) end
end

--- Where a list of `w` by `h` goes beside the button it belongs to, for the direction chosen.
function YR.TrinketFlyPlace(list, button, dir)
    list:ClearAllPoints()
    if dir == "down" then list:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -6)
    elseif dir == "left" then list:SetPoint("TOPRIGHT", button, "TOPLEFT", -6, 0)
    elseif dir == "right" then list:SetPoint("TOPLEFT", button, "TOPRIGHT", 6, 0)
    else list:SetPoint("BOTTOMLEFT", button, "TOPLEFT", 0, 6) end
end

-- The buttons' faces. Cooldown events come several to a cast: they touch only the cooldown swipe, and
-- only when the cooldown is a different one (setting the same one again restarts the sweep). Icons
-- follow your gear. Nothing is done while the bar isn't on screen.
local function Paint(cooldownsOnly)
    if not bar or not bar:IsShown() then return end
    for _, s in ipairs(SLOTS) do
        local b = buttons[s]
        if not cooldownsOnly then
            local tex = GetInventoryItemTexture("player", s)
            b.icon:SetTexture(tex or "Interface\\PaperDoll\\UI-PaperDoll-Slot-Trinket")
            b.icon:SetDesaturated(tex == nil)
            -- what waits for the fight to end, small in the corner
            local queued = pending[s]
            if queued then
                local _, _, _, _, icon = C_Item.GetItemInfoInstant(queued)
                b.queued:SetTexture(icon)
            end
            b.queued:SetShown(queued ~= nil)
        end
        local start, duration = GetInventoryItemCooldown("player", s)
        local secret = issecretvalue and (issecretvalue(start) or issecretvalue(duration))
        if b.cd and b.cd.SetCooldown and not secret then
            local on = start and duration and duration > 1.5
            if not on then start, duration = 0, 0 end
            if rawget(b, "cdStart") ~= start or rawget(b, "cdLength") ~= duration then
                b.cdStart, b.cdLength = start, duration
                if on then b.cd:SetCooldown(start, duration) else b.cd:Clear() end
            end
        end
    end
end
YR.TrinketPaint = function() Paint() end
--- The bags changed without the game saying so (the tests' bags do): look again.
function YR.TrinketBagsChanged() walked = false end

local function CloseFlyout() if flyout then flyout:Hide() end end

local function OpenFlyout(slot)
    if flyout and flyout:IsShown() and flyout.slot == slot then CloseFlyout() return end
    local S = YR.Style
    if not flyout then
        flyout = CreateFrame("Frame", "HeadstartTrinketFlyout", UIParent)
        flyout:SetFrameStrata("DIALOG")
        S.Fill(flyout, S.C.window)
        S.Border(flyout, S.C.lineHi)
        flyout.items = {}
        flyout.hint = S.Text(flyout, 11, S.C.muted)
        flyout.hint:SetPoint("BOTTOMLEFT", 8, 6)
        flyout.hint:SetText("Click: wear")
        if _G.UISpecialFrames then table.insert(UISpecialFrames, "HeadstartTrinketFlyout") end
    end
    flyout.slot = slot
    local list = {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for bs = 1, C_Container.GetContainerNumSlots(bag) do
            local id = C_Container.GetContainerItemID(bag, bs)
            if id and IsTrinket(id) then
                local seen = false
                for _, v in ipairs(list) do if v == id then seen = true end end
                if not seen then list[#list + 1] = id end
            end
        end
    end
    for i, id in ipairs(list) do
        local b = flyout.items[i]
        if not b then
            b = CreateFrame("Button", nil, flyout)
            b:SetSize(36, 36)
            b:SetPoint("TOPLEFT", 8 + (i - 1) % 6 * 40, -8 - math.floor((i - 1) / 6) * 40)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetAllPoints()
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.id)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b:SetScript("OnClick", function(self)
                YR.TrinketEquip(self.id, flyout.slot)
                CloseFlyout()
                Paint()
            end)
            flyout.items[i] = b
        end
        b.id = id
        b.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(id))
        b:Show()
    end
    for i = #list + 1, #flyout.items do flyout.items[i]:Hide() end
    local cols = math.max(1, math.min(6, #list))
    flyout:SetSize(math.max(250, 16 + cols * 40), 30 + math.max(1, math.ceil(#list / 6)) * 40)
    if #list == 0 then flyout.hint:SetText("No other trinkets in your bags") else
        flyout.hint:SetText("Click: wear") end
    local look = YR.TrinketLook()
    YR.TrinketFlyPlace(flyout, buttons[slot], look.dir)
    -- opened by the mouse resting on a button: it goes when the mouse has left both for a moment
    -- (looked at only while the list is up)
    flyout.away = 0
    flyout:SetScript("OnUpdate", look.hover and function(self, elapsed)
        local b = buttons[self.slot]
        if self:IsMouseOver() or (b and b:IsMouseOver()) then self.away = 0 return end
        self.away = self.away + elapsed
        if self.away > 0.35 then self:Hide() end
    end or nil)
    flyout:Show()
end
YR.TrinketFlyout = OpenFlyout

-- Dragging the bar. It holds the two secure buttons, which makes the bar itself protected: moving it
-- is not allowed in a fight. A drag is only stopped if we started it (the stop comes after any
-- press-and-move on a button, locked bar or not), never in a fight, and a drag under way when a fight
-- starts is ended as it starts (PLAYER_REGEN_DISABLED comes just before the lock).
local moving = false
local function StartDrag()
    if YR.Option("trinketBarLocked") or InCombatLockdown() or not bar then return end
    moving = true
    bar:StartMoving()
end
--- true when a move of ours was stopped (and where the bar is can be kept)
local function StopDrag()
    if not moving then return false end
    moving = false
    if InCombatLockdown() then return false end
    bar:StopMovingOrSizing()
    return true
end

local function Build()
    if bar or InCombatLockdown() then return end
    local S = YR.Style
    bar = CreateFrame("Frame", "HeadstartTrinketBar", UIParent)
    bar:SetSize(86, 40)
    local p = YippRouteDB.trinketBarPos
    if p then bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p[1], p[2]) else bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180) end
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    -- shown by the game itself (only in a fight, or only out of one): its faces as things are now - what
    -- changed while it was out of sight wasn't drawn - and its list gone with it
    bar:SetScript("OnShow", function() YR.TrinketPaint() end)
    bar:SetScript("OnHide", function() if flyout then flyout:Hide() end end)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", StartDrag)
    bar:SetScript("OnDragStop", function(self)
        if not StopDrag() then return end
        YippRouteDB.trinketBarPos = { math.floor(self:GetLeft() + 0.5), math.floor(self:GetTop() - UIParent:GetTop() + 0.5) }
    end)
    for i, s in ipairs(SLOTS) do
        -- secure, so right-click can use the trinket (an addon may not use items any other way)
        local b = CreateFrame("Button", "HeadstartTrinket" .. s, bar, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyUp")
        -- with the game's "cast on key down" on, a secure button only acts on the press, and this one
        -- hears the release: said here that it acts on the release, or a right-click did nothing
        b:SetAttribute("useOnKeyDown", false)
        b:RegisterForDrag("LeftButton")
        b.edges = S.Border(b, S.C.lineHi)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cd:SetAllPoints(b.icon)
        b.queued = b:CreateTexture(nil, "OVERLAY", nil, 2)
        b.queued:SetPoint("BOTTOMLEFT", 2, 2)
        b.queued:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.queued:Hide()
        b:SetScript("PostClick", function(_, which)
            local left = YR.TrinketLook().left == "list"
            if which == (left and "LeftButton" or "RightButton") then OpenFlyout(s) end
        end)
        b:SetScript("OnDragStart", StartDrag)
        b:SetScript("OnDragStop", function() bar:GetScript("OnDragStop")(bar) end)
        b:SetScript("OnEnter", function(self)
            local look = YR.TrinketLook()
            YR.TrinketGlow(self, true)
            if look.hover and not (flyout and flyout:IsShown() and flyout.slot == s) then OpenFlyout(s) end
            if not look.tips then return end
            GameTooltip:SetOwner(self, look.dir == "up" and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
            if GetInventoryItemID("player", s) then GameTooltip:SetInventoryItem("player", s) else GameTooltip:AddLine("No trinket") end
            GameTooltip:AddLine(look.left == "list" and "Click: your other trinkets  ·  Right-click: use"
                or "Click: use  ·  Right-click: your other trinkets", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            YR.TrinketGlow(self, false)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        buttons[s] = b
    end
    Paint()
end

--- The buttons on screen or not (only out of a fight: they're secure).
--- Which buttons show: both, or (trinketBarCount, on unless turned off) one per trinket you have - worn
--- or in your bags - so none with no trinkets, one with one (in the slot it's in, else the top), both
--- with two or more. One you own but don't wear keeps its button: that's the way to put it on.
local BOTH, TOP, BOTTOM, NONE = { 13, 14 }, { 13 }, { 14 }, {}      -- read, not changed

function YR.TrinketSlotsShown()
    if not YR.Option("trinketBarCount") then return BOTH end
    Bags()
    local a, b = Worn(13), Worn(14)
    -- a worn trinket that's also in the bags (two of the same) is one trinket
    local have = bagTrinkets
    if a and not where[a] then have = have + 1 end
    if b and b ~= a and not where[b] then have = have + 1 end
    if have >= 2 then return BOTH end
    if have == 1 then return (b and not a) and BOTTOM or TOP end
    return NONE
end

local relayout = false       -- the count changed in a fight: the secure buttons wait for it to end
local laid, laidAs           -- which buttons show now (one of BOTH, TOP, BOTTOM, NONE), and in what look
local driven                 -- the game shows and hides the bar by itself (in a fight, or out of one)
local function Layout()
    if not bar then return end
    if InCombatLockdown() then
        relayout = true
        Wait()
        return
    end
    relayout = false
    local shown = YR.TrinketSlotsShown()
    local look = YR.TrinketLook()
    local as = look.size * 1000 + look.gap * 8 + (look.vertical and 4 or 0) + (look.left == "use" and 2 or 0) + (look.numbers and 1 or 0)
    -- the buttons are sized and moved only when which of them show, or their look, changes (this runs
    -- on every bag change)
    if laid ~= shown or laidAs ~= as then
        laid, laidAs = shown, as
        local pitch = look.size + look.gap
        for i, s in ipairs(shown) do
            buttons[s]:ClearAllPoints()
            if look.vertical then buttons[s]:SetPoint("TOP", 0, -(i - 1) * pitch - 2)
            else buttons[s]:SetPoint("LEFT", (i - 1) * pitch + 2, 0) end
        end
        local long = math.max(1, #shown) * pitch - look.gap + 4
        if look.vertical then bar:SetSize(look.size + 2, long) else bar:SetSize(long, look.size + 2) end
        for _, s in ipairs(SLOTS) do
            local b = buttons[s]
            b:SetSize(look.size, look.size)
            b:SetShown(s == shown[1] or s == shown[2])
            -- which click uses the trinket (the other lists your trinkets: PostClick)
            local use, list = look.left == "use" and "1" or "2", look.left == "use" and "2" or "1"
            b:SetAttribute("type" .. list, nil)
            b:SetAttribute("item" .. list, nil)
            b:SetAttribute("type" .. use, "item")
            b:SetAttribute("item" .. use, tostring(s))
            if b.cd and b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(not look.numbers) end
            b.queued:SetSize(math.floor(look.size * 0.47), math.floor(look.size * 0.47))
        end
    end
    bar:SetAlpha(look.alpha)
    -- Shown always, or only in a fight, or only out of one. The buttons are secure, so in a fight it
    -- is the game that shows and hides them (a state driver), set up here out of one. Unlocked, the
    -- bar always shows: it is unlocked to be dragged.
    local on = YR.Option("trinketBar") and #shown > 0
    local when = (on and look.show ~= "always" and YR.Option("trinketBarLocked")) and look.show or nil
    if RegisterStateDriver and UnregisterStateDriver then
        if when ~= driven then
            if driven then UnregisterStateDriver(bar, "visibility") end
            driven = when
            if when then RegisterStateDriver(bar, "visibility", when == "combat" and "[combat] show; hide" or "[combat] hide; show") end
        end
    end
    if not driven then bar:SetShown(on) end
    if #shown == 0 then CloseFlyout() end
end
YR.TrinketLayout = Layout
--- Where the buttons stand now, kept (Arrange.lua moved them: a drag of their own keeps it itself).
function YR.TrinketSavePosition()
    if not bar or InCombatLockdown() then return false end
    local left, top = bar:GetLeft(), bar:GetTop()
    if not (left and top) then return false end
    YippRouteDB.trinketBarPos = { math.floor(left + 0.5), math.floor(top - UIParent:GetTop() + 0.5) }
    return true
end
--- Back where they stand on a new install. Out of a fight (the bar is protected in one).
function YR.TrinketResetPosition()
    if InCombatLockdown() then YR.Print("the trinket buttons can't be moved in combat.") return false end
    YippRouteDB.trinketBarPos = nil
    if bar then
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
    end
    return true
end
--- After a setting of the buttons changed: as they are now (in a fight: when it ends).
function YR.TrinketApply()
    if bar then Layout() Paint() end
end

local showLater = false      -- the bar was to be shown or hidden in a fight: done when it ends
function YR.ShowTrinketBar(on)
    if InCombatLockdown() then
        showLater = true
        Wait()
        return
    end
    showLater = false
    if on and not bar then Build() end
    if bar then
        if not on and driven and UnregisterStateDriver then UnregisterStateDriver(bar, "visibility") driven = nil end
        -- (shown only in a fight, or only out of one: the game shows and hides it, and Layout leaves it be)
        if not driven then bar:SetShown(on and true or false) end
        Layout()
    end
    if not on then CloseFlyout() end
end

--- The fight ended: everything that waited for it (see Wait).
function YR.TrinketAfterFight()
    if waiter then waiter:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    if showLater then YR.ShowTrinketBar(YR.Option("trinketBar")) end
    if relayout then Layout() end
    for slot, id in pairs(pending) do YR.TrinketEquip(id, slot) end
    if wantSet then YR.UseGearSet(wantSet) end
    Paint()
end

-- Free while off (YR.Part, Core.lua). Two parts, both on only while the bar is:
--   a loading screen, a fight starting (a drag and the list are ended) and the cooldowns;
--   the bags and your gear changing (where your trinkets are, and how many buttons show).
-- (A third ticked once a second for the swaps, until they were taken out on 2026-11-18.)
local function BarOn() return YR.Option("trinketBar") end

local function OnBarEvent(_, event)
    if event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN" then Paint(true) return end
    if event == "PLAYER_REGEN_DISABLED" then
        if StopDrag() and bar then
            YippRouteDB.trinketBarPos = { math.floor(bar:GetLeft() + 0.5), math.floor(bar:GetTop() - UIParent:GetTop() + 0.5) }
        end
        CloseFlyout()
        return
    end
    YR.ShowTrinketBar(YR.Option("trinketBar"))          -- entering the world
    Paint()
end
local function BarShow()
    YR.ShowTrinketBar(true)
    Paint()
end
local function BarHide() YR.ShowTrinketBar(false) end

local function OnChange(_, event, slot)
    walked = false
    if not bar then return end
    -- gear that isn't a trinket: where your trinkets are may have moved in the bags (walked again when
    -- next asked), but no button of ours changes
    if event == "PLAYER_EQUIPMENT_CHANGED" and type(slot) == "number" and slot ~= 13 and slot ~= 14 then return end
    Layout()
    Paint()
end
local function WatchStart() watching, walked = true, false end
local function WatchStop() watching, walked = false, false end

local started
function YR.StartTrinkets()
    if started then return end
    started = true
    YR.Part(BarOn, { "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN" },
        OnBarEvent, { start = BarShow, stop = BarHide, again = BarShow })
    YR.Part(BarOn, { "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED" }, OnChange, { start = WatchStart, stop = WatchStop })
end

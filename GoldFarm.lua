-- Gold farm: what a farming session earns an hour. Every item you loot or make is priced with
-- TradeSkillMaster's data - or the vendor's price, without TSM or where a vendor pays more - and the money
-- you loot is added. A small box shows gold an hour, the total, where it came from and the best items,
-- with Pause and Reset on it.
--   Where it comes from: the game's own chat lines, read with patterns made from its own sentences (any
--   language): "You receive loot" (gathering and fishing too) and "You create" for items, "You loot" and
--   "Your share of the loot" for money (LootFeed.lua reads those). "You receive item" is left out: that is
--   the mailbox, the auction house, a vendor or a quest - bought or sent, not farmed. A line the game keeps
--   secret (chat can be, in instances) is passed over.
--   What you make counts less what went into it: the bags are counted at each change while the mode is on,
--   and what left them as an item was made is its materials, priced the same way. Ore smelted into bars is
--   the bars' worth once, not ore and bars both, and meat bought and cooked counts as the profit. The same for
--   what you open (a clam, a lockbox: the bags say which): once what came out of it is looted, it no longer
--   counts itself - a clam and its meat are the meat's worth, not both.
--   Prices are asked as the box is drawn (and kept a minute), so another price setting or a fresh scan
--   reaches the whole session: what is kept is how many of each, never a price.
--   The clock runs while the mode is on and not paused. Time logged out is not counted, nor is time after
--   a crash (the clock is folded at the last second it was seen running).
--   Closed (the box's X), or turned off any other way, the session ends: it goes into the log, priced as it is
--   then, and the next one starts from naught. Reset does the same and goes straight on with a new one. The log
--   (goldFarmLog: the newest LOG_MAX sessions, each { t, secs, total, loot, money, made, name, items }) has a
--   window of its own: Loot & gold farm, or /headstart farm log.
--   Free while off: nothing is listened for, the bags aren't counted and no frame is made until it is on.
--   Account options (YippRouteDB; Headstart, QoL, Loot): goldFarm (off until turned on), goldFarmPrice
--   (TSM's price, PRICES below; "recent" unless set), goldFarmLines (best items listed, 5), goldFarmPos
--   (where the box stands; set in Arrange). Per character: goldFarmRuns[GUID] = { secs, from (time() since
--   the clock last started), seen, paused, money, loot = { [itemID] = n }, made, used, opened (the same) }.
local ADDON, YR = ...

local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local issecret = issecretvalue
local part, box, run
local LOOT, MADE                -- the sentences' patterns, made the first time they are needed
local have, now = nil, {}       -- what the bags held at their last change: [itemID] = count
local gone, goneAt              -- what left the bags at the last change, and when (not yet put down to a craft)
local waiting                   -- when a "You create" line came whose materials hadn't left the bags yet
local lastCraft = -100          -- when materials were last put down to a craft
local opens = {}                -- [itemID] = true: something you open (a clam, a lockbox), as the bags say
local opened, openedAt          -- what was opened (it left the bags), waiting for what came out of it
local lootAt = -100             -- when loot or money last came
local JOIN = 2                  -- how far apart (seconds) an item made and its materials leaving may be
local TRAIL = 0.5               -- materials leaving this soon after a craft's are that craft's too
local worth, worthAt = {}, -100 -- [itemID] = copper for one, kept a minute
local armedAt                   -- when Reset was clicked once: a second click within 3 s resets

-- TSM's prices to choose from: { key, label, TSM's price string }. Recent first: in a young economy the
-- 14-day averages run above what things sell for today.
local PRICES = {
    { "recent", "Recent (TSM)", "first(dbrecent, dbmarket, dbregionmarketavg)" },
    { "market", "Market value (TSM)", "first(dbmarket, dbregionmarketavg)" },
    { "minbuyout", "Lowest buyout (TSM)", "first(dbminbuyout, dbrecent, dbmarket)" },
    { "region", "Region sale average (TSM)", "first(dbregionsaleavg, dbregionmarketavg)" },
    { "vendor", "Vendor price only" },
}
YR.GOLD_FARM_PRICES = PRICES

function YR.GoldFarmOn() return YR.Option("goldFarm") end

local function Price()
    local k = YippRouteDB.goldFarmPrice
    for _, p in ipairs(PRICES) do if p[1] == k then return p end end
    return PRICES[1]
end
function YR.GoldFarmPrice() return Price()[1] end

-- TradeSkillMaster's public API (its global TSM_API), when TSM is loaded.
local function TSM()
    local api = _G.TSM_API
    return type(api) == "table" and type(api.GetCustomPriceValue) == "function" and api or nil
end
function YR.GoldFarmTSM() return TSM() ~= nil end

function YR.GoldFarmLines()
    local n = tonumber(YippRouteDB.goldFarmLines)
    return n and max(0, min(10, floor(n))) or 5
end

-- ---------------------------------------------------------------------------
-- The session (per character)
-- ---------------------------------------------------------------------------
local function Run()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) ~= "string" or (issecret and issecret(guid)) then guid = "?" end
    local all = YippRouteDB.goldFarmRuns
    if type(all) ~= "table" then all = {} YippRouteDB.goldFarmRuns = all end
    local r = all[guid]
    if type(r) ~= "table" then r = {} all[guid] = r end
    r.secs, r.money = tonumber(r.secs) or 0, tonumber(r.money) or 0
    for _, k in ipairs({ "loot", "made", "used", "opened" }) do if type(r[k]) ~= "table" then r[k] = {} end end
    return r
end

local function Secs(r) return r.secs + (r.from and max(0, time() - r.from) or 0) end
local function ClockOn(r) if not r.from and not r.paused then r.from, r.seen = time(), time() end end
local function ClockOff(r)
    if not r.from then return end
    r.secs, r.from, r.seen = r.secs + max(0, time() - r.from), nil, nil
end
-- A clock still running at a login was never stopped (the game closed without logging out): it counts up
-- to the last second it was seen running, not the time the game was shut.
local function Settle(r)
    if not r.from then return end
    r.secs, r.from, r.seen = r.secs + max(0, (tonumber(r.seen) or r.from) - r.from), nil, nil
end

-- ---------------------------------------------------------------------------
-- Prices
-- ---------------------------------------------------------------------------
--- Copper for one of an item: TSM's price as set, or the vendor's where a vendor pays more (or without TSM).
local function Worth(id)
    local t = GetTime()
    if t - worthAt > 60 then worth, worthAt = {}, t end
    local w = worth[id]
    if w then return w end
    local sell
    if C_Item and C_Item.GetItemInfo then sell = select(11, C_Item.GetItemInfo(id)) end
    local tsm, src = 0, Price()[3]
    local api = src and TSM()
    if api then
        local ok, v = pcall(api.GetCustomPriceValue, src, "i:" .. id)
        if ok and type(v) == "number" and v > 0 then tsm = v end
    end
    w = max(tonumber(sell) or 0, tsm)
    if sell ~= nil then worth[id] = w end       -- the item not known yet: asked again next time
    return w
end
YR.GoldFarmWorth = Worth

local function Sum(list)
    local c = 0
    for id, n in pairs(list) do c = c + Worth(id) * n end
    return c
end

--- This session: { loot (less what was opened), opened, money, made, used, total, secs, hour (nil under a
--- minute), paused }.
function YR.GoldFarmSession()
    local r = run or Run()
    local opened = Sum(r.opened)
    local loot, made, used = Sum(r.loot) - opened, Sum(r.made), Sum(r.used)
    local total = loot + r.money + made - used
    local secs = Secs(r)
    return { loot = loot, opened = opened, money = r.money, made = made, used = used, total = total, secs = secs,
        hour = secs >= 60 and total * 3600 / secs or nil, paused = r.paused and true or false }
end

--- The items worth most this session, looted and made (less what was opened): { { id, count, value } }, the
--- first n (all without n).
function YR.GoldFarmBest(n)
    local r = run or Run()
    local count, list = {}, {}
    for id, k in pairs(r.loot) do count[id] = (count[id] or 0) + k end
    for id, k in pairs(r.made) do count[id] = (count[id] or 0) + k end
    for id, k in pairs(r.opened) do if count[id] then count[id] = count[id] - k end end
    for id, k in pairs(count) do if k > 0 then list[#list + 1] = { id = id, count = k, value = Worth(id) * k } end end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.id < b.id
    end)
    if n then for i = #list, n + 1, -1 do list[i] = nil end end
    return list
end

-- ---------------------------------------------------------------------------
-- Reading the game's sentences
-- ---------------------------------------------------------------------------
local function Patterns()
    if LOOT then return end
    LOOT, MADE = {}, {}
    -- with a number first: the one without would read "[item]x2" as the item
    for _, s in ipairs({ LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF }) do
        local p, order = YR.SentencePattern(s)
        if p then LOOT[#LOOT + 1] = { p, order } end
    end
    for _, s in ipairs({ LOOT_ITEM_CREATED_SELF_MULTIPLE, LOOT_ITEM_CREATED_SELF }) do
        local p, order = YR.SentencePattern(s)
        if p then MADE[#MADE + 1] = { p, order } end
    end
end

local function Match(msg, list)
    for i = 1, #list do
        local link, n = YR.SentenceMatch(msg, list[i][1], list[i][2])
        local id = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)"))
        if id then return id, tonumber(n) or 1 end
    end
end

--- What a loot line says: "loot" or "made", the item's ID and how many (nil for anything else).
function YR.GoldFarmRead(msg)
    Patterns()
    local id, n = Match(msg, LOOT)
    if id then return "loot", id, n end
    id, n = Match(msg, MADE)
    if id then return "made", id, n end
end

-- ---------------------------------------------------------------------------
-- The bags: what a craft used
-- ---------------------------------------------------------------------------
local function Count(out)
    for k in pairs(out) do out[k] = nil end
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return end
    for bag = 0, tonumber(NUM_TOTAL_EQUIPPED_BAG_SLOTS) or tonumber(NUM_BAG_SLOTS) or 4 do
        for slot = 1, tonumber(C.GetContainerNumSlots(bag)) or 0 do
            local info = C.GetContainerItemInfo(bag, slot)
            local id = type(info) == "table" and info.itemID
            if id then
                out[id] = (out[id] or 0) + (tonumber(info.stackCount) or 1)
                if info.hasLoot then opens[id] = true end
            end
        end
    end
end

local Draw

local function Used(list)
    for id, n in pairs(list) do run.used[id] = (run.used[id] or 0) + n end
    lastCraft = GetTime()
end

local function Opened(list)
    for id, n in pairs(list) do run.opened[id] = (run.opened[id] or 0) + n end
    opened = nil
    Draw()
end

-- Loot or money came: what was just opened is where it came from.
local function Looted()
    lootAt = GetTime()
    if opened and lootAt - openedAt <= JOIN then Opened(opened) end
end

local function BagsChanged()
    if not have then
        have = {}
        Count(have)
        return
    end
    Count(now)
    local left
    for id, n in pairs(have) do
        local d = n - (now[id] or 0)
        if d > 0 then
            left = left or {}
            left[id] = d
        end
    end
    have, now = now, have
    if not left or run.paused then return end
    local t = GetTime()
    -- Something you open left the bags: what came out of it is loot, so it no longer counts itself - once
    -- the loot comes (or if it came just before). A clam sold or mailed brings no loot, and stays counted.
    local open
    for id, n in pairs(left) do
        if opens[id] then
            open = open or {}
            open[id], left[id] = n, nil
        end
    end
    if open then
        if t - lootAt <= JOIN then
            Opened(open)
        else
            opened, openedAt = open, t
        end
        if not next(left) then return end
    end
    if (waiting and t - waiting <= JOIN) or t - lastCraft <= TRAIL then
        waiting = nil
        Used(left)
        Draw()
    elseif gone and t - goneAt <= TRAIL then
        for id, n in pairs(left) do gone[id] = (gone[id] or 0) + n end
    else
        gone, goneAt = left, t
    end
end

local function Made(id, n)
    run.made[id] = (run.made[id] or 0) + n
    if gone and GetTime() - goneAt <= JOIN then
        Used(gone)
        gone = nil
    else
        waiting = GetTime()
    end
end

-- ---------------------------------------------------------------------------
-- The box
-- ---------------------------------------------------------------------------
local W, PAD, ROW = 246, 10, 18
local BTN_H, BTN_W, GAP = 22, 64, 6   -- the buttons along the bottom: height, Pause's and Reset's width, the gap

--- "12g 05s", "5s 20c", "-3c": in the coins' colours, gold without its copper.
local function Money(c)
    local neg = c < 0
    c = floor(abs(c) + 0.5)
    local g, s, cp = floor(c / 10000), floor(c % 10000 / 100), c % 100
    local t
    if g > 0 then t = ("|cffffd100%dg|r |cffc7c7cf%02ds|r"):format(g, s)
    elseif s > 0 then t = ("|cffc7c7cf%ds|r |cffeda55f%02dc|r"):format(s, cp)
    else t = ("|cffeda55f%dc|r"):format(cp) end
    return (neg and "-" or "") .. t
end
YR.GoldFarmMoney = Money

local function Clock(s)
    s = floor(s)
    return ("%d:%02d:%02d"):format(floor(s / 3600), floor(s % 3600 / 60), s % 60)
end

local function Place()
    local p = YippRouteDB.goldFarmPos
    box:ClearAllPoints()
    if type(p) == "table" and tonumber(p[2]) and tonumber(p[3]) then
        box:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p[2], p[3])
    else
        box:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -230, -230)
    end
end

local function Remember()
    local left, top = box:GetLeft(), box:GetTop()
    if left and top and UIParent:GetTop() then
        YippRouteDB.goldFarmPos = { "TOPLEFT", floor(left + 0.5), floor(top - UIParent:GetTop() + 0.5) }
    end
end

function YR.GoldFarmResetPosition()
    YippRouteDB.goldFarmPos = nil
    if box then Place() end
end

local function ItemName(id)
    local name, _, quality
    if C_Item and C_Item.GetItemInfo then name, _, quality = C_Item.GetItemInfo(id) end
    if type(name) ~= "string" then return "item " .. id end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return (c and c.hex or "") .. name .. (c and c.hex and "|r" or "")
end

local function Build()
    local S = YR.Style
    box = CreateFrame("Frame", "HeadstartGoldFarm", UIParent)
    box:SetFrameStrata("LOW")
    box:SetSize(W, 100)
    box:SetClampedToScreen(true)
    box:SetMovable(true)
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", box.StartMoving)
    box:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        Remember()
    end)
    local bg = S.Rounded(box, "BACKGROUND", "round")
    local c = S.C.window
    bg:SetVertexColor(c[1], c[2], c[3], 0.9)
    local edge = S.Rounded(box, "BORDER", "roundline")
    edge:SetVertexColor(unpack(S.C.lineHi))
    box.title = S.Text(box, 11, S.C.muted)
    box.title:SetPoint("TOPLEFT", PAD, -PAD)
    box.clock = S.Text(box, 11, S.C.sub)
    -- the X: the session ends (into the log) and gold farm goes off
    box.close = S.CloseX(box, function() YR.GoldFarmClose() end)
    box.close:SetPoint("TOPRIGHT", -4, -4)
    box.clock:SetPoint("RIGHT", box.close, "LEFT", -2, 0)
    box.rate = S.Text(box, 20, S.C.text)
    box.rate:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -6)
    box.unit = S.Text(box, 11, S.C.muted)
    box.unit:SetPoint("BOTTOMLEFT", box.rate, "BOTTOMRIGHT", 5, 2)
    box.total = S.Text(box, 13, S.C.text)
    box.total:SetPoint("TOPLEFT", box.rate, "BOTTOMLEFT", 0, -4)
    box.from = S.Text(box, 11, S.C.muted)
    box.from:SetPoint("TOPLEFT", box.total, "BOTTOMLEFT", 0, -3)
    box.from:SetPoint("RIGHT", box, "RIGHT", -PAD, 0)
    box.line = box:CreateTexture(nil, "ARTWORK")
    box.line:SetColorTexture(unpack(S.C.line))
    box.line:SetHeight(1)
    box.rows = {}
    -- Headstart's own buttons (rounded, with hover and pressed), a size smaller
    local function Btn(label, onClick, kind, width)
        local b = S.Button(box, label, onClick, kind, width)
        b:SetHeight(BTN_H)
        b.text:SetFont(S.FONT, 12, "")
        return b
    end
    box.pause = Btn("Pause", function() YR.GoldFarmPause() end, nil, BTN_W)
    box.pause:SetPoint("BOTTOMLEFT", PAD, PAD)
    -- Herb and ore tracking (Tracking.lua), when it is on for a character with both: switched off and on here for
    -- the session, its setting left on
    box.track = Btn("Herbs & ore: on", function()
        if YR.TrackSwapPause then YR.TrackSwapPause(not YR.TrackSwapPaused()) end
        Draw()
    end, nil, W - 2 * PAD - 2 * BTN_W - 2 * GAP)
    box.track:SetPoint("LEFT", box.pause, "RIGHT", GAP, 0)
    -- Reset asks for a second click: for 3 seconds a red button in its place says so
    box.reset = Btn("Reset", function()
        armedAt = GetTime()
        Draw()
        C_Timer.After(3.1, function() if armedAt and GetTime() - armedAt > 3 then armedAt = nil Draw() end end)
    end, nil, BTN_W)
    box.reset:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    box.sure = Btn("Click again", function()
        armedAt = nil
        YR.GoldFarmReset()
    end, "danger", BTN_W)
    box.sure:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    box.sure:Hide()
    Place()
end

local function Row(i)
    local S = YR.Style
    local r = box.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, box)
    r:SetSize(W - 2 * PAD, ROW)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(14, 14)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.value = S.Text(r, 12, S.C.text)
    r.value:SetPoint("RIGHT")
    r.value:SetJustifyH("RIGHT")
    r.name = S.Text(r, 12, S.C.sub)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    box.rows[i] = r
    return r
end

function Draw()
    if not (box and box:IsShown() and run) then return end
    local S = YR.Style
    local s = YR.GoldFarmSession()
    local title = "GOLD FARM"
    if Price()[3] and not TSM() then title = title .. "  |cff8a827a(vendor prices: no TSM)|r" end
    box.title:SetText(s.paused and (title .. "  |cffff7369PAUSED|r") or title)
    box.clock:SetText(Clock(s.secs))
    box.clock:SetTextColor(unpack(s.paused and S.C.muted or S.C.sub))
    box.rate:SetText(s.hour and Money(s.hour) or "|cff8a827a-|r")
    box.unit:SetText("an hour")
    box.total:SetText(Money(s.total) .. " |cff8a827ain total|r")
    local from = "Loot " .. Money(s.loot) .. "   Money " .. Money(s.money)
    if s.made > 0 or s.used > 0 then from = from .. "   Made " .. Money(s.made - s.used) end
    box.from:SetText(from)
    local y = PAD + 11 + 6 + 20 + 4 + 13 + 3 + 11
    local best = YR.GoldFarmBest(YR.GoldFarmLines())
    if best[1] then
        y = y + 8
        box.line:ClearAllPoints()
        box.line:SetPoint("TOPLEFT", PAD, -y)
        box.line:SetPoint("TOPRIGHT", -PAD, -y)
        box.line:Show()
        y = y + 5
    else
        box.line:Hide()
    end
    for i, e in ipairs(best) do
        local r = Row(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", PAD, -y)
        r.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id) or 134400)
        r.name:SetText(ItemName(e.id) .. " |cff8a827ax" .. e.count .. "|r")
        r.value:SetText(Money(e.value))
        r:Show()
        y = y + ROW
    end
    for i = #best + 1, #box.rows do box.rows[i]:Hide() end
    box.pause:SetLabel(s.paused and "Resume" or "Pause")
    if YR.TrackSwapOn and YR.TrackSwapOn() and YR.TrackSwapKnowsBoth and YR.TrackSwapKnowsBoth() then
        local off = YR.TrackSwapPaused()
        box.track:SetLabel(off and "Herbs & ore: off" or "Herbs & ore: on")
        box.track:Show()
    else
        box.track:Hide()
    end
    box.reset:SetShown(not armedAt)
    box.sure:SetShown(armedAt and true or false)
    box:SetHeight(y + 10 + BTN_H + PAD)
end

-- ---------------------------------------------------------------------------
-- Pause, reset, the command
-- ---------------------------------------------------------------------------
--- Pause or resume (on = true pauses, false resumes, nil turns it round). Paused, nothing is counted.
function YR.GoldFarmPause(on)
    local r = run or Run()
    if on == nil then on = not r.paused end
    if on then
        ClockOff(r)
        r.paused = true
    else
        r.paused = nil
        if part and part.on then ClockOn(r) end
    end
    gone, waiting, opened = nil, nil, nil
    Draw()
end

-- ---------------------------------------------------------------------------
-- The log: each session as it ended
-- ---------------------------------------------------------------------------
local LOG_MAX, LOG_ITEMS = 50, 8
local logWin

local function Log()
    local l = YippRouteDB.goldFarmLog
    if type(l) ~= "table" then
        l = {}
        YippRouteDB.goldFarmLog = l
    end
    return l
end

--- The sessions in the log, oldest first.
function YR.GoldFarmLog() return Log() end

-- This session into the log, priced as things are now. A session with nothing counted is not put in.
local function Keep()
    local s = YR.GoldFarmSession()
    local best = YR.GoldFarmBest(LOG_ITEMS)
    if s.money == 0 and s.made == 0 and s.used == 0 and not best[1] then return false end
    local items = {}
    for i, e in ipairs(best) do items[i] = { e.id, e.count, floor(e.value + 0.5) } end
    local who = UnitName and UnitName("player")
    if type(who) ~= "string" or (issecret and issecret(who)) then who = nil end
    local log = Log()
    log[#log + 1] = { t = time(), secs = floor(s.secs), total = floor(s.total + 0.5), loot = floor(s.loot + 0.5),
        money = s.money, made = floor(s.made - s.used + 0.5), name = who, items = items }
    while #log > LOG_MAX do table.remove(log, 1) end
    if logWin and logWin:IsShown() then logWin.Fill() end
    return true
end

-- The session cleared: nothing counted, the clock at naught (paused kept only when asked).
local function Clear(r, keepPaused)
    local paused = keepPaused and r.paused or nil
    for k in pairs(r) do r[k] = nil end
    r.secs, r.money, r.loot, r.made, r.used, r.opened, r.paused = 0, 0, {}, {}, {}, {}, paused
    gone, waiting, opened, armedAt = nil, nil, nil, nil
end

--- A new session for this character: the one before into the log, then nothing counted and the clock from
--- naught (running unless paused).
function YR.GoldFarmReset()
    local r = run or Run()
    if part and part.on then ClockOff(r) end
    Keep()
    Clear(r, true)
    if part and part.on then ClockOn(r) end
    Draw()
end

--- The box's X: gold farm off, and with it the session ends (into the log, then cleared: the part's stop).
function YR.GoldFarmClose()
    YippRouteDB.goldFarm = false
    YR.ApplyParts()
end

local function ItemLink(id)
    local link
    if C_Item and C_Item.GetItemInfo then link = select(2, C_Item.GetItemInfo(id)) end
    return type(link) == "string" and link or ItemName(id)
end

local function BuildLog()
    if logWin then return end
    local S = YR.Style
    logWin = S.Window("HeadstartGoldFarmLogWindow", 620, 460, "Gold farm log")
    local field = CreateFrame("Frame", nil, logWin)
    field:SetPoint("TOPLEFT", 16, -62)
    field:SetPoint("BOTTOMRIGHT", -16, 44)
    S.Fill(field, S.C.field)
    S.Border(field)
    local list = CreateFrame("ScrollingMessageFrame", nil, field)
    list:SetPoint("TOPLEFT", 10, -8)
    list:SetPoint("BOTTOMRIGHT", -10, 8)
    list:SetFont(S.FONT, 13, "")
    list:SetJustifyH("LEFT")
    list:SetFading(false)
    list:SetMaxLines(LOG_MAX * 4 + 60)
    list:SetHyperlinksEnabled(true)
    list:SetScript("OnHyperlinkClick", function(self, link, words, mouse)
        if SetItemRef then pcall(SetItemRef, link, words, mouse, self) end
    end)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta)
        for _ = 1, IsShiftKeyDown() and 12 or 3 do
            if delta > 0 then self:ScrollUp() else self:ScrollDown() end
        end
    end)
    logWin.list = list
    logWin.note = S.Text(logWin, 12, S.C.muted)
    logWin.note:SetPoint("BOTTOMLEFT", 16, 16)
    logWin.note:SetText("Priced as things were when each session ended.")
    StaticPopupDialogs["HEADSTART_CLEAR_GOLDFARMLOG"] = {
        text = "Headstart: empty the gold farm log?",
        button1 = "Empty",
        button2 = "Cancel",
        OnAccept = function() YR.GoldFarmLogClear() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }
    logWin.empty = S.Button(logWin, "Empty", function() StaticPopup_Show("HEADSTART_CLEAR_GOLDFARMLOG") end, nil, 90)
    logWin.empty:SetPoint("BOTTOMRIGHT", -16, 10)
    function logWin.Fill()
        local log = Log()
        logWin.subtitle:SetText(#log == 1 and "1 session" or (#log .. " sessions"))
        list:Clear()
        if #log == 0 then
            list:AddMessage("Nothing yet. A session is put here when you close the gold farm box, or reset it.", 0.54, 0.51, 0.48)
        end
        local day
        for _, e in ipairs(log) do
            local d = date("%A %d %B", e.t)
            if d ~= day then
                day = d
                list:AddMessage("---- " .. d .. " ----", 0.5, 0.53, 0.58)
            end
            local hour = (tonumber(e.secs) or 0) >= 60 and e.total * 3600 / e.secs or nil
            list:AddMessage(("|cff8a827a%s|r  %s%s   %s |cff8a827ain total|r%s"):format(date("%H:%M", e.t),
                e.name and (e.name .. "   ") or "", Clock(e.secs or 0), Money(e.total or 0),
                hour and ("   " .. Money(hour) .. " |cff8a827aan hour|r") or ""))
            local parts = { "Loot " .. Money(e.loot or 0), "Money " .. Money(e.money or 0) }
            if (e.made or 0) ~= 0 then parts[#parts + 1] = "Made " .. Money(e.made) end
            list:AddMessage("        " .. table.concat(parts, "   "), 0.75, 0.72, 0.68)
            local items = {}
            for i, it in ipairs(e.items or {}) do
                if i > 5 then break end
                items[#items + 1] = ItemLink(it[1]) .. " |cff8a827ax" .. it[2] .. "|r " .. Money(it[3])
            end
            if items[1] then list:AddMessage("        " .. table.concat(items, "    ")) end
        end
        if list.ScrollToBottom then list:ScrollToBottom() end
    end
end

--- The log's window: open, or shut when it is open.
function YR.GoldFarmLogToggle()
    if logWin and logWin:IsShown() then
        logWin:Hide()
        return
    end
    BuildLog()
    logWin:Show()
    logWin.Fill()
end

--- Every session out of the log.
function YR.GoldFarmLogClear()
    YippRouteDB.goldFarmLog = {}
    if logWin and logWin:IsShown() then logWin.Fill() end
end

--- /headstart farm: the mode on or off; "pause" pauses or resumes; "reset" starts the session again;
--- "log" opens the log.
function YR.GoldFarmCommand(arg)
    if arg == "reset" then return YR.GoldFarmReset() end
    if arg == "log" then return YR.GoldFarmLogToggle() end
    if arg == "pause" or arg == "resume" then return YR.GoldFarmPause(arg == "pause" and true or false) end
    if arg == "on" or arg == "off" then
        YippRouteDB.goldFarm = arg == "on"
    else
        YippRouteDB.goldFarm = not YR.OptionSet("goldFarm")
    end
    YR.ApplyParts()
end

function YR.GoldFarmApply() YR.ApplyParts() end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------
local function OnEvent(_, event, msg)
    if not run then return end
    if event == "BAG_UPDATE_DELAYED" then return BagsChanged() end
    if event == "PLAYER_LOGOUT" then return ClockOff(run) end
    if run.paused or type(msg) ~= "string" or (issecret and issecret(msg)) then return end
    if event == "CHAT_MSG_LOOT" then
        local kind, id, n = YR.GoldFarmRead(msg)
        if kind == "loot" then
            run.loot[id] = (run.loot[id] or 0) + n
            Looted()
        elseif kind == "made" then
            Made(id, n)
        end
        if kind then Draw() end
    elseif event == "CHAT_MSG_MONEY" then
        local copper = YR.MoneyFromText and YR.MoneyFromText(msg) or 0
        if copper > 0 then
            run.money = run.money + copper
            Looted()
            Draw()
        end
    end
end

function YR.StartGoldFarm()
    part = YR.Part(YR.GoldFarmOn, { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT" }, OnEvent, {
        start = function()
            run = Run()
            Settle(run)
            ClockOn(run)
            have, gone, waiting, opened = nil, nil, nil, nil
            BagsChanged()               -- (the first count: what is in the bags now)
            if not box then Build() end
            worth = {}
            box:Show()
            Draw()
        end,
        -- turned off (the X, the settings, the slash command): the session ends - into the log, then cleared
        stop = function()
            if run then
                ClockOff(run)
                Keep()
                Clear(run)
            end
            have, gone, waiting, opened, armedAt = nil, nil, nil, nil, nil
            if box then box:Hide() end
        end,
        again = function()
            worth = {}
            Draw()
        end,
        -- the clock and gold an hour, once a second (and the second the clock was last seen running)
        tick = function()
            if not (run and run.from) then return end
            run.seen = time()
            Draw()
        end,
        every = 1,
    })
end

-- Profession cooldowns: a crafting cooldown told on your screen as it comes ready - whichever of your characters has it
-- (the owner, 2026-11-25: a Salt Shaker on Critical Mango, and "I don't want to miss the cooldown"; a Refined Deeprock
-- Salt sold for about 56g that day, so every day it stands ready unused is gold lost).
--   "This should work with Mooncloth and so on too" (the owner, the same day): every profession cooldown of a day or more
--   in the game's data (skilllineability joined with spellcooldowns, recipes with a cooldown of an hour or more; builds
--   70959 and 71037, alike in both):
--     Salt Shaker   item 15846 (Leatherworking 250), its spell 19566: 71 hours (CategoryRecoveryTime 255600000 ms,
--                   category 791 "Item - Salt Shaker", itemeffect)
--     Mooncloth     Tailoring, spell 18560: 95 hours (RecoveryTime 342000000 ms; a cooldown of its own)
--     Transmute     Alchemy: every transmute below shares category 310 "Transmute - Alchemy", so one running stops them
--                   all - Arcanite and Legionite (Forever's own) 47 hours, the elemental ones 23, Refined Scale of Onyxia 2
--   Left out: Transmute: Iron to Gold and Mithril to Truesilver (an hour each, apart: they would stand "ready" all the
--   time), the dragonlings (an hour), and items of the holidays (Snowmaster 9000, Elune's Lantern). Those hours are not
--   used here: what counts is the cooldown the game reports, read on the character that has it.
--   What you see, in one small notice near the top of the screen (no box, like the talent points notice; Arrange places it):
--     - at the login (8 seconds after, once the welcome is answered): each one, ready or how long to go, for a few
--       seconds - and one that is ready stays;
--     - 30 minutes before one comes ready: the same, for a few seconds;
--     - as one comes ready: it stays while it is ready, out of a fight, until you click it away (it comes back when
--       another comes ready, and at the next login). Used, it goes by itself.
--   /headstart cd shows it now.
--   The moment it comes ready is kept as the server's time (GetServerTime: seconds since 1970) - the game's own clock for
--   a cooldown (GetTime, seconds since the computer started) means nothing on another day or another character. Kept for
--   every character, and seen from each: YippRouteDB.profCD[character] = { name, class, server, at = { [key] = time } };
--   0 is ready (nothing was running when it was read).
--   Read on the character that has it (the item in its bags or bank, the recipe known): at the login, and a second after
--   it casts one of them (UNIT_SPELLCAST_SUCCEEDED, its own) or an item's cooldown changes (BAG_UPDATE_COOLDOWN) - one
--   look a second at most. A character found without it is forgotten for it. "Nothing running" in the first seconds
--   after the login is not believed over a time kept: the game may not have been told the cooldowns yet. A spell's
--   cooldown is secret where the game restricts cooldowns (SecretWhenCooldownsRestricted): then it is not read at all.
--   Off until you turn it on (it puts something of ours on the screen): account option profCooldowns. Off, nothing
--   listens, ticks or is made. On: two events (your own casts, an item's cooldown changing) and, while any character has
--   one, a look at the clock every 30 seconds.
local _, YR = ...

-- What is followed: { key (kept under), name, item (read off the item: Salt Shaker) or spells (read off the first one
-- known: they share one cooldown), spells also the casts that start it, icon (the game's data: IconFileDataID,
-- SpellIconFileDataID) }. Another one goes here.
local LIST = {
    { key = "saltShaker", name = "Salt Shaker", item = 15846, spells = { 19566 }, icon = 132836 },
    { key = "mooncloth", name = "Mooncloth", spells = { 18560 }, icon = 132149 },
    { key = "transmute", name = "Transmute", icon = 134459, spells = { 17187, 1317279, 17559, 17560, 17561, 17562, 17563,
        17564, 17565, 17566, 22430 } },
}
local CASTS = {}                -- [spellID] = true: a cast of one of them (a look a second after)
for _, e in ipairs(LIST) do for _, id in ipairs(e.spells) do CASTS[id] = true end end
local SOON = 30 * 60        -- told this long before one comes ready
local LOOK = 30             -- seconds between looks at the clock, while any character has one
local SHOW_FOR = 15         -- how long the notice stays when nothing in it is ready
local GREET = 8             -- seconds after the login (the other reminders' time)
local WRAP = 4294967.296    -- 2^32 milliseconds, in seconds (see Left)
local LINE_H = 18

local function Num(v)
    if type(v) ~= "number" or (issecretvalue and issecretvalue(v)) or v ~= v then return nil end
    return v
end

-- The server's time, seconds since 1970: the same on every character and every day.
local function Now()
    local t = GetServerTime and Num(GetServerTime())
    return t or time()
end

local function On() return YR.Option("profCooldowns") end

local function Saved()
    local t = YippRouteDB.profCD
    return type(t) == "table" and t or nil
end

-- The server you play on, from your GUID ("Player-6938-..."): with the name, what tells the same character kept under an
-- older key (YR.CharKey has the realm in it, and the game stopped naming realms in build 71037) from another one.
local function Server()
    local ok, guid = pcall(UnitGUID, "player")
    if not ok or type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
    return tonumber(guid:match("^Player%-(%d+)%-"))
end

-- Whether this character knows a spell (a recipe: IsPlayerSpell answers for those - CLAUDE.md, 2026-09-19).
local function Known(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, yes = pcall(C_SpellBook.IsSpellKnown, id)
        return ok and yes == true
    end
    return false
end

-- The first of its spells this character knows, or nil.
local function FirstKnown(e)
    for _, id in ipairs(e.spells) do if Known(id) then return id end end
end

-- The game's start and duration of one's cooldown here (on the game's clock), or nil.
local function Cooldown(e)
    if e.item then
        local get = (C_Item and C_Item.GetItemCooldown) or (C_Container and C_Container.GetItemCooldown)
        if type(get) ~= "function" then return nil end
        local ok, start, duration = pcall(get, e.item)
        if ok then return start, duration end
        return nil
    end
    local id = FirstKnown(e)
    if not (id and C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, info = pcall(C_Spell.GetSpellCooldown, id)
    if ok and type(info) == "table" then return info.startTime, info.duration end
end

-- Seconds left of one's cooldown on this character: 0 with none running (or only the global cooldown), nil when it can't
-- be read. The game gives the start on its own clock (GetTime: seconds since the computer started). A cooldown begun
-- before that - three days is longer than many a computer stays on - comes as a start in the future, wrapped round 2^32
-- milliseconds, and that is taken back off. (Not seen on Forever: a time still out of reach is not believed.)
local function Left(e)
    local start, duration = Cooldown(e)
    start, duration = Num(start), Num(duration)
    if not (start and duration) then return nil end
    if duration < 60 then return 0 end
    local now = GetTime()
    if start > now + 1 then
        start = start - WRAP
        if start > now or start + duration <= now then return nil end
    end
    local left = start + duration - now
    if left <= 0 then return 0 end
    if left > duration + 1 then return nil end
    return left
end

-- How many this character has, bags and bank - or for a recipe 1 known, 0 not (nil: the game won't say).
local function Has(e)
    if not e.item then return FirstKnown(e) and 1 or 0 end
    local get = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
    if type(get) ~= "function" then return nil end
    local ok, n = pcall(get, e.item, true)
    return ok and Num(n) or nil
end

local loginAt                   -- GetTime() as it came on: "nothing running" is believed from GREET seconds after

--- This character's cooldowns, read and kept. Returns whether anything kept changed.
local function Note()
    local all, key = Saved(), YR.CharKey()
    local me = all and all[key]
    if type(me) ~= "table" or type(me.at) ~= "table" then me = nil end
    local now, changed = Now(), false
    local trust = loginAt ~= nil and GetTime() - loginAt >= GREET
    for _, e in ipairs(LIST) do
        local n = Has(e)
        local at = me and Num(me.at[e.key])
        local new = at
        if n == 0 then
            new = nil
        elseif n then
            local left = Left(e)
            if left and left > 0 then
                new = now + math.ceil(left)
            elseif left == 0 and (at == nil or (at > now and trust)) then
                new = 0
            end
        end
        if new ~= at and not (new and at and math.abs(new - at) <= 2) then
            if not me then
                all = all or {}
                YippRouteDB.profCD = all
                me = { at = {} }
                all[key] = me
            end
            me.at[e.key] = new
            changed = true
        end
    end
    if not me then return changed end
    local name = UnitFullName("player")
    local _, class = UnitClass("player")
    me.name, me.class, me.server = name or me.name, class or me.class, Server() or me.server
    if next(me.at) == nil then all[key] = nil end
    -- the same character kept under another key (the realm in it changed): only the one read now is true
    for k, c in pairs(all) do
        if k ~= key and type(c) == "table" and me.name and c.name == me.name
            and (c.server == nil or me.server == nil or c.server == me.server) then
            all[k] = nil
            changed = true
        end
    end
    if next(all) == nil then YippRouteDB.profCD = nil end
    return changed
end

-- Every character's, soonest first: { { id, e, at, who, class, me }, ... }.
local function Rows()
    local out, all, mine = {}, Saved(), YR.CharKey()
    if not all then return out end
    for ck, c in pairs(all) do
        if type(c) == "table" and type(c.at) == "table" then
            for _, e in ipairs(LIST) do
                local at = Num(c.at[e.key])
                if at then
                    out[#out + 1] = { id = ck .. "|" .. e.key, e = e, at = at, class = c.class, me = ck == mine,
                        who = type(c.name) == "string" and c.name or ck }
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return a.id < b.id
    end)
    return out
end

-- Whether any character has one (the look at the clock runs only then).
local function Any()
    local all = Saved()
    if not all then return false end
    for _, c in pairs(all) do
        if type(c) == "table" and type(c.at) == "table" and next(c.at) ~= nil then return true end
    end
    return false
end

-- "2d 22h", "5h 12m", "38 min": the last one counted up, so a running cooldown never says 0 (the game's tooltip said
-- "2 Days 22 Hr" - whether it counts up the same way is not checked)
local function Span(s)
    s = math.max(0, s)
    if s >= 86400 then
        local h = math.ceil(s / 3600)
        return ("%dd %dh"):format(math.floor(h / 24), h % 24)
    end
    if s >= 3600 then
        local m = math.ceil(s / 60)
        return ("%dh %dm"):format(math.floor(m / 60), m % 60)
    end
    return ("%d min"):format(math.max(1, math.ceil(s / 60)))
end

local function Who(r)
    local col = r.class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[r.class]
    if not col then return r.who end
    return ("|cff%02x%02x%02x%s|r"):format(col.r * 255, col.g * 255, col.b * 255, r.who)
end

-- "Salt Shaker is ready on Critical Mango", "Salt Shaker: ready in 2d 22h" (yours: no name)
local function Line(r, now)
    local where = r.me and "" or (" on " .. Who(r))
    if r.at <= now then return "|cff4fe36f" .. r.e.name .. " is ready|r" .. where end
    return r.e.name .. where .. ": ready in " .. Span(r.at - now)
end

-- ---------------------------------------------------------------------------
-- The notice: the item's icon and a line for each, near the top of the screen. Nothing of it is made until there is
-- something to show; it listens (a fight starting and ending) only while it is wanted.
-- ---------------------------------------------------------------------------
local notice, sample, heldUntil, hears = nil, false, 0, false
local away = {}                 -- [row id] = true: a ready one clicked away, until it is used (or the next login)
local Refresh

local function Place()
    notice:ClearAllPoints()
    local p = YippRouteDB.profCDPos
    if type(p) == "table" and Num(p[1]) and Num(p[2]) then
        notice:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1], p[2])
    else
        notice:SetPoint("TOP", UIParent, "TOP", 0, -150)       -- (under where the talent points notice comes)
    end
end

local function Listen(on)
    if not notice or on == hears then return end
    hears = on
    if on then
        notice:RegisterEvent("PLAYER_REGEN_DISABLED")
        notice:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        notice:UnregisterAllEvents()
    end
end

local function Build()
    notice = CreateFrame("Button", "HeadstartProfCDNotice", UIParent)
    notice:SetFrameStrata("MEDIUM")
    notice:SetClampedToScreen(true)
    notice:SetMovable(true)
    notice.icon = notice:CreateTexture(nil, "ARTWORK")
    notice.icon:SetSize(24, 24)
    notice.icon:SetPoint("TOPLEFT", 1, -1)
    notice.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    notice.lines = {}
    notice:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    notice:SetScript("OnClick", function(self)
        if sample then return end
        local now = Now()
        for _, r in ipairs(Rows()) do if r.at <= now then away[r.id] = true end end
        heldUntil = 0
        self:Hide()
        Listen(false)
    end)
    notice:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Profession cooldowns", 1, 0.82, 0.25)
        local now = Now()
        for _, r in ipairs(Rows()) do GameTooltip:AddLine(Line(r, now), 1, 1, 1) end
        GameTooltip:AddLine("Click to put it away until another is ready. It moves in Arrange (/hs move).", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    notice:SetScript("OnLeave", function() GameTooltip:Hide() end)
    notice.fade = notice:CreateAnimationGroup()
    local arrive = notice.fade:CreateAnimation("Alpha")
    arrive:SetFromAlpha(0)
    arrive:SetToAlpha(1)
    arrive:SetDuration(0.6)
    -- while it is wanted: never over a fight
    notice:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            if not sample then notice:Hide() end
        else
            Refresh()
        end
    end)
    notice:Hide()
    Place()
end

local function LineAt(i)
    local fs = notice.lines[i]
    if fs then return fs end
    fs = notice:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    fs:SetTextColor(1, 0.82, 0.25)
    fs:SetJustifyH("LEFT")
    fs:SetPoint("TOPLEFT", 30, -4 - (i - 1) * LINE_H)
    notice.lines[i] = fs
    return fs
end

local function Paint(rows, now)
    local wide = 0
    for i, r in ipairs(rows) do
        local fs = LineAt(i)
        fs:SetText(Line(r, now))
        fs:Show()
        local w = fs:GetStringWidth()
        wide = math.max(wide, type(w) == "number" and w or 200)
    end
    for i = #rows + 1, #notice.lines do notice.lines[i]:Hide() end
    local first = rows[1] and rows[1].e
    local icon = first and first.item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(first.item)
    notice.icon:SetTexture(icon or (first and first.icon) or 134400)
    notice:SetSize(34 + wide, math.max(26, 8 + #rows * LINE_H))
end

--- The notice as it should be now: up while one is ready and not clicked away, or while it is held up for a few seconds
--- (the login, one coming ready soon, /headstart cd); out of a fight; else gone.
function Refresh()
    if not On() then
        if notice then notice:Hide() Listen(false) end
        return
    end
    local rows, now = Rows(), Now()
    local ready, fresh = {}, false
    for _, r in ipairs(rows) do
        if r.at <= now then
            ready[r.id] = true
            if not away[r.id] then fresh = true end
        end
    end
    for id in pairs(away) do if not ready[id] then away[id] = nil end end           -- (used: the next one is told again)
    if sample then rows = { { id = "sample", e = LIST[1], at = 0, who = "", me = true } } end
    if not (sample or (#rows > 0 and (fresh or GetTime() < heldUntil))) then
        if notice then notice:Hide() Listen(false) end
        return
    end
    if not notice then Build() end
    Paint(rows, now)
    Listen(true)
    if InCombatLockdown() and not sample then notice:Hide() return end
    if not notice:IsShown() then
        notice:Show()
        notice.fade:Play()
    end
end

-- Up for a few seconds (and longer where one is ready).
local function Hold()
    heldUntil = GetTime() + SHOW_FOR
    Refresh()
    C_Timer.After(SHOW_FOR + 0.5, Refresh)
end

-- ---------------------------------------------------------------------------
-- Telling: at the login, and from the clock
-- ---------------------------------------------------------------------------
local told = {}                 -- [row id] = { at, "wait" / "soon" / "ready" }: what was told of it this session
local greeted = false

local function State(r, now)
    if r.at <= now then return "ready" end
    if r.at - now <= SOON then return "soon" end
    return "wait"
end

--- A look at the clock: one come within SOON of ready is told for a few seconds; one come ready stays.
local function Due()
    if not greeted then return end
    local now, hold, show = Now(), false, false
    for _, r in ipairs(Rows()) do
        local state, t = State(r, now), told[r.id]
        if t and t[1] ~= r.at then t = nil end                  -- (used since: a new cooldown)
        if state ~= "wait" and not (t and (t[2] == state or t[2] == "ready")) then
            if state == "ready" then
                away[r.id] = nil
                show = true
            else
                hold = true
            end
        end
        if not t or t[2] ~= state then told[r.id] = { r.at, state } end
    end
    if hold then Hold()
    elseif show or (notice and notice:IsShown()) then Refresh() end
end

-- At the login (and as it is turned on): this character read, then every one told for a few seconds.
local function Greet()
    if not On() then return end
    Note()
    greeted = true
    local now = Now()
    for _, r in ipairs(Rows()) do told[r.id] = { r.at, State(r, now) } end
    YR.SettingChanged()             -- (the look at the clock comes on once a character has one)
    if Any() then Hold() end
end

-- an item's cooldown changed (one used, or the game told at the login): one look a second at most
local looking = false
local function Look()
    looking = false
    if not On() then return end
    if Note() then
        YR.SettingChanged()
        Due()
    end
end
-- a cast of your own that starts one (only those), or an item's cooldown changing: one look a second at most
local function OnCooldown(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" and not (Num(spellID) and CASTS[spellID]) then return end
    if looking then return end
    looking = true
    C_Timer.After(1, Look)
end

YR.Part(On, { "BAG_UPDATE_COOLDOWN", { "UNIT_SPELLCAST_SUCCEEDED", "player" } }, OnCooldown, {
    start = function()
        loginAt = GetTime()
        C_Timer.After(GREET, function()
            if YR.AfterWelcome then YR.AfterWelcome(Greet) else Greet() end
        end)
    end,
    stop = function()
        greeted, heldUntil = false, 0
        if notice then
            notice:Hide()
            Listen(false)
        end
    end,
})
YR.Part(function() return On() and Any() end, nil, nil, { every = LOOK, tick = Due })

--- /headstart cd: the notice now, with every character's.
function YR.ProfCDNow()
    if not On() then
        YR.Print("profession cooldowns are off: turn them on under Reminders (/headstart).")
        return
    end
    Note()
    if not Any() then
        YR.Print("no profession cooldown known yet: log in on a character with a Salt Shaker, Mooncloth or a transmute.")
        return
    end
    Hold()
end

--- For Arrange: the notice, with a sample on it while it is being placed (placing); nil while it is off.
function YR.ProfCDFrame(placing)
    if not On() then return nil end
    if placing ~= nil then
        local was = sample
        sample = placing and true or false
        if sample or was then Refresh() end
    end
    return notice
end
function YR.ProfCDSave()
    if not notice then return end
    local l, t = notice:GetLeft(), notice:GetTop()
    if l and t then YippRouteDB.profCDPos = { l, t } end
end
function YR.ProfCDReset()
    YippRouteDB.profCDPos = nil
    if notice then Place() end
end

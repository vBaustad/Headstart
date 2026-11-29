-- The Headstart window. Opened from the minimap button or /yroute. Three tabs at the top - QoL, Interface and
-- Character setup - each with its own menu down the left. (A fourth, Routes - Next route, All routes, This run and
-- the route settings - was taken out on 2026-11-18 with the routes themselves: the owner, "fjern routes".)
--
--   QoL        the settings pages for what Headstart does for you (Find a setting at the top).
--   Interface  the settings pages for what it puts on your screen and does to Blizzard's: the same menu, its
--              own pages (CATEGORIES: each page's tab).
--
-- This file is the Headstart_Options addon: load on demand, loaded by Headstart the first time the
-- window is asked for (YR.LoadWindow, Core.lua), so none of it is in memory for someone who never
-- opens it. An addon of its own has a table of its own: Headstart's is handed over as HeadstartNS.
local YR = _G.HeadstartNS
local S = YR.Style

-- (1140 x 680 until 2026-10-20: "the window is too big" - the owner)
local W, H, HEAD = 980, 600, 48
-- Every tab's menu is as wide (Levelling's was 180, QoL's 190: the edge moved as you changed tabs); a page is what
-- is left beside it, under a heading.
local NAV_W, TITLE_H = 190, 66
local PW, PH = W - NAV_W, H - HEAD         -- a page: what is left beside its menu
local CW, CH = W - NAV_W, PH - TITLE_H
local win, pages, current
local ui = {}
-- What the tour (Welcome.lua) points at, by name: parts of this window, kept as they are made.
local tourAt = {}
--- A part of the window for the tour to point at ("search", "menu:general", "qol", "setup", "interface",
--- "arrange"), or nil while it isn't made.
function YR.TourTarget(name) return tourAt[name] end

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_NAME = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
local ZEBRA = S.C.stripe

-- A rounded panel (the settings list's look): the card's colour, a line round it, and a soft shadow under it when
-- it stands out from the page.
local function Panel(f, shadow, color)
    S.Rounded(f, "BACKGROUND", "round"):SetVertexColor(unpack(color or S.C.card))
    S.Rounded(f, "BORDER", "roundline"):SetVertexColor(unpack(S.C.line))
    if shadow then S.Shadow(f, 14, 3, 0.5) end
    return f
end

-- ---------------------------------------------------------------------------
-- Settings: sections of two-column rows, the label on the left and its control on the right
-- ---------------------------------------------------------------------------
local settings = { controls = {} }

-- The class whose settings the Route and Character tabs show: this character's, unless picked.
local function ViewClass()
    local _, class = UnitClass("player")
    return settings.viewClass or class or "WARRIOR"
end

-- "Settings for: Paladin" - every class keeps its own quest-reward and setup choices.
local function ClassPicker(parent)
    local options = {}
    for _, class in ipairs(CLASSES) do
        local _, mine = UnitClass("player")
        options[#options + 1] = { class, CLASS_NAME[class] .. (class == mine and "  (this character)" or "") }
    end
    local d = S.Dropdown(parent, 190, options, function(class)
        settings.viewClass = class
        YR:RefreshWindow()
    end)
    function d:Refresh()
        local _, mine = UnitClass("player")
        local class = ViewClass()
        self:SetValue(CLASS_NAME[class] .. (class == mine and "  (this character)" or ""))
    end
    return d
end
local KIND_LABEL = {}
for _, k in ipairs(YR.REWARD_KINDS) do KIND_LABEL[k.key] = k.label end

-- A scrolling page of cards. Section starts a card: an icon, its title and a note in a header strip,
-- and - for a feature with one switch - that switch in the header (a master: the rows under it dim
-- while it's off). Each Row is a line in the card: the label, its control on the right, and under the
-- label the first sentence of its details, so what a setting does can be read without pointing at
-- anything; the (i) after the label still shows the whole text. Every row goes into settings.index for
-- the search box. controls collects the controls (and the masters' dimmers) for Refresh.
--   On a QoL page (fold: its key) the cards are a ledger (the owner, 2026-10-21, picking it of three designs:
--   "Quiet ledger"): one list down the page, each feature a card the page's width - its icon, its name, a line
--   on what it does and its switch in the head - and its options under it, one to a line, only while it is on.
--   Nothing folds by hand: a feature that is off is its head alone. The cards under one move as it opens or
--   shuts, and so does whatever a page put under its cards (L.Tail).
local ROW_H, ROW_TIP_H, CARD_HEAD = 34, 48, 40
local LEDGER_HEAD, INDENT, LEDGER_ROW = 54, 54, 38      -- a ledger card's head; where its name and settings start; a setting's row
-- Cards side by side (a QoL or Interface page): CARD_GAP between the two columns, STACK_H a row whose name doesn't fit
-- beside its control (the name above it, the control under it at the right).
local CARD_GAP, STACK_H = 12, 54
local TOP_CARD = "On this page"       -- the card of switches every QoL page begins with
-- A slider on a settings row: the compact kind, all one width, so it shares a row with another setting.
local function RowSlider(parent, min, max, step, get, set)
    return S.Slider(parent, min, max, step, get, set, 180, true)
end

--- The first sentence of a row's details (the line under its label).
local function FirstSentence(tip)
    return tip:match("^(.-[%.!?])%s+%S") or tip
end

-- Another addon doing the same thing is said where the setting is: on the row (in front of its text),
-- or on the card (in place of its note). Which of ours meets which of theirs is Core.lua's OTHERS;
-- here, by the row's or the card's name.
local ROW_OTHER = {
    ["Bag bar"] = "blizzardBars", ["Micro menu"] = "blizzardBars", ["Button strip"] = "chatButtons",
    ["Hide the social button"] = "chatButtons", ["Social window (percent)"] = "windowScale",
    ["Group finder (percent)"] = "windowScale", ["Move the combined bag"] = "moveBag",
    ["Move the reagent bag"] = "moveBag", ["Sound"] = "whisperSound", ["Bars"] = "swing",
    ["Accept invites from"] = "acceptInvites", ["Invite on whisper"] = "whisperInvite",
    ["Durability warning"] = "durability", ["Move by dragging"] = "talentMove",
    ["Sliders on the talent window"] = "talentFadeSlider", ["Unspent talent points"] = "remindTalents",
    ["Restore chat after reload"] = "chatRestore",
}
local CARD_OTHER = {
    ["Flight timer"] = "flightTimer",
    ["XP bar"] = "xpbar", ["Trinket buttons"] = "trinketBar", ["Swing timer"] = "swing", ["Glimmer"] = "glimmer",
}

local function RowPage(page, controls, bottom, fold, side)
    local area = S.ScrollArea(page, CW - 24, CH - (bottom or 64))
    area:SetPoint("TOPLEFT", 16, -4)
    local c = area.content
    c:SetWidth(CW - 40)
    local L = { c = c, colW = CW - 40, y = -6, col = 0, rowIndex = 0, area = area, lift = 0 }
    -- (the settings pages: a ledger, one card under another; Character setup's (side): cards side by side, each half
    -- the page wide - see Lay, below)
    L.masonry = fold ~= nil or side == true
    L.ledger = fold ~= nil
    local HEAD = L.ledger and LEDGER_HEAD or CARD_HEAD
    L.half = math.floor((L.colW - CARD_GAP) / 2)
    local card       -- the card rows go into now: { frame, top, rows }
    local Lay        -- (a card's rows put in place as it ends: below)

    L.cards = {}        -- every card of the page, in the order it was built: { frame, top, span, items, entries, live }
    local function EndCard()
        L.col = 0                       -- the next card starts a row of its own
        if not card then return end
        if card.flow then L.y = Lay(card) end       -- (cards side by side: its rows go in now its width is known)
        card.height = card.top - L.y + (L.ledger and 0 or 6)
        card.frame:SetHeight(card.height)
        L.y = L.y - 6 - 14
        card.span = card.top - L.y      -- the room it takes, the gap under it included
        L.endY = L.y                    -- where the cards end, as built
        card = nil
    end

    --- On a ledger a feature's settings open and shut with a click on its row, and stay as you left them
    --- (YippRouteDB.cardsOpen["page:Card"] = true while open; shut to begin with, the page a list of features).
    local function IsOpen(cd)
        local kept = YippRouteDB.cardsOpen
        return type(kept) == "table" and kept[fold .. ":" .. cd.title] == true
    end
    function L.SetOpen(cd, open)
        local kept = type(YippRouteDB.cardsOpen) == "table" and YippRouteDB.cardsOpen or {}
        YippRouteDB.cardsOpen = kept
        kept[fold .. ":" .. cd.title] = open and true or nil
        L.Reflow()
    end
    --- Whether a card is its head alone: on a ledger, one whose settings are shut (or that has none).
    local function Shut(cd)
        return L.ledger and (not cd.options or not IsOpen(cd)) or false
    end
    --- How long the page is with every card open: Reflow takes off what the shut ones save.
    function L.Length(h)
        L.length = h
        c:SetHeight(math.max(10, h - L.lift))
    end
    --- What a page puts under its cards goes on this, so it follows them up as they fold.
    function L.Tail()
        if not L.tail then
            L.tail = CreateFrame("Frame", nil, c)
            L.tail:SetPoint("TOPLEFT", 0, 0)
            L.tail:SetSize(L.colW, 10)
        end
        return L.tail
    end

    --- The cards of features that are off go under the ones that are on (the first card, the page's
    --- switches, stays first), and a folded card is only its head. Called as the page is built and
    --- whenever it is refreshed, or a card is folded or opened.
    --- On a page whose cards stand side by side, each card goes where the two columns end higher (the left one
    --- when they end level); a card the page's width goes under both.
    function L.Reflow()
        local list = L.cards
        if L.ledger then
            -- one card under the other in one rounded panel, a line between them, a shadow under it
            local first = list[1] and list[1].top or L.y
            local top = first
            for i, cd in ipairs(list) do
                local shut = Shut(cd)
                local shift = top - cd.top
                if cd.divider then cd.divider:SetShown(i > 1) end
                if cd.arrow then
                    S.ArtTexture(cd.arrow, shut and "down" or "up")
                end
                if shift ~= (cd.shift or 0) or shut ~= (cd.shut or false) then
                    cd.shift, cd.shut, cd.x = shift, shut, 0
                    cd.frame:ClearAllPoints()
                    cd.frame:SetPoint("TOPLEFT", 0, cd.top + shift)
                    cd.frame:SetHeight(shut and HEAD or cd.height)
                    for _, it in ipairs(cd.items) do
                        it[1]:SetShown(not shut)
                        it[1]:ClearAllPoints()
                        it[1]:SetPoint("TOPLEFT", it[2], it[3] + shift)
                    end
                    for _, e in ipairs(cd.entries) do e.y = (shut and cd.top or e.y0) + shift end
                end
                top = top - (shut and HEAD or cd.height)
            end
            if #list > 0 then
                if not L.box then
                    L.box = CreateFrame("Frame", nil, c)
                    L.box:SetFrameLevel(c:GetFrameLevel() + 1)          -- (under the cards: Section)
                    S.Rounded(L.box, "BACKGROUND", "round"):SetVertexColor(unpack(S.C.card))
                    S.Rounded(L.box, "BORDER", "roundline"):SetVertexColor(unpack(S.C.line))
                    S.Shadow(L.box, 14, 3, 0.5)
                end
                L.box:ClearAllPoints()
                L.box:SetPoint("TOPLEFT", 0, first)
                L.box:SetSize(L.colW, first - top + 8)         -- (8 under the last: its band clear of the round corners)
                top = top - 8
            end
            L.bottom = top - 14
            local lift = L.endY and (L.bottom - L.endY) or 0
            if lift ~= L.lift then
                L.lift = lift
                if L.length then c:SetHeight(math.max(10, L.length - lift)) end
                if L.tail then
                    L.tail:ClearAllPoints()
                    L.tail:SetPoint("TOPLEFT", 0, lift)
                end
                if area.UpdateScrollChildRect then area:UpdateScrollChildRect() end
                local range = area.GetVerticalScrollRange and area:GetVerticalScrollRange() or 0
                local at = area.GetVerticalScroll and area:GetVerticalScroll() or 0
                if type(range) == "number" and type(at) == "number" and at > range and area.SetVerticalScroll then
                    area:SetVerticalScroll(math.max(0, range))
                end
            end
            return
        end
        if #list < 2 then
            -- one card alone on its page: the page's width (half of it, with nothing beside it, was a hole)
            local cd = list[1]
            if cd and cd.flow and not cd.full then
                cd.wide = true
                local bottom = Lay(cd)
                cd.height = cd.top - bottom + 6
                cd.frame:SetHeight(cd.height)
            end
            L.bottom = cd and (cd.top - cd.height - 14) or L.y
            return
        end
        local order, off = {}, {}
        for _, cd in ipairs(list) do
            if cd.isTop or not cd.live or cd.live() then order[#order + 1] = cd else off[#off + 1] = cd end
        end
        for _, cd in ipairs(off) do order[#order + 1] = cd end
        local ends = { list[1].top, list[1].top }       -- where each column ends (both, without cards side by side)
        for _, cd in ipairs(order) do
            local shut = Shut(cd)
            local span = shut and (HEAD + 14) or (cd.span or 0)
            local x, top
            if L.masonry and not cd.full then
                local k = ends[1] >= ends[2] and 1 or 2
                x, top = (k - 1) * (L.half + CARD_GAP), ends[k]
                ends[k] = top - span
            else
                x, top = 0, math.min(ends[1], ends[2])
                ends[1], ends[2] = top - span, top - span
            end
            local shift = top - cd.top
            if shift ~= (cd.shift or 0) or shut ~= (cd.shut or false) or x ~= (cd.x or 0) then
                cd.shift, cd.shut, cd.x = shift, shut, x
                cd.frame:ClearAllPoints()
                cd.frame:SetPoint("TOPLEFT", x, cd.top + shift)
                cd.frame:SetHeight(shut and HEAD or cd.height)
                for _, it in ipairs(cd.items) do
                    it[1]:SetShown(not shut)
                    it[1]:ClearAllPoints()
                    it[1]:SetPoint("TOPLEFT", x + it[2], it[3] + shift)
                end
                -- where the search and the page's links scroll to (a folded card's rows: its head)
                for _, e in ipairs(cd.entries) do e.y = (shut and cd.top or e.y0) + shift end
            end
        end
        local y = math.min(ends[1], ends[2])
        L.bottom = y                    -- (where the cards end as they stand now: a page that sets its own length)
        -- folded cards make the page that much shorter, and what stands under the cards comes up with them
        local lift = fold and L.endY and (y - L.endY) or 0
        if lift ~= L.lift then
            L.lift = lift
            if L.length then c:SetHeight(math.max(10, L.length - lift)) end
            if L.tail then
                L.tail:ClearAllPoints()
                L.tail:SetPoint("TOPLEFT", 0, lift)
            end
            if area.UpdateScrollChildRect then area:UpdateScrollChildRect() end
            local range = area.GetVerticalScrollRange and area:GetVerticalScrollRange() or 0
            local at = area.GetVerticalScroll and area:GetVerticalScroll() or 0
            if type(range) == "number" and type(at) == "number" and at > range and area.SetVerticalScroll then
                area:SetVerticalScroll(math.max(0, range))
            end
        end
    end
    function L.Break() EndCard() end

    --- Start a card. opts: icon (a texture or file ID), master = { get, set } for its one switch, find =
    --- other words the search box finds it by, free = its rows in use while the switch is off (a viewer),
    --- wide = the page's width though it is only settings.
    function L.Section(title, note, opts)
        EndCard()
        opts = opts or {}
        local other = settings.building and CARD_OTHER[title] and YR.OtherHas(CARD_OTHER[title])
        if other then note = "|cffffb000" .. other .. " does this too|r" end
        -- a QoL page's sections are listed under its heading, as links that scroll here (PageHead)
        if settings.building and settings.sections and not opts.top then
            local list = settings.sections[settings.building] or {}
            settings.sections[settings.building] = list
            list[#list + 1] = { title = title, y = L.y, area = area }
        end
        local section = settings.building and settings.sections and settings.sections[settings.building]
        section = section and section[#section]
        local f = CreateFrame("Frame", nil, c)
        f:SetPoint("TOPLEFT", 0, L.y)
        f:SetWidth(L.colW)
        f:SetHeight(HEAD)
        f.note = note
        if L.ledger then
            -- (on the panel the list sits in, above it: a line above each but the first - Reflow)
            f:SetFrameLevel(c:GetFrameLevel() + 3)
            local line = f:CreateTexture(nil, "BORDER")
            line:SetPoint("TOPLEFT", 1, 0)
            line:SetPoint("TOPRIGHT", -1, 0)
            S.Hair(line, "h")
            S.Set(line, S.C.line)
            f.divider = line
        else
            S.Fill(f, S.C.card)
            S.Border(f, S.C.line)
        end
        if not L.ledger then
            local strip = f:CreateTexture(nil, "BACKGROUND", nil, 1)
            strip:SetPoint("TOPLEFT", 1, -1)
            strip:SetPoint("TOPRIGHT", -1, -1)
            strip:SetHeight(HEAD - 1)
            S.Set(strip, ZEBRA)
        end
        local x = 14
        if opts.icon then
            local ic = f:CreateTexture(nil, "ARTWORK")
            local size = L.ledger and 26 or 22
            ic:SetSize(size, size)
            ic:SetPoint("TOPLEFT", L.ledger and 16 or 12, L.ledger and -14 or -9)
            ic:SetTexture(opts.icon)
            ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            x = L.ledger and INDENT or 48
            f.icon = ic
            if L.ledger and f.CreateMaskTexture then
                -- (smaller, its corners rounded: a game icon at 32 read as the page zoomed in - the owner, 2026-10-21)
                local mask = f:CreateMaskTexture()
                mask:SetTexture(S.ART .. "iconmask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                mask:SetAllPoints(ic)
                ic:AddMaskTexture(mask)
            end
        end
        local t = S.Text(f, 14)
        t:SetPoint("TOPLEFT", x, L.ledger and -11 or -12)
        t:SetText(title)
        f.name = t
        -- On a ledger, the line under the name says what the feature does (its note: the whole of it, with the
        -- details, as you rest on the head). Elsewhere only another addon doing the same is written there, after
        -- the name: that is to be seen before anything is switched on.
        if L.ledger and note then
            local n = S.Text(f, 12, other and S.C.gold or S.C.muted)
            n:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -3)
            n:SetPoint("RIGHT", f, "RIGHT", -170, 0)            -- (clear of "N settings" and the switch)
            f.noteText = n
            n:SetJustifyH("LEFT")
            n:SetWordWrap(false)
            n:SetText((note:gsub("^(%l)", string.upper)))
        elseif other then
            local n = S.Text(f, 11, S.C.muted)
            n:SetPoint("LEFT", t, "RIGHT", 10, 0)
            n:SetPoint("RIGHT", f, "TOPRIGHT", L.masonry and (opts.master and -64 or -16) or (opts.master and -170 or -124), -HEAD / 2)
            n:SetJustifyH("LEFT")
            n:SetWordWrap(false)
            n:SetText(note)
        end
        if section then section.frame = f end
        if settings.index and settings.building then
            -- found by the search box too: a card's name (and its note), not only the rows under it
            f.flash = S.Fill(f, S.C.accentD, "BORDER", 6)
            f.flash:Hide()
            settings.index[#settings.index + 1] = { key = settings.building, label = title, tip = note,
                row = f, area = area, y = L.y, card = true, find = opts.find }
        end
        local rowsHere = {}
        card = { frame = f, top = L.y, rows = rowsHere, items = {}, entries = {}, isTop = opts.top and true or false,
            title = title, wide = opts.wide and true or false, free = opts.free and true or false, divider = f.divider }
        if L.masonry then card.flow = {} end         -- (its rows, sub-headings and drawings, in order: Lay puts them in place)
        if L.ledger then
            local mine = card
            card.open = function() if not IsOpen(mine) then L.SetOpen(mine, true) end end     -- (the search, to what it found)
        end
        L.cards[#L.cards + 1] = card
        if section then section.y0 = section.y section.of = card card.entries[#card.entries + 1] = section end
        if settings.index and settings.building then
            local e = settings.index[#settings.index]
            if e and e.row == f then e.y0 = e.y e.of = card card.entries[#card.entries + 1] = e end
        end
        card.head = L.HeadRow(f, title)
        if note then card.head.tip = note end
        -- Whether what this card is about is on: the page's switches at its top say (L.features, by
        -- the card's name - a card can stand for several, and is lit while any of them is on), or the
        -- card's own master, or opts.on for a card that follows something else. Off: the whole card
        -- is greyed, head and rows. The switch itself is at the top of the page; a card whose
        -- feature isn't there carries its own in its head.
        local feats = L.features and L.features[title]
        local live
        if feats then
            live = function()
                for _, feat in ipairs(feats) do if feat.get() then return true end end
                return false
            end
        else
            live = (opts.master and opts.master[1]) or opts.on
        end
        card.live = live
        if live then
            -- Off is off: greyed, and nothing in the card answers the mouse. A frame lies over the
            -- card's rows (not its head, where the switch is) and takes every click and hover while
            -- the feature is off - a setting that looks dead and still changes when clicked is worse
            -- than one that looks alive.
            local block = CreateFrame("Frame", nil, c)
            block:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -HEAD)
            block:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
            block:SetFrameLevel(f:GetFrameLevel() + 40)
            block:EnableMouse(true)
            block:Hide()
            f.block = block
            local function Dim()
                local on = (opts.free or live()) and true or false      -- (free: its rows are in use either way)
                if L.ledger then
                    -- off: its icon and name quiet, and its settings (if open) quiet and asleep
                    if f.icon then f.icon:SetDesaturated(not live()) f.icon:SetAlpha(live() and 1 or 0.5) end
                    f.name:SetTextColor(unpack(live() and S.C.text or S.C.muted))
                    for _, r in ipairs(rowsHere) do r:SetAlpha(on and 1 or 0.45) end
                    block:SetShown(not on)
                    return
                end
                for _, r in ipairs(rowsHere) do r:SetAlpha(on and 1 or 0.40) end
                f:SetAlpha(on and 1 or 0.50)
                block:SetShown(not on)
            end
            if opts.master and not feats then
                local set = opts.master[2]
                local mine = card
                local sw = S.Switch(f, live, function(on)
                    set(on)
                    -- switched on: its settings open, to be seen as it starts (off leaves them as they are)
                    if on and L.ledger and mine.options and not IsOpen(mine) then L.SetOpen(mine, true) end
                    Dim()
                    YR:RefreshWindow()
                end)
                if L.ledger then sw:SetPoint("RIGHT", f, "TOPRIGHT", -16, -HEAD / 2) else sw:SetPoint("TOPRIGHT", -14, -11) end
                f.switch = sw
                controls[#controls + 1] = sw
            end
            controls[#controls + 1] = { Refresh = Dim }
        end
        L.y = L.y - HEAD
        L.rowIndex = 0
        return f
    end

    -- The whole row lights up under the mouse, the control included, and a row that has details shows
    -- them after the mouse has rested on it a moment: no mark on the row says so, every row has them.
    -- (A mark after every name was a column of marks at different places down the page.)
    local rows, hot = {}, nil
    local function Paint(r) r.hl:SetShown(r == hot) end
    local wait, atX, atY, atScroll = 0, nil, nil, nil
    local rested, told = 0, nil          -- how long the mouse has been on the hot row; the row whose details show
    local REST = 0.35
    local function Tell(r)
        if told == r then return end
        told = r
        if r and r.tip then S.ShowInfo(r, r.title, r.tip) else S.HideInfo() end
    end
    area:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - (elapsed or 1)          -- twenty looks a second are plenty for a highlight
        if wait > 0 then return end
        wait = 0.05
        if hot and told ~= hot then
            rested = rested + 0.05
            if rested >= REST then Tell(hot) end
        end
        -- the mouse where it was and the page where it was: the same row as last time
        local x, y = GetCursorPosition()
        local scroll = area.GetVerticalScroll and area:GetVerticalScroll() or 0
        if x == atX and y == atY and scroll == atScroll then return end
        atX, atY, atScroll = x, y, scroll
        local now
        if area:IsMouseOver() then
            for _, r in ipairs(rows) do
                if r:IsVisible() and r:IsMouseOver() then now = r break end
            end
        end
        if now ~= hot then
            local was = hot
            hot, rested = now, 0
            if was then Paint(was) end
            if now then Paint(now) end
            if told and told ~= now then Tell(nil) end
        end
    end)
    area:SetScript("OnHide", function()
        S.Unpin()
        hot, atX, told = nil, nil, nil
        for _, r in ipairs(rows) do Paint(r) end
    end)
    -- Two settings to a row: a name at the left of its half, its control at the right. Every control
    -- of a kind is the same width, so the right edges and the left edges of a column line up. What is
    -- too wide for half a row (a slider) has the whole row. A row that is only words about the card -
    -- no control - isn't a row: its words are the card's own details, shown when you point at its head.
    -- L.y is always under the row being filled, so whatever a page puts after its rows starts below
    -- them whether the last row was full or not.
    local WIDE, DROP_W, GUTTER = 240, 180, 28
    function L.Row(label, control, tip)
        local other = settings.building and ROW_OTHER[label] and YR.OtherHas(ROW_OTHER[label])
        if other then tip = other .. " does this too: leave ours off unless you want both. " .. (tip or "") end
        local words = control.GetObjectType and control:GetObjectType() == "FontString"
        if words and tip and card and (control:GetText() or "") == "" and rawget(control, "Refresh") == nil then
            -- about the card, not a setting
            local f = card.frame
            f.about = (f.about and (f.about .. "\n\n") or "") .. tip
            if card.head then card.head.tip = (f.note and (f.note .. "\n\n") or "") .. f.about end
            control:Hide()
            if settings.index and settings.building then
                local e = { key = settings.building, label = label, tip = tip,
                    row = f, area = area, y = card.top, y0 = card.top, card = true, of = card }
                settings.index[#settings.index + 1] = e
                card.entries[#card.entries + 1] = e         -- (it follows the card when cards change places)
            end
            return f
        end
        label = (label:gsub("^%s+", ""))              -- (an indented name was a sub-setting in the one-column page)
        if card and card.flow then return L.FlowRow(label, control, tip) end
        local h = ROW_H
        local inset = card and 1 or 0
        local full = L.colW - 2 * inset
        local half = math.floor(full / 2)
        local cw = control.GetWidth and control:GetWidth() or 0
        local wide = cw > WIDE
        local x, top, w
        if wide or L.col == 0 then
            x, top, w = inset, L.y, wide and full or half
            L.rowTop = top
            L.y = L.y - h - (card and 0 or 2)
            L.col = wide and 0 or 1
        else
            x, top, w = inset + half, L.rowTop, full - half
            L.col = 0
        end
        local r = CreateFrame("Frame", nil, c)
        r:SetSize(w, h)
        r:SetPoint("TOPLEFT", x, top)
        if card then
            r:SetFrameLevel(card.frame:GetFrameLevel() + 2)
            -- The two halves are two columns: each row's rule stops short of the middle, and a rule
            -- runs down the middle the whole height of every two-setting row - also where the right
            -- half is empty, so the columns read as columns and not as one line with a hole in it.
            local left = x == inset
            local line = r:CreateTexture(nil, "BORDER")
            line:SetPoint("TOPLEFT", (wide or left) and 12 or GUTTER, 0)
            line:SetPoint("TOPRIGHT", (wide or not left) and -12 or -GUTTER, 0)
            S.Hair(line, "h")
            S.Set(line, S.C.line)
            if left and not wide then
                local split = r:CreateTexture(nil, "BORDER")
                split:SetPoint("TOPRIGHT", 0, 0)
                split:SetPoint("BOTTOMRIGHT", 0, 0)
                S.Hair(split, "v")
                S.Set(split, S.C.lineHi)
            end
            card.rows[#card.rows + 1] = r
            card.items[#card.items + 1] = { r, x, top }
        else
            S.Fill(r, (L.rowIndex % 2 == 0) and S.C.card or ZEBRA)
        end
        r.hl = S.Fill(r, S.C.hover, "BACKGROUND", 1)
        r.hl:Hide()
        r.flash = S.Fill(r, S.C.accentD, "BACKGROUND", 2)
        r.flash:Hide()
        -- a name starts well clear of the middle, and a control ends well short of it
        local padL = (x ~= inset and not wide) and GUTTER or 16
        local padR = (x == inset and not wide) and GUTTER or 16
        local l = S.Text(r, 13)
        l:SetPoint("LEFT", padL, 0)
        l:SetText(label)
        r.control, r.infoBtn, r.title, r.tip = control, false, label, tip
        rows[#rows + 1] = r
        Paint(r)
        control:SetParent(r)
        control:ClearAllPoints()
        -- every dropdown in half a row is one width
        if not wide and control.options and control.SetWidth then control:SetWidth(DROP_W) cw = DROP_W end
        control:SetPoint("RIGHT", -padR, 0)
        -- The name never runs under its control: it gets the room left of it, and is cut short with an
        -- ellipsis if it needs more.
        local room = w - padL - padR - cw - 10
        l:SetWidth(math.max(40, room))
        l:SetJustifyH("LEFT")
        l:SetWordWrap(false)
        controls[#controls + 1] = control
        if settings.index and settings.building then      -- QoL and Interface pages only
            local e = { key = settings.building, label = label, tip = tip, row = r, area = area, y = top, y0 = top, of = card }
            settings.index[#settings.index + 1] = e
            if card then card.entries[#card.entries + 1] = e end
        end
        L.rowIndex = L.rowIndex + 1
        return r
    end
    -- A row on a page of cards side by side: made now, put in place by Lay once its card is done and its width is
    -- known (half the page, or the whole of it). The same parts as a row above: the line over it, the split down
    -- the middle (in a card the page's width), the name, the control at the right, the details on resting.
    function L.FlowRow(label, control, tip)
        local r = CreateFrame("Frame", nil, c)
        r:SetSize(L.half, ROW_H)
        r:SetFrameLevel(card.frame:GetFrameLevel() + 2)
        r.line = r:CreateTexture(nil, "BORDER")
        S.Hair(r.line, "h")
        S.Set(r.line, S.C.line)
        r.split = r:CreateTexture(nil, "BORDER")
        S.Hair(r.split, "v")
        S.Set(r.split, S.C.lineHi)
        r.split:Hide()
        r.hl = S.Fill(r, S.C.hover, "BACKGROUND", 1)
        r.hl:Hide()
        r.flash = S.Fill(r, S.C.accentD, "BACKGROUND", 2)
        r.flash:Hide()
        r.label = S.Text(r, 13)
        r.label:SetText(label)
        r.label:SetJustifyH("LEFT")
        r.label:SetWordWrap(false)
        r.control, r.infoBtn, r.title, r.tip = control, false, label, tip
        rows[#rows + 1] = r
        Paint(r)
        control:SetParent(r)
        local cw = control.GetWidth and control:GetWidth() or 0
        r.wide = cw > WIDE
        -- every dropdown in half a row is one width
        if not r.wide and control.options and control.SetWidth then control:SetWidth(DROP_W) cw = DROP_W end
        r.cw = cw
        if control.isCheck then
            -- (its whole row ticks it, and lights its box under the mouse)
            r:EnableMouse(true)
            r:SetScript("OnMouseUp", function() if control:IsEnabled() then control:Click() end end)
            r:SetScript("OnEnter", function() control:Hover(true) end)
            r:SetScript("OnLeave", function() control:Hover(false) end)
        end
        controls[#controls + 1] = control
        card.rows[#card.rows + 1] = r
        local e
        if settings.index and settings.building then
            e = { key = settings.building, label = label, tip = tip, row = r, area = area, y = card.top, y0 = card.top, of = card }
            settings.index[#settings.index + 1] = e
            card.entries[#card.entries + 1] = e
        end
        card.flow[#card.flow + 1] = { kind = "row", r = r, e = e }
        L.rowIndex = L.rowIndex + 1
        return r
    end
    -- A row put in place: x, top and w in the card, mode "single" (alone in a card half the page wide), "left" or
    -- "right" (one of two in a card the page's width), "wide" (a control too wide for half: the whole row). Returns
    -- its height: a name that doesn't fit beside a wide control goes above it.
    local function PlaceRow(r, x, top, w, mode)
        local padL = mode == "right" and GUTTER or mode == "ledger" and INDENT - 1 or 16
        local padR = mode == "left" and GUTTER or 16
        local room = w - padL - padR - r.cw - 10
        local need = r.label.GetStringWidth and r.label:GetStringWidth()
        local stacked = (mode == "single" or mode == "ledger") and r.cw > 120 and type(need) == "number" and need > room
        local h = stacked and STACK_H or mode == "ledger" and LEDGER_ROW or ROW_H
        r:SetSize(w, h)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", x, top)
        r.line:ClearAllPoints()
        r.line:SetPoint("TOPLEFT", mode == "right" and GUTTER or 12, 0)
        r.line:SetPoint("TOPRIGHT", mode == "left" and -GUTTER or -12, 0)
        -- the two halves are two columns: a rule down the middle, also where the right half is empty
        r.split:ClearAllPoints()
        r.split:SetPoint("TOPRIGHT", 0, 0)
        r.split:SetPoint("BOTTOMRIGHT", 0, 0)
        r.split:SetShown(mode == "left")
        if mode == "ledger" then
            -- a line from the name's edge to the card's, between one setting and the next (Lay hides the first's)
            r.line:ClearAllPoints()
            r.line:SetPoint("TOPLEFT", INDENT - 1, 0)
            r.line:SetPoint("TOPRIGHT", 0, 0)
            r.label:SetTextColor(unpack(S.C.sub))
        end
        r.label:ClearAllPoints()
        r.control:ClearAllPoints()
        if stacked then
            r.label:SetPoint("TOPLEFT", padL, -9)
            r.label:SetWidth(w - padL - padR)
            r.control:SetPoint("BOTTOMRIGHT", -padR, 7)
        else
            r.label:SetPoint("LEFT", padL, 0)
            r.label:SetWidth(math.max(40, room))
            r.control:SetPoint("RIGHT", -padR, 0)
        end
        return h
    end
    -- A card's rows put in place as it ends. A card of settings alone: half the page wide, its rows one under the
    -- other. One with something drawn in it (L.Block: a preview, a tree), or asked to be (opts.wide), or alone on
    -- its page: the page's width, two settings to a row. Returns where the card's rows end.
    function Lay(cd)
        if L.ledger then
            -- The card's width. Its settings in a band under its row, a shade darker and the card's width (no box in a
            -- box), their names at the edge of the feature's name, rows of 40 with a line between, the controls
            -- under its switch; a sub-heading likewise, a drawing (a tree, a list) the band's width.
            cd.full = true
            local inner = L.colW - 2
            cd.frame:SetWidth(inner + 2)
            local top0 = cd.top - HEAD
            local y = top0
            cd.items = {}
            local rows, firstRow = 0, true
            for _, it in ipairs(cd.flow) do
                local r, x, top = it.r, 1, y
                if it.kind == "row" then
                    y = y - PlaceRow(r, x, top, inner, "ledger")
                    r.line:SetShown(not firstRow)
                    firstRow = false
                    rows = rows + 1
                else
                    if it.kind == "sub" then x = INDENT - 17 end
                    r:SetSize(inner - x + 1, it.h)
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", x, top)
                    if it.kind == "sub" and r.line then r.line:Hide() end
                    y = y - it.h
                    firstRow = true
                end
                cd.items[#cd.items + 1] = { r, x, top }
                if it.e then it.e.y, it.e.y0 = top, top end
            end
            cd.options = #cd.flow > 0
            if cd.options then
                y = y - 4
                if not cd.band then
                    cd.band = CreateFrame("Frame", nil, c)
                    cd.band:SetFrameLevel(cd.frame:GetFrameLevel() + 1)
                    S.Fill(cd.band, S.C.well)
                    local line = cd.band:CreateTexture(nil, "BORDER")
                    line:SetPoint("TOPLEFT") line:SetPoint("TOPRIGHT") S.Hair(line, "h")
                    S.Set(line, S.C.line)
                end
                cd.band:SetSize(inner, top0 - y)
                cd.band:ClearAllPoints()
                cd.band:SetPoint("TOPLEFT", 1, top0)            -- (where it is as built: Reflow moves it with the card)
                table.insert(cd.items, 1, { cd.band, 1, top0 })
                -- "N settings" and its arrow, before the switch: a click on the row opens or shuts them
                local f = cd.frame
                if not cd.more then
                    cd.more = S.Text(f, 12, S.C.muted)
                    cd.arrow = f:CreateTexture(nil, "ARTWORK")
                    cd.arrow:SetSize(10, 10)
                    cd.arrow:SetVertexColor(unpack(S.C.muted))
                    cd.arrow:SetPoint("RIGHT", f, "TOPRIGHT", f.switch and -68 or -16, -HEAD / 2)
                    cd.more:SetPoint("RIGHT", cd.arrow, "LEFT", -6, 0)
                    local head, mine = cd.head, cd
                    head:SetFrameLevel(f:GetFrameLevel())      -- (under its switch, which keeps its own clicks)
                    head:EnableMouse(true)
                    head:SetScript("OnMouseUp", function() L.SetOpen(mine, not IsOpen(mine)) end)
                end
                local n = rows > 0 and rows or 1
                cd.more:SetText(n == 1 and "1 setting" or (n .. " settings"))
            end
            return y
        end
        local full = cd.wide
        for _, it in ipairs(cd.flow) do if it.kind == "block" then full = true end end
        cd.full = full and true or false
        local inner = (full and L.colW or L.half) - 2
        cd.frame:SetWidth(inner + 2)
        local half = math.floor(inner / 2)
        local y, col, rowTop = cd.top - HEAD, 0, nil
        cd.items = {}
        for _, it in ipairs(cd.flow) do
            local r, x, top = it.r, 1, nil
            if it.kind == "row" and full and not r.wide and col == 1 then
                x, top = 1 + half, rowTop
                PlaceRow(r, x, top, inner - half, "right")
                col = 0
            elseif it.kind == "row" then
                top = y
                local h = PlaceRow(r, x, top, (not full or r.wide) and inner or half,
                    not full and "single" or r.wide and "wide" or "left")
                rowTop, y = top, y - h
                col = (full and not r.wide) and 1 or 0
            else
                -- a sub-heading or a drawing: the card's whole width
                top, col = y, 0
                r:SetSize(inner, it.h)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", x, top)
                y = y - it.h
            end
            cd.items[#cd.items + 1] = { r, x, top }
            if it.e then it.e.y, it.e.y0 = top, top end
        end
        return y
    end
    -- Something of its own in a card, the card's whole width and as tall as it needs: a preview.
    -- Refreshed with the page's controls when it has a Refresh.
    function L.Block(frame, h)
        if card and card.flow then
            frame:SetParent(c)
            frame:SetSize(L.colW - 2, h)
            frame:SetFrameLevel(card.frame:GetFrameLevel() + 2)
            card.flow[#card.flow + 1] = { kind = "block", r = frame, h = h }
            if frame.Refresh then controls[#controls + 1] = frame end
            return frame
        end
        local inset = card and 1 or 0
        L.col = 0
        frame:SetParent(c)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", inset, L.y)
        frame:SetSize(L.colW - 2 * inset, h)
        if card then
            frame:SetFrameLevel(card.frame:GetFrameLevel() + 2)
            card.items[#card.items + 1] = { frame, inset, L.y }
        end
        L.y = L.y - h
        if frame.Refresh then controls[#controls + 1] = frame end
        return frame
    end
    -- A small heading inside the card: the rows under it are still this card's - this feature's - and
    -- are only set apart. (A card of its own for "Look" or "Colours" left you guessing whose look.)
    function L.Sub(text)
        L.col = 0
        local h = 26
        local r = CreateFrame("Frame", nil, c)
        r:SetSize(L.colW - (card and 2 or 0), h)
        if card and card.flow then
            r:SetFrameLevel(card.frame:GetFrameLevel() + 2)
            card.rows[#card.rows + 1] = r
            card.flow[#card.flow + 1] = { kind = "sub", r = r, h = h }
        else
            r:SetPoint("TOPLEFT", card and 1 or 0, L.y)
        end
        if card and not card.flow then
            r:SetFrameLevel(card.frame:GetFrameLevel() + 2)
            card.rows[#card.rows + 1] = r
            card.items[#card.items + 1] = { r, 1, L.y }
        end
        local line = r:CreateTexture(nil, "BORDER")
        line:SetPoint("TOPLEFT", 12, 0)
        line:SetPoint("TOPRIGHT", -12, 0)
        S.Hair(line, "h")
        S.Set(line, S.C.line)
        r.line = line
        local t = S.Text(r, 10, L.ledger and S.C.muted or S.C.accent)
        t:SetPoint("BOTTOMLEFT", 16, 5)
        t:SetText((text or ""):upper())
        if not (card and card.flow) then L.y = L.y - h end
        return r
    end
    -- a card's own details: shown when you rest on its head (the rows under it have theirs)
    function L.HeadRow(f, title)
        local hit = CreateFrame("Frame", nil, c)
        hit:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        hit:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)          -- (it takes no clicks: the link and the switch still do)
        hit:SetHeight(HEAD - 2)
        hit.hl = S.Fill(hit, S.C.hover, "BACKGROUND", 1)
        hit.hl:Hide()
        hit.title = title
        rows[#rows + 1] = hit
        return hit
    end
    return L
end

-- Quest rewards, on the QoL tab: a section of rows, the priority list, then the rewards you chose
-- by hand (as many as there are, so it goes last on its page).
local rew = {}

local function BuildRewards(L)
    local c, colW = L.c, L.colW
    local Section, Row = L.Section, L.Row
    Section("Quest rewards", "set per class", { icon = 134939, find = "pick quest rewards hand in",
        master = { function() return YR:RewardSettings(ViewClass()).on end, function(on) YR:RewardSettings(ViewClass()).on = on end } })
    Row("Class", ClassPicker(c), "The class whose reward settings you are viewing. Each class has its own.")
    Row("About quest rewards", S.Text(c, 12, S.C.muted),
        "Chooses a reward and hands the quest in when it offers a choice, up to the level below. The choice"
        .. " is final. Off until you turn it on. Hold Shift when handing in to choose yourself.")
    Row("Up to level", RowSlider(c, 1, 60, 1, function() return YR:RewardSettings(ViewClass()).maxLevel end,
        function(v) YR:RewardSettings(ViewClass()).maxLevel = v end))
    Row("Reuse my earlier choice", S.Check(c, function() return YR:RewardSettings(ViewClass()).remember end,
        function(on) YR:RewardSettings(ViewClass()).remember = on end), "Takes the reward you picked by hand for the same quest before.")
    Row("Ask when a green is offered", S.Check(c, function() return YR:RewardSettings(ViewClass()).greenStop end,
        function(on) YR:RewardSettings(ViewClass()).greenStop = on end),
        "Leaves the choice to you when a green or better item is among the rewards. RestedXP's own picks"
        .. " wait too. Hold Shift when talking to an NPC to stop all quest automation for that window.")
    local fallback = S.Dropdown(c, 170, { { "value", "The most valuable" }, { "ask", "Let me choose" } }, function(v)
        YR:RewardSettings(ViewClass()).fallback = v
        YR:RefreshWindow()
    end)
    function fallback:Refresh() self:SetValue(YR:RewardSettings(ViewClass()).fallback == "value" and "The most valuable" or "Let me choose") end
    Row("If nothing on the list is offered", fallback)
    L.Break()
    local y = L.y
    local tail = L.Tail()       -- under the cards, and up with them as they fold

    y = y - 10
    local t = S.Text(tail, 12, S.C.muted)
    t:SetPoint("TOPLEFT", 4, y)
    t:SetText("Priority: the first kind on offer is taken. Switch off the kinds you never want.")
    y = y - 20
    rew.order = {}
    for i = 1, #YR.REWARD_KINDS do
        local r = CreateFrame("Frame", nil, tail)
        r:SetSize(colW, 30)
        r:SetPoint("TOPLEFT", 0, y)
        S.Fill(r, (i % 2 == 1) and S.C.card or ZEBRA)
        r.num = S.Text(r, 12, S.C.muted)
        r.num:SetPoint("LEFT", 12, 0)
        r.label = S.Text(r, 13)
        r.label:SetPoint("LEFT", 40, 0)
        r.switch = S.Check(r, function() local db = YR:RewardSettings(ViewClass()) return not db.off[db.order[i]] end,
            function(on) local db = YR:RewardSettings(ViewClass()) db.off[db.order[i]] = (not on) or nil YR:RefreshWindow() end)
        r.switch:SetPoint("RIGHT", -72, 0)
        local function Swap(d)
            local db = YR:RewardSettings(ViewClass())
            local b = i + d
            if b < 1 or b > #db.order then return end
            db.order[i], db.order[b] = db.order[b], db.order[i]
            YR:RefreshWindow()
        end
        local up = S.IconButton(r, "up", function() Swap(-1) end, "Higher")
        up:SetPoint("RIGHT", -36, 0)
        local down = S.IconButton(r, "down", function() Swap(1) end, "Lower")
        down:SetPoint("RIGHT", -10, 0)
        rew.order[i] = r
        y = y - 30
    end

    y = y - 18
    local h = S.Text(tail, 12, S.C.accent)
    h:SetPoint("TOPLEFT", 4, y)
    h:SetText("REWARDS YOU CHOSE YOURSELF")
    y = y - 22
    rew.chosenY, rew.chosenRows, rew.content, rew.width, rew.L = y, {}, tail, colW, L
    L.Length(-y + 28 * 20)
end

local function RefreshRewards()
    local db = YR:RewardSettings(ViewClass())
    for i, r in ipairs(rew.order) do
        local kind = db.order[i]
        r.num:SetText(i)
        r.label:SetText(KIND_LABEL[kind] or kind)
        r.label:SetTextColor(unpack(db.off[kind] and S.C.muted or S.C.text))
        r.switch:Refresh()
    end
    local list = {}
    for quest, e in pairs(db.chosen) do list[#list + 1] = { quest = quest, e = e } end
    table.sort(list, function(a, b) return (a.e.title or "") < (b.e.title or "") end)
    for i = 1, math.max(#list, #rew.chosenRows) do
        local r = rew.chosenRows[i]
        if not r and list[i] then
            r = CreateFrame("Frame", nil, rew.content)
            r:SetSize(rew.width, 28)
            r:SetPoint("TOPLEFT", 0, rew.chosenY - (i - 1) * 28)
            S.Fill(r, (i % 2 == 1) and S.C.card or ZEBRA)
            r.label = S.Text(r, 13)
            r.label:SetPoint("LEFT", 12, 0)
            r.x = S.IconButton(r, "close", function() YR:RewardSettings(ViewClass()).chosen[r.quest] = nil YR:RefreshWindow() end,
                "Forget this choice", S.C.danger)
            r.x:SetPoint("RIGHT", -8, 0)
            rew.chosenRows[i] = r
        end
        if r then
            if list[i] then
                r:Show()
                r.quest = list[i].quest
                r.label:SetText((list[i].e.title or ("Quest " .. list[i].quest)) .. "   |cffffd24a" .. (list[i].e.name or "") .. "|r")
            else
                r:Hide()
            end
        end
    end
    -- as long as the list: more than twenty remembered choices could not be scrolled to
    if rew.L and rew.chosenY then rew.L.Length(-rew.chosenY + 28 * math.max(#list, 2) + 60) end
    if not rew.none then
        rew.none = S.Text(rew.content, 12, S.C.muted)
        rew.none:SetPoint("TOPLEFT", 12, rew.chosenY - 6)
        rew.none:SetText("None yet. Hold Shift when handing in a quest and pick a reward: it's remembered here.")
    end
    rew.none:SetShown(#list == 0)
end


-- ---------------------------------------------------------------------------
-- Character setup: what a new character gets from your main, part by part
-- ---------------------------------------------------------------------------
local setup = { controls = {} }

-- A row in a menu down the left, as Quality of life's menu has them: its icon, its name, the one picked lit
-- in the accent with a bar at its edge.
local function SideItem(parent, icon, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(NAV_W - 16, 21)
    b.bg = S.Fill(b, { 0, 0, 0, 0 })
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT") b.bar:SetPoint("BOTTOMLEFT") b.bar:SetWidth(2)
    S.Set(b.bar, S.C.accent)
    b.bar:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(20, 20)
    b.icon:SetPoint("LEFT", 10, 0)
    b.icon:SetTexture(icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text = S.Text(b, 13, S.C.sub)
    b.text:SetPoint("LEFT", 38, 0)
    b.text:SetText(label)
    function b:Select(on)
        self.selected = on
        self.bg:SetColorTexture(unpack(on and S.C.accentD or { 0, 0, 0, 0 }))
        self.bar:SetShown(on)
        self.text:SetTextColor(unpack(on and S.C.text or S.C.sub))
        self.icon:SetDesaturated(not on)
        self.icon:SetAlpha(on and 1 or 0.8)
    end
    b:SetScript("OnEnter", function(self) if not self.selected then self.bg:SetColorTexture(unpack(S.C.hover)) end end)
    b:SetScript("OnLeave", function(self) if not self.selected then self.bg:SetColorTexture(0, 0, 0, 0) end end)
    b:SetScript("OnClick", onClick)
    b:Select(false)
    return b
end

local function BuildSetup(page)
    local YS = YR.Setup
    local o = function() return YS:Options(ViewClass()) end
    local function Mine() return ViewClass() == select(2, UnitClass("player")) end
    local function Said(ok, why) if not ok and why then YR.Print(why) end YR:RefreshWindow() end

    -- The top: what this character's bars and its interface are on, and what people come here to do -
    -- save them on the character they play, put them on a new one. One row for each. (Save interface
    -- was the third row of the Interface tab, and Save bars a row called "Copy" on the Profiles tab.)
    local card = CreateFrame("Frame", nil, page)
    card:SetPoint("TOPLEFT", 16, -14)
    card:SetPoint("TOPRIGHT", -16, -14)
    card:SetHeight(128)
    S.Fill(card, S.C.card)
    S.Border(card)
    setup.saved = S.Text(card, 14)
    setup.saved:SetPoint("TOPLEFT", 14, -12)
    setup.note = S.Text(card, 12, S.C.muted)
    setup.note:SetPoint("TOPLEFT", 14, -33)
    local rule = card:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", 1, -64)
    rule:SetPoint("TOPRIGHT", -1, -64)
    S.Hair(rule, "h")
    rule:SetColorTexture(unpack(S.C.line))
    setup.ui = S.Text(card, 14)
    setup.ui:SetPoint("TOPLEFT", 14, -76)
    setup.uiNote = S.Text(card, 12, S.C.muted)
    setup.uiNote:SetPoint("TOPLEFT", 14, -97)
    -- the words under it: what a profile is - or, when you've changed a choice since the profile was
    -- last put on this character, that it isn't on your bars yet
    -- One line that says where this character stands, and the one thing to do next (if anything).
    function setup.Pending()
        local _, class = UnitClass("player")
        local p = YS:Profile(ViewClass())
        local char = _G.YippSetupCharDB
        local text, gold
        if ViewClass() ~= class then
            text = "You are viewing another class. Pick your own class to change this character."
        elseif not (p and p.slots and next(p.slots)) then
            text = "This profile is empty. Click Plan bars: it starts from your current bars."
        elseif not (char and char.applied) then
            text, gold = "Not on this character yet. Its own bars and macros are kept: Put back, Bars tab.", true
        elseif YS.ChoicesPending and YS.ChoicesPending() then
            text, gold = "Settings changed since the last apply. Click Apply to update your bars.", true
        else
            text = "Applied. A change you make to your bars stays yours: Save bars puts it in the profile."
        end
        setup.note:SetText(text)
        setup.note:SetTextColor(unpack(gold and S.C.gold or S.C.muted))
    end
    setup.Pending()
    -- The interface's line: which one, and whether it is on this character.
    function setup.UIPending()
        local text, gold
        if not YS:SharedUI() then
            text = "Nothing saved yet. Save interface on the character whose screen you want on the others."
        elseif YS.UISource() == YS.PlayerKey() then
            text = "Saved from this character. Save it again after a change."
        elseif YS.UIOn() and YS.UIBehind() then
            text, gold = "Saved again on another character since it was put on here. Apply to take the change.", true
        elseif YS.UIOn() then
            text = "On this character."
        else
            text, gold = "Not on this character yet. Apply asks first; game settings and keys can be undone.", true
        end
        setup.uiNote:SetText(text)
        setup.uiNote:SetTextColor(unpack(gold and S.C.gold or S.C.muted))
    end
    -- (bars only, as it says: plain Apply put the interface on too - chat, Edit Mode, keys, game settings -
    -- and asked nothing on a new character; found 2026-10-14 going over what Headstart can change)
    local apply = S.Button(card, "Apply bars", function() YS:Apply(nil, nil, { barsOnly = true }) YR:RefreshWindow() end, "primary", 130)
    apply:SetPoint("TOPRIGHT", -12, -19)
    local save = S.Button(card, "Save bars", function() YS:Copy() YR:RefreshWindow() end, nil, 130)
    save:SetPoint("RIGHT", apply, "LEFT", -8, 0)
    save.tip = "Saves this character's bars, macros and items into the active profile. Asks before replacing one. With bar"
        .. " changes saved automatically (Profiles tab), rarely needed"
    local plan = S.Button(card, "Plan bars...", function() YR.OpenPlanner() end, nil, 120)
    plan:SetPoint("RIGHT", save, "LEFT", -8, 0)
    plan.tip = "Opens the bar planner: drag any spell your class can learn onto a button, also ones you don't know yet"
    local applyUI = S.Button(card, "Apply interface", function() YS:AskInterface() end, "primary", 130)
    applyUI:SetPoint("TOPRIGHT", -12, -83)
    applyUI.tip = "Puts the saved interface on this character, after asking. What it brings is chosen on the Interface tab."
        .. " Bars and macros are not touched. Game settings and keys can be undone; chat windows and the Edit Mode layout can't"
    local saveUI = S.Button(card, "Save interface", function() YS:SaveInterface() YR:RefreshWindow() end, nil, 130)
    saveUI:SetPoint("RIGHT", applyUI, "LEFT", -8, 0)
    saveUI.tip = "Saves this character's chat windows, Edit Mode layout, game settings, key bindings, graphics and sound, camera"
        .. " and RestedXP look as the interface it uses. Asks first when it was last saved on another character. Bars are not changed"
    setup.apply, setup.save, setup.plan, setup.applyUI, setup.saveUI = apply, save, plan, applyUI, saveUI
    for _, t in ipairs({ setup.saved, setup.note }) do
        t:SetPoint("RIGHT", plan, "LEFT", -16, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
    end
    for _, t in ipairs({ setup.ui, setup.uiNote }) do
        t:SetPoint("RIGHT", saveUI, "LEFT", -16, 0)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
    end

    -- Four short pages instead of one long one, picked in the menu on the left as Quality of life's pages are
    -- (they were chips above the page, and the menu side held a paragraph of text).
    local TABS = { { "profiles", "Profiles", 134166 }, { "bars", "Bars", 133742 }, { "interface", "Interface", 134063 },
        { "new", "New characters", 135955 } }
    local tabs, rows = {}, {}
    local function ShowTab(key)
        setup.tab = key
        for k, f in pairs(tabs) do f:SetShown(k == key) end
        for k, r in pairs(rows) do r:Select(k == key) end
    end
    setup.nav = CreateFrame("Frame", nil, ui.sideS)
    setup.nav:SetPoint("TOPLEFT", 0, -56)
    setup.nav:SetSize(NAV_W, #TABS * 23)
    for i, t in ipairs(TABS) do
        local key = t[1]
        rows[key] = SideItem(setup.nav, t[3], t[2], function() ShowTab(key) end)
        rows[key]:SetPoint("TOPLEFT", 8, -(i - 1) * 23)
        local f = CreateFrame("Frame", nil, page)
        f:SetPoint("TOPLEFT", 0, -152)
        f:SetPoint("BOTTOMRIGHT")
        tabs[key] = f
    end
    local L, Section, Row
    local need      -- the macro count further down: every choice it depends on asks it to count again
    local function Recount() if need then need:Refresh() end setup.Pending() end
    local function Sw(key) local b = S.Check(L.c, function() return o()[key] end, function(on) o()[key] = on Recount() end) return b end
    -- the rows that follow go on this tab
    local function Page(key)
        if L then
            L.Break()
            L.Reflow()
            L.c:SetHeight(-(L.bottom or L.y) + 20)
        end
        L = RowPage(tabs[key], setup.controls, 186, nil, true)
        Section, Row = L.Section, L.Row
    end

    -- ------------------------------------------------------------------ Profiles
    Page("profiles")
    Section("Profiles", "named sets of bars, one per role", { icon = 134166 })
    Row("Class", ClassPicker(L.c), "The class whose profiles and settings you are viewing. Each class has its own.")
    local layout
    layout = S.Dropdown(L.c, 200, function()
        local out = {}
        for _, name in ipairs(YS.LayoutNames(ViewClass())) do out[#out + 1] = { name, name } end
        return out
    end, function(name)
        if Mine() and name ~= YS.LayoutName() then Said(YS.LayoutSwitch(name)) end      -- (a character never set up: asked first)
    end)
    function layout:Refresh()
        self:SetValue(Mine() and YS.LayoutName() or YS.LayoutNames(ViewClass())[1])
        self:SetEnabled(Mine() and not InCombatLockdown())
    end
    Row("Active profile", layout, "The profile this character uses. Pick another to switch: your current bars are saved to the old"
        .. " profile first, and only the buttons that differ change. Also on the minimap button's"
        .. " right-click menu, a key binding, and /headstart profile <name>.")
    local naming = CreateFrame("Frame", nil, L.c)
    naming:SetSize(330, 24)
    naming.input = S.Input(naming, { width = 150, placeholder = "A name: Tank, Healer..." })
    naming.input:SetPoint("LEFT")
    naming.add = S.Button(naming, "New", function()
        Said(YS.LayoutNew(naming.input:GetText()))
        naming.input:SetText("")
    end, nil, 80)
    naming.add:SetHeight(24)
    naming.add:SetPoint("LEFT", naming.input, "RIGHT", 6, 0)
    naming.add.tip = "Saves your current bars as a new profile with this name, and switches to it"
    naming.rename = S.Button(naming, "Rename", function()
        Said(YS.LayoutRename(YS.LayoutName(), naming.input:GetText()))
        naming.input:SetText("")
    end, nil, 80)
    naming.rename:SetHeight(24)
    naming.rename:SetPoint("LEFT", naming.add, "RIGHT", 6, 0)
    naming.rename.tip = "Give the profile you are on this name"
    function naming:Refresh()
        self.add:SetEnabled(Mine())
        self.rename:SetEnabled(Mine())
    end
    Row("New profile", naming, "Type a name and click New to save your current bars as a new profile and switch to it. Rename"
        .. " gives the active profile that name.")
    StaticPopupDialogs["HEADSTART_DELETE_LAYOUT"] = {
        text = "Headstart: delete the profile %s?\n\nYour bars stay as they are, and you switch to the class's first profile.",
        button1 = "Delete", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(_, name) Said(YS.LayoutDelete(name)) end,
    }
    local del = S.Button(L.c, "Delete", function()
        local name = YS.LayoutName()
        StaticPopup_Show("HEADSTART_DELETE_LAYOUT", name, nil, name)
    end, nil, 90)
    function del:Refresh() self:SetEnabled(Mine() and YS.LayoutName() ~= YS.LayoutNames()[1]) end
    Row("Delete profile", del, "Deletes the active profile. Asks first. A class's first profile can't be deleted.")

    Section("This profile", "what it saves besides bars", { icon = 134063 })
    local ownUI = S.Check(L.c, function() return Mine() and YS.ProfileOwnUI() end, function(on)
        if Mine() then YS.SetProfileOwnUI(on) end
        YR:RefreshWindow()
    end)
    Row("Include interface", ownUI, "Remembers which Edit Mode layout is on, which extra bars show and where RestedXP's windows"
        .. " are, and puts them back when you switch to this profile. It remembers which layout, not what is in it: give each"
        .. " profile its own layout in Edit Mode first. Off: switching profile only changes your bars.")
    -- ("Save bar changes automatically" was here: a profile changes only when you plan it or Save bars - the owner,
    -- 2026-11-18)
    -- ("Switch by itself" is gone: a profile goes on only after you say so - the owner, 2026-11-18)
    local SPEC = { { "ask", "Ask me" }, { "off", "Nothing" } }
    local spec
    spec = S.Dropdown(L.c, 200, SPEC, function(v) YippSetupDB.specAsk = v ~= "ask" and v or nil spec:Refresh() end)
    function spec:Refresh() for _, x in ipairs(SPEC) do if x[1] == YS.SpecAsk() then self:SetValue(x[2]) end end end
    Row("On spec change", spec, "What happens when you change spec. Headstart remembers the profile you used in each spec, and"
        .. " can ask to switch, or do nothing. Only applies when the class has more than one"
        .. " profile.")

    -- ------------------------------------------------------------------ Bars
    Page("bars")
    Section("Spells", nil, { icon = 133742 })
    Row("Class spells", Sw("classSpells"), "Places every spell you know on its planned button. Spells you learn later go on their button"
        .. " when you learn them.")
    Row("Placeholder range (levels)", S.Stepper(L.c, function() return YS.Ahead(o()) end, function(v) o().ahead = v Recount() end, 0, 60, 1, 110),
        "A spell you will learn within this many levels gets a question-mark placeholder on its button."
        .. " Later spells leave the button empty until learned. Each placeholder uses one of the character's"
        .. " 30 macros. Talent spells never get a placeholder.")
    local BUTTONS = {
        { "placeholder", "A ? until I learn it" },
        { "spells", "Empty until I learn it" },
        { "macros", "Always a macro" },
    }
    local buttons
    buttons = S.Dropdown(L.c, 200, BUTTONS, function(v) o().spellButtons = v buttons:Refresh() Recount() end)
    function buttons:Refresh()
        local cur = YS.SpellButtons(o())
        for _, b in ipairs(BUTTONS) do if b[1] == cur then self:SetValue(b[2]) end end
    end
    Row("Unlearned spells", buttons, "Placeholder: a question-mark macro holds the button and is replaced by the spell when you learn"
        .. " it. Empty: the button stays empty until you learn the spell, and no macros are made. Always a"
        .. " macro: every class spell is a \"#showtooltip /cast\" macro, which can reach the character's macro"
        .. " limit.")
    need = CreateFrame("Frame", nil, L.c)
    need:SetSize(220, 24)
    need.text = S.Text(need, 13)
    need.text:SetPoint("RIGHT")
    function need:Refresh()
        local n, limit = YS:MacrosNeeded(YS:Profile(ViewClass()), o(), ViewClass())
        self.text:SetText(("%d of %d"):format(n, limit))
        self.text:SetTextColor(unpack(n > limit and S.C.danger or n > limit - 5 and S.C.gold or S.C.text))
    end
    Row("Character macros needed", need, "How many of the character's 30 macro slots this profile and these settings need: your own"
        .. " macros, mouseover spells and placeholders. Apply stops at the limit. Account macros are not"
        .. " counted.")
    Row("Racial spells", Sw("racials"), "Stoneform, Shadowmeld and similar.")
    Row("Profession spells", Sw("professions"), "Find Minerals, Smelting, Cooking and similar. Each is placed when you learn the profession.")
    local mo = S.Input(L.c, { width = 200, placeholder = "e.g. Purify, Holy Light", onCommit = function(t) o().mouseover = t Recount() end })
    function mo:Refresh() if not self:HasFocus() then self:SetValue(o().mouseover) end end
    Row("Mouseover macros", mo, "Spells listed here are placed as /cast [@mouseover] macros: cast on the unit under your mouse,"
        .. " otherwise on yourself. Separate names with commas.")

    Section("Macros and items", nil, { icon = 134394 })
    Row("Your own macros", Sw("macros"))
    Row("AutoFeed's macros", Sw("autofeed"), "The AutoFeed macros on your main's bars. AutoFeed makes them on this"
        .. " character if it hasn't yet, and keeps them filled with your best food, water and potions."
        .. (YR.Setup:AutoFeedLoaded() and "" or "\n\nAutoFeed isn't loaded right now, so these slots stay empty."))
    Row("Items I don't carry", Sw("items"), "Places items from the profile that this character doesn't have yet. Items the character carries,"
        .. " like the hearthstone, are always placed.")

    Section("Before applying", nil, { icon = 134520 })
    Row("Clear bars first", Sw("clearBars"), "Empties every action bar before applying. Off: saved buttons replace what is there, and buttons"
        .. " that are empty in the profile leave yours alone.")
    Row("Delete old character macros", Sw("clearMacros"), "Deletes this character's own macros before applying. Account macros and AutoFeed's are never"
        .. " touched.")

    -- (the three ways back sat at the end of "Before applying", where nobody looked for them)
    Section("Put back", "undo what Headstart changed here", { find = "undo revert reset restore remove before headstart", icon = 134376 })
    local undo = S.Button(L.c, "Undo", function() YS:Undo() end, nil, 90)
    function undo:Refresh()
        local char = _G.YippSetupCharDB          -- this character's saved table (Setup.lua fills it at login)
        self:SetEnabled(type(char) == "table" and (char.backup ~= nil or char.uiBackup ~= nil))
    end
    Row("Undo last change", undo, "Puts this character's bars, macros and game settings back as they were before the last change"
        .. " Headstart made to them: an apply, the planner or a switch of profile. Press again to go a step further back"
        .. " (five are kept). Mounts and toys on bars can't be placed by an addon. Also /ysetup undo")
    local before = S.Button(L.c, "Put back", function() YS:Undo(true) end, nil, 90)
    function before:Refresh()
        local char = _G.YippSetupCharDB
        self:SetEnabled(type(char) == "table" and char.first ~= nil)
    end
    Row("Bars before Headstart", before, "Puts this character's bars and macros back as they were the first time you opened"
        .. " Character setup on it, whatever was applied since. That copy is kept for good. Also /ysetup undo first")
    Row("Everything before Headstart", S.Button(L.c, "Put back...", function() YR.AskPutBack() end, nil, 110),
        "Puts back everything Headstart changed: this character's bars, macros, key bindings, game settings, Edit Mode layout"
        .. " and chat windows as they were before its first change, and turns quality of life and Character setup off. Asks"
        .. " first. Also on the General page, and /headstart putback")

    -- ------------------------------------------------------------------ Interface
    Page("interface")
    Section("Interface", "chat, Edit Mode and game settings, shared by every class", { icon = 134063 })
    local function UINames()
        local out = {}
        for _, name in ipairs(YS.UINames()) do out[#out + 1] = { name, name } end
        return out
    end
    local uiPick = S.Dropdown(L.c, 200, UINames, function(name) Said(YS.UIPick(name)) end)
    function uiPick:Refresh()
        self:SetValue(YS:SharedUI() and YS.UIName() or "none saved yet")
        self:SetEnabled(#YS.UINames() > 0)
    end
    Row("This character uses", uiPick, "The saved interface this character is on. Picking another changes nothing on screen: Apply interface"
        .. " (at the top) puts it on.")
    local uiNaming = CreateFrame("Frame", nil, L.c)
    uiNaming:SetSize(330, 24)
    uiNaming.input = S.Input(uiNaming, { width = 150, placeholder = "A name: Main, Healer..." })
    uiNaming.input:SetPoint("LEFT")
    uiNaming.add = S.Button(uiNaming, "Save as", function()
        local name = strtrim(uiNaming.input:GetText() or "")
        if name == "" then Said(false, "it needs a name.") return end
        YS:SaveInterface(name)
        uiNaming.input:SetText("")
    end, nil, 80)
    uiNaming.add:SetHeight(24)
    uiNaming.add:SetPoint("LEFT", uiNaming.input, "RIGHT", 6, 0)
    uiNaming.add.tip = "Saves this character's interface under this name, and puts the character on it"
    uiNaming.rename = S.Button(uiNaming, "Rename", function()
        Said(YS.UIRename(YS.UIName(), uiNaming.input:GetText()))
        uiNaming.input:SetText("")
    end, nil, 80)
    uiNaming.rename:SetHeight(24)
    uiNaming.rename:SetPoint("LEFT", uiNaming.add, "RIGHT", 6, 0)
    uiNaming.rename.tip = "Give the interface this character uses this name"
    function uiNaming:Refresh() self.rename:SetEnabled(YS:SharedUI() ~= nil) end
    Row("New interface", uiNaming, "Type a name and click Save as to keep this character's interface as a second one, for a healer"
        .. " or a tank for example. Rename gives the one this character uses that name.")
    StaticPopupDialogs["HEADSTART_DELETE_UI"] = {
        text = "Headstart: delete the saved interface %s?\n\nNothing on screen changes. Characters that used it go back to the one new characters get.",
        button1 = "Delete", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(_, name) Said(YS.UIDelete(name)) end,
    }
    local uiDel = S.Button(L.c, "Delete", function()
        local name = YS.UIName()
        StaticPopup_Show("HEADSTART_DELETE_UI", name, nil, name)
    end, nil, 90)
    function uiDel:Refresh() self:SetEnabled(YS:SharedUI() ~= nil and YS.UIName() ~= YS.UIDefault()) end
    Row("Delete interface", uiDel, "Deletes the interface this character uses. Asks first. The one new characters get can't be deleted.")
    -- ("Keep it up to date" was here: an interface is saved by Save interface and put on by Apply, nothing else -
    -- the owner, 2026-11-18)

    Section("What Apply interface brings", "for every character", { icon = 134063 })
    Row("Game settings", Sw("settings"), "What the Options window's own pages set: controls, mouse and camera, combat, names and nameplates,"
        .. " raid frames, social, map coordinates, accessibility. Not the language, the network or which help tips you have seen."
        .. " The resource display and the swing timer go on the first time only: after that they are the character's own.")
    Row("Key bindings", Sw("keys"), "Your keys as they were where the interface was saved, action by action - a default you took off"
        .. " stays off. Saved as the game saves them (the account's, unless you use character-specific bindings). /ysetup undo"
        .. " puts back the keys you had. An interface saved before this was added has none: press Save interface once.")
    Row("Graphics and sound", Sw("graphics"), "The Options window's Graphics and Audio settings: quality, effects, frame rate limits, volumes and"
        .. " which sounds play. The game keeps these per install, so this matters on another one - the live game after the beta."
        .. " Not the monitor, window, resolution or sound device. /ysetup undo puts back what you had. An interface saved before"
        .. " this was added has none: press Save interface once.")
    Row("Edit Mode layout", Sw("editMode"), "Skipped when a UI suite like ElvUI or EllesmereUI is loaded.")
    Row("Visible action bars", Sw("barVisibility"), "Skipped when a bar addon like Bartender or Dominos is loaded.")
    Row("Chat windows", Sw("chat"), "Chat tabs with their names, channels, font size, colours, and docked or floating position."
        .. " A chat tab the saved interface doesn't have is closed, and chat windows can't be put back by undo.")
    Row("Camera distance", Sw("camera"), "Zooms out as far as on the character you copied from. Also applied once to a new character after"
        .. " the intro.")
    -- which levelling guide addon is loaded (YS.GuideAddon): RestedXP's guides are started from here, Polestar picks its own
    Row("Levelling guide: " .. (YS.GuideAddon() or "none found"), Sw("guide"), YS.GuideAddon() == "Polestar"
        and "Found Polestar: it opens with a guide for the race, class, level and zone by itself, so there is nothing to start."
        or YS.GuideAddon() == "RestedXP" and ("Found RestedXP: a new character (level 5 or below) starts on the guide set for its"
        .. " race below. Not set: Headstart's opener for the race where the routes are installed, or else RestedXP's own"
        .. " starter for the race.")
        or "Neither RestedXP nor Polestar is loaded. With RestedXP a new character starts on the guide set for its race; Polestar picks its own.")
    -- which guide, race by race, for the account (the race shown first is this character's): RestedXP's alone
    if YS.GuideAddon() ~= "Polestar" then
        local guideRace = select(2, UnitRace("player")) or "Human"
        local guidePick
        local racePick = S.Dropdown(L.c, 160, YS.GUIDE_RACES, function(r) guideRace = r if guidePick then guidePick:Refresh() end end)
        function racePick:Refresh() for _, x in ipairs(YS.GUIDE_RACES) do if x[1] == guideRace then self:SetValue(x[2]) end end end
        Row("Race", racePick, "The race whose starting guide is shown and set below. Each race has its own, for every character on the"
            .. " account.")
        guidePick = S.Dropdown(L.c, 300, function() return YS.StartGuideChoices(guideRace) end, function(v)
            YS.PickStartGuide(guideRace, v)
            guidePick:Refresh()
        end)
        function guidePick:Refresh() self:SetValue(YS.StartGuideLabel(guideRace)) end
        Row("New characters of that race start on", guidePick, "For every new character of the race above. Every guide RestedXP has"
            .. " loaded that begins at level 1; one for some classes only says so, and a character it isn't for starts on the"
            .. " default instead. Default: Headstart's opener for the race where the routes are installed (the first one that"
            .. " is for the character - the default shown is the one this character would get), or else RestedXP's own starter.")
        Row("RestedXP window positions", S.Check(L.c, function() return o().rxpFrames ~= false end,
            function(on) o().rxpFrames = on Recount() end),
            "Places RestedXP's guide window, arrow, and item and target buttons where they were on the"
            .. " character the interface was saved on.")
    end

    -- ------------------------------------------------------------------ New characters
    Page("new")
    Section("New characters and levelling", nil, { icon = 132307 })
    -- (the setup window offered at a new character's first login, and the setup put on by itself there, were here - the
    -- owner, 2026-11-18: nothing goes on a character unless you press Apply)
    local uiFirst = S.Dropdown(L.c, 200, UINames, function(name) Said(YS.UISetDefault(name)) end)
    function uiFirst:Refresh()
        self:SetValue(YS.UIRecord() and YS.UIDefault() or "none saved yet")
        self:SetEnabled(#YS.UINames() > 1)
    end
    Row("New characters get", uiFirst, "The saved interface a character is on until it has one of its own - the one Apply puts on -"
        .. " when you have saved more than one.")
    Row("Place spells as I learn them", Sw("swap"), "Replaces a placeholder with the real spell, or fills the spell's planned button.")
    -- (The intro cinematic had a switch of its own here, beside Quality of life's Skip cinematics: two
    -- switches for one thing, and turning that one off did not stop this. It follows that one now.)
    L.Break()
    L.Reflow()
    L.c:SetHeight(-(L.bottom or L.y) + 20)
    ShowTab(setup.tab or "profiles")
end

local function RefreshSetup()
    local YS = YR.Setup
    local view = ViewClass()
    local p = YS:Profile(view)
    local _, class = UnitClass("player")
    local name = CLASS_NAME[view] or view
    local profile = view == class and YS.LayoutName() or YS.LayoutNames(view)[1]
    setup.saved:SetText(p and ("%s profile |cffffffff%s|r  |cff8a827a%s|r"):format(name, profile, YS:Describe(p))
        or ("%s profile |cffffffff%s|r  |cff8a827aempty|r"):format(name, profile))
    -- Copy and Set up act on this character, so only while its own class is shown
    setup.Pending()
    setup.apply:SetEnabled(p ~= nil and view == class)
    setup.save:SetEnabled(view == class)
    setup.plan:SetEnabled(view == class)
    -- the interface is the account's: its row is the same whichever class is shown
    local from, at = YS.UISource(), YS.UIScanned()
    setup.ui:SetText(("Interface |cffffffff%s|r  |cff8a827a%s|r"):format(YS.UIName(),
        from and ("saved from " .. from .. (at and (", " .. date("%d %b %H:%M", at)) or "")) or "nothing saved"))
    setup.UIPending()
    setup.applyUI:SetEnabled(YS:SharedUI() ~= nil)
    setup.apply.tip = view ~= class and ("This character is not a " .. name .. ". Pick its class on the Profiles tab")
        or "Puts the profile's bars on this character, using the settings on the Bars tab. Asks first if the character was set up before"

    for _, ctl in ipairs(setup.controls) do if ctl.Refresh then ctl:Refresh() end end
end


-- ---------------------------------------------------------------------------
-- Settings: QoL - the things that help on any character, route or not
-- ---------------------------------------------------------------------------

-- One page per kind of thing, so none of them is a wall of switches. Each keeps its own list of
-- controls to refresh.
local qolPages = {}
-- ---------------------------------------------------------------------------
-- Main switches for the cards whose feature is several settings - choices, sliders, more than one switch - rather
-- than one (the owner, 2026-10-20: "settings without on/off? It shouldn't be like that: everything must be able to
-- be switched on and off, each with its own main switch"). Off puts the card's settings to what they are with the
-- feature off and keeps what you had chosen (YippRouteDB.kept[name]); on puts that back - or, the first time,
-- `first`. It reads as on while any of them isn't off, or since you switched it on.
--   parts: { { read, write, off }, ... }; first: { [part] = value } (or a function giving it); after(on); can(say):
--   whether it can be on at all (another addon it works on is loaded) - it reads off where it can't, and switched on
--   then it says why and stays off (say: true when switched on).
-- Returns { get, set }, as a card's master and an All features card take it.
-- ---------------------------------------------------------------------------
local function Kept(name, parts, first, after, can)
    local function Off(p)
        local v = p[1]()
        return v == p[3] or (p[3] == false and v == nil) or (p[3] == nil and v == false)
    end
    local function IsOn()
        if can and not can() then return false end
        if type(YippRouteDB.cardOn) == "table" and YippRouteDB.cardOn[name] then return true end
        for _, p in ipairs(parts) do if not Off(p) then return true end end
        return false
    end
    local function TurnTo(on)
        YippRouteDB.kept = type(YippRouteDB.kept) == "table" and YippRouteDB.kept or {}
        YippRouteDB.cardOn = type(YippRouteDB.cardOn) == "table" and YippRouteDB.cardOn or {}
        if on and can and not can(true) then return end
        if on then
            local was = YippRouteDB.kept[name] or (type(first) == "function" and first()) or first or {}
            for i, p in ipairs(parts) do if was[i] ~= nil then p[2](was[i]) end end
            YippRouteDB.kept[name], YippRouteDB.cardOn[name] = nil, true
        else
            local was = {}
            for i, p in ipairs(parts) do if not Off(p) then was[i] = p[1]() end end
            YippRouteDB.kept[name] = next(was) and was or nil
            for _, p in ipairs(parts) do p[2](p[3]) end
            YippRouteDB.cardOn[name] = nil
        end
        if after then after(on) end
    end
    return { IsOn, TurnTo }
end
-- a part that is one of Headstart's options (YR.Option: its default counts), or a field that is on only when true
local function OptPart(k, after)
    return { function() return YR.OptionSet(k) end, function(v) YippRouteDB[k] = v and true or false if after then after() end end, false }
end
local function TruePart(k) return { function() return YippRouteDB[k] == true end, function(v) YippRouteDB[k] = v and true or nil end, false } end
local MASTER = {
    invites = Kept("invites", {
        { function() return YR.AcceptInvitesSet() end, function(v) YippRouteDB.acceptInvites = v end, "off" },
        { function() return YR.WhisperInviteSet() end, function(v) YippRouteDB.whisperInvite = v end, "off" },
    }, { "friends", "friends" }),
    reminders = Kept("reminders", { OptPart("remindTrainer"), OptPart("remindTalents", function() YR.TalentNotice() end), OptPart("durability") },
        { true, true, true }),
    dmgSkin = Kept("dmgSkin", { { function()
        local m = YippRouteDB.dmgSkin
        return (m == "headstart" or m == "blizzard") and m or "off"
    end, function(v) YR.SetDamageSkin(v) end, "off" } }, { "headstart" }),
    -- (without RestedXP there is nothing to skin: the switch read On and did nothing - the review, 2026-10-21)
    chatButtons = Kept("chatButtons", {
        { function() return YippRouteDB.chatStrip or "show" end, function(v) YippRouteDB.chatStrip = v ~= "show" and v or nil end, "show" },
        TruePart("chatTTSHide"), TruePart("chatSocialHide"),
    }, { "slim" }, function() YR.BarHideApply() end),
    whisperSound = Kept("whisperSound", { { function() return YippRouteDB.whisperSound or "off" end,
        function(v) YippRouteDB.whisperSound = v ~= "off" and v or nil end, "off" } }, function()
        local list = YR.WhisperSounds()
        for _, o in ipairs(list) do if o[1] ~= "off" and o[1] ~= "file" then return { o[1] } end end
        return {}
    end),
    bagBars = Kept("bagBars", {
        { function() return YippRouteDB.bagBar or "show" end, function(v) YR.SetBarHide("bagBar", v) end, "show" },
        { function() return YippRouteDB.microMenu or "show" end, function(v) YR.SetBarHide("microMenu", v) end, "show" },
    }, { "hover", "hover" }),
    windowScale = Kept("windowScale", {
        { function() return YR.WindowScale("social") end, function(v) YR.SetWindowScale("social", v) end, 100 },
        { function() return YR.WindowScale("lfg") end, function(v) YR.SetWindowScale("lfg", v) end, 100 },
    }),
    bagMove = Kept("bagMove", { TruePart("moveBag"), TruePart("moveReagentBag") }, { true }, function()
        YR.MoverPlace("bag")
        YR.MoverPlace("reagentBag")
    end),
    talentWin = Kept("talentWin", {
        { function() return YR.TalentFade() end, function(v) YR.SetTalentFade(v) end, 0 },
        OptPart("talentFadeSlider", function() YR.TalentFadeApply() end),
        { function() return YR.TalentScale() end, function(v) YR.SetTalentScale(v) end, 100 },
        OptPart("talentEarly", function() YR.ApplyParts() if YR.TalentEarlyApply then YR.TalentEarlyApply() end end),
        OptPart("talentMove", function() YR.TalentPlace() end),
    }, { [2] = true, [5] = true }),
}
--- The main switches of the cards that have several settings (for the tests): { name = { get, set } }.
function YR.CardMasters() return MASTER end

local function QoLPage(key, build)   -- (TOP_CARD: the card of switches every page begins with)
    qolPages[key] = { controls = {} }
    return function(page)
        local L = RowPage(page, qolPages[key].controls, 64, key)
        qolPages[key].L = L
        local c = L.c
        local Section, Row = L.Section, L.Row
        -- what you set, also while the main switch has it all off (it comes back as you left it)
        local function Opt(k) return function() return YR.OptionSet(k) end end
        build(L, c, Section, Row, Opt)
        if key ~= "quests" then   -- (it ends with a list of its own)
            L.Break()
            L.Length(-L.y + 40)
        end
        -- features that are off: their cards under the ones that are on, now and at every refresh
        L.Break()
        L.Reflow()
        local controls = qolPages[key].controls
        controls[#controls + 1] = { Refresh = L.Reflow }
    end
end

-- Quest item buttons (QuestItems.lua): the items a quest gave you that you use, on screen. On the Journey page
-- with the other things of the road (the menu has no room for a page more).
local function QuestItemSections(L, c, Section, Row, Opt)
        Section("Quest item buttons", "the items quests gave you, a click away", { find = "quest items use active items rewards bag",
            icon = 133631, master = { Opt("questItems"), function(on) YippRouteDB.questItems = on YR.QuestItemsApply() end } })
        Row("About quest item buttons", S.Text(c, 12, S.C.muted),
            "A button for each item in your bags that a quest gave you as its reward and that you use, like Really Sticky"
            .. " Glue or a Sprouted Frond - not food and drink, potions, bandages or recipes. A click uses it, as from your bags; its"
            .. " cooldown and how many you have show on it. Shift+right-click takes one off. The buttons change out of combat.")
        Row("Quest items too", S.Check(c, function() return YippRouteDB.questItemsQuest == true end, function(on)
            YippRouteDB.questItemsQuest = on or nil
            YR.QuestItemsApply()
        end), "Also the items the game counts as quest items, with a use: a vial to fill, a sapling to plant.")
        Row("Size", RowSlider(c, 24, 56, 2, function() return tonumber(YippRouteDB.questItemsSize) or 36 end,
            function(v) YippRouteDB.questItemsSize = v ~= 36 and v or nil YR.QuestItemsApply() end))
        local DIRS = { { "row", "In a row" }, { "column", "In a column" } }
        local dir
        dir = S.Dropdown(c, 180, DIRS, function(v)
            YippRouteDB.questItemsVertical = v == "column" or nil
            YR.QuestItemsApply()
            dir:Refresh()
        end)
        function dir:Refresh() self:SetValue(YippRouteDB.questItemsVertical == true and "In a column" or "In a row") end
        Row("Buttons", dir)
        Row("Hidden buttons", S.Button(c, "Show again", function() YR.QuestItemsShowHidden() end, nil, 110),
            "Shift+right-click a button to hide it. This brings back every button you hid on this character.")
end

-- Quests on NPC tooltips (QuestTips.lua) and quest mob markers (NpcMarkers.lua): on the Journey page.
local function QuestTipSections(L, c, Section, Row, Opt)
        Section("Quests on NPC tooltips", "what an NPC has for you", { find = "quest tooltip npc available hand in giver",
            icon = 132049, master = { Opt("questTips"), function(on) YippRouteDB.questTips = on YR.ApplyParts() end } })
        Row("About quests on tooltips", S.Text(c, 12, S.C.muted),
            "An NPC's tooltip lists the quests it has for you: ! to take, ? to hand in. From your RestedXP route (the"
            .. " steps ahead that take or hand in a quest there, marked route), and from what each NPC offered when you"
            .. " talked to it - remembered for all your characters, and listed until you have done the quest. Not in combat."
            .. " With QuestieDB installed - the Questie team's quest database, which works without Questie - every quest an"
            .. " NPC has for you is listed, talked to or not. With Questie's own quests on NPC tooltips on, Questie's are"
            .. " shown and these are left out.")
end

local function NpcMarkerSections(L, c, Section, Row, Opt)
        Section("Quest mob markers", "enemies you need for a quest, on their nameplate", { find = "npc markers nameplate quest mob objective kill loot icon sword",
            icon = 131013, master = { Opt("npcMarkers"), function(on) YippRouteDB.npcMarkers = on YR.ApplyParts() end } })
        Row("About quest mob markers", S.Text(c, 12, S.C.muted),
            "A sword on the nameplate of an enemy you still need for a quest - one to kill, or one that drops what a quest"
            .. " wants - and on the mobs your RestedXP step names. Quest givers show their own ! and ?. With Questie's"
            .. " nameplate icons on, Questie's are shown and these are left out.")
end

-- The camp icon (Camp.lua), the flight timer (Flight.lua) and the boat timer: on the Journey page, the things of
-- the road. (They had a page of their own, two small cards - merged at the owner's asking, 2026-10-14. The world
-- marker and the quest helpers stood here too, until they had a Quests page of their own: 2026-10-20.)
local function RoadSections(L, c, Section, Row, Opt)
        Section("Flight timer", "time left while you fly", { icon = 132239,
            master = { Opt("flightTimer"), function(on) YippRouteDB.flightTimer = on YR:SetFlightTimer(on) end } })
        Row("About the timer", S.Text(c, 12, S.C.muted),
            "Shows where you fly to and from, the time left and the clock time you land. Land lands you at the next"
            .. " flight point on the way, and Blizzard's own Land button is hidden while the card shows. A flight is"
            .. " timed the first time you take it; before that the card uses RestedXP's time or an estimate. Move it"
            .. " with Arrange. /headstart flight shows a sample.")

        Section("Boat timer", "when the boat at your dock leaves", { find = "boat zeppelin ship ferry dock schedule nauticus",
            icon = 134440, master = { Opt("boatTimer"), function(on) YippRouteDB.boatTimer = on YR.BoatTimerApply() end } })
        Row("About the boat timer", S.Text(c, 12, S.C.muted),
            "At a dock or a zeppelin tower: when the boat there gets in and leaves, and on board when it arrives. The"
            .. " times are Headstart's own timetable, kept right by what Headstart players see as they ride: each tells"
            .. " the others in guild and group when a boat left or got in, whether they show this timer or not."
            .. " Shift-drag the timer to move it.")
        Row("On the world map", S.Check(c, function() return YippRouteDB.boatMap ~= false end, function(on)
            YippRouteDB.boatMap = (not on) and false or nil
            YR.BoatTimerApply()
        end), "Your side's boats and zeppelins on the world map, plus the Ratchet boat, each where it is now. Point"
            .. " at one for where it is bound and when it gets in.")

        Section("Camp icon", "lit near a camp, or while its buff runs", { find = "campfire", icon = 135805, master = { Opt("camp"), YR.SetCampIcon } })
        Row("Show the camp's buffs", S.Check(c, Opt("campList"), YR.SetCampList),
            "Lists the stat the camp gives and its shorter buffs with their time left. Buffs can't be read in"
            .. " combat, so the list dims and shows what it last saw.")
        Row("Always show", S.Check(c, Opt("campAlways"), YR.SetCampAlways),
            "Keeps a grey icon on screen away from camps. Off: the icon only shows near a camp or while its"
            .. " buff runs.")
end

-- The quest helpers (the world marker, Waypoint.lua; quest item buttons; quest mob markers; quests on NPC tooltips):
-- the first cards of the Quests page.
local function QuestSections(L, c, Section, Row, Opt)
        Section("World marker", "your map pin, shown in the world", { find = "waypoint map pin marker arrow tomtom navigation poi",
            icon = 132181, master = { Opt("waypoint"), function(on) YippRouteDB.waypoint = on YR.ApplyParts() end } })
        Row("About the world marker", S.Text(c, 12, S.C.muted),
            "Shows your map pin in the world: a mark and how far it is, seen from afar, with an arrow at the"
            .. " screen's edge while it is behind you. Put a pin with Ctrl+click"
            .. " on the world map, or /headstart way 45 62 in the zone you're in; /headstart way alone takes it away.")
        do
            local LOOKS = { { "headstart", "Headstart's" }, { "game", "The game's yellow diamond" } }
            local look
            look = S.Dropdown(c, 220, LOOKS, function(v) YR.WorldMarkerUseGame(v == "game") look:Refresh() end)
            function look:Refresh() self:SetValue(LOOKS[YR.WorldMarkerGameOn and YR.WorldMarkerGameOn() and 2 or 1][2]) end
            Row("Marker", look, "Headstart's: over the NPC's nameplate where it shows, a tooltip with the quests, and only within"
                .. " 400 yards. The game's: its own yellow diamond on the same spot, at any distance (the setting"
                .. " showInGameNavigation). One at a time; the setting goes back as it was when the world marker is off.")
        end
        Row("Follow RestedXP's arrow", S.Check(c, Opt("waypointRXP"), function(on) YippRouteDB.waypointRXP = on YR.ApplyParts() end),
            "Puts your map pin where RestedXP's arrow points, the spot of the step you're on, so the next stop stands in"
            .. " the world. Nothing on a hearth step. A pin of your own is moved when the step changes.")

        QuestItemSections(L, c, Section, Row, Opt)
        NpcMarkerSections(L, c, Section, Row, Opt)
        QuestTipSections(L, c, Section, Row, Opt)
end


local BuildAlts = QoLPage("alts", function(L, c, Section, Row, Opt)
        Section("Characters", "bags, bank and gold of your other characters", { icon = 133785, find = "alts altoholic gold",
            master = { Opt("alts"), function(on) YippRouteDB.alts = on end } })
        Row("Characters window", S.Button(c, "Open", function() YR.AltsToggle() end, nil, 90),
            "Shows each character's level, gold and last login. Pick one to see its bags and bank, or search"
            .. " all of them for an item. Also on the bag button, a key binding, the minimap button's"
            .. " right-click menu, and /headstart alts. A character is recorded when you play it with this on,"
            .. " and its bank when you open it. Soulbound items, quest items and the hearthstone are left out.")
        Row("Bag button", S.Check(c, function() return YippRouteDB.altsBagButton ~= false end, function(on)
            YippRouteDB.altsBagButton = on
            YR.AltsBagButtons()
        end), "Adds a small round mark at the left of the money on your bag. Hover it for every character's gold, click it for"
            .. " the Characters window.")
        Row("Include food, drink and grey items", S.Check(c, function() return YippRouteDB.altsAll == true end,
            function(on) YippRouteDB.altsAll = on end), "Shows food, drink and grey items in the window and in tooltips. Off by default: they are mostly"
            .. " clutter.")
        Row("Item tooltips", S.Check(c, function() return YippRouteDB.altsTooltip ~= false end,
            function(on) YippRouteDB.altsTooltip = on end), "Adds a line to item tooltips with the other characters that have the item: \"Duplo: 4x, bank"
            .. " 12x\".")
        Row("Gold tooltip", S.Check(c, function() return YippRouteDB.altsGold ~= false end,
            function(on) YippRouteDB.altsGold = on end),
            "Hover the coins on your bag to see every character's gold and the total. /headstart gold prints"
            .. " it in chat.")
        StaticPopupDialogs["HEADSTART_FORGET_ALTS"] = {
            text = "Headstart: delete everything recorded about your characters?\n\nEach is recorded again the next time you play it.",
            button1 = "Forget", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
            OnAccept = function() YR.AltsForget() end,
        }
        Row("Forget all characters", S.Button(c, "Forget", function() StaticPopup_Show("HEADSTART_FORGET_ALTS") end, nil, 90),
            "Deletes everything recorded about your characters. Asks first. To forget one character, use"
            .. " Forget in the Characters window.")
end)


-- Group: invites accepted and sent on a whisper, and the quest group finder.
local BuildGroup = QoLPage("group", function(L, c, Section, Row, Opt)
        Section("Invites", "accepted, and sent on a whisper", { find = "auto accept invite whisper inv keyword", icon = 134149,
            master = MASTER.invites })
        local WHO = { { "friends", "Guildies and friends" }, { "anyone", "Anyone" }, { "off", "Nobody" } }
        local function WhoDrop(key, get)
            local d
            d = S.Dropdown(c, 190, WHO, function(v) YippRouteDB[key] = v d:Refresh() end)
            function d:Refresh() for _, o in ipairs(WHO) do if o[1] == get() then self:SetValue(o[2]) end end end
            return d
        end
        Row("Invite on whisper", WhoDrop("whisperInvite", YR.WhisperInviteSet),
            "Invites these players when they whisper you the keyword. Only while you are solo or lead a group"
            .. " with room.")
        local word = CreateFrame("Frame", nil, c)
        word:SetSize(110, 24)
        word.input = S.Input(word, { width = 110, placeholder = "inv", onCommit = function(t)
            YippRouteDB.whisperWord = strtrim(t or "") ~= "" and strtrim(t) or nil
        end })
        word.input:SetPoint("RIGHT")
        function word:Refresh() if not self.input:HasFocus() then self.input:SetText(YippRouteDB.whisperWord or "") end end
        Row("Keyword", word, "The whole whisper must be this word. Upper or lower case doesn't matter. Default: \"inv\".")
        Row("Accept invites from", WhoDrop("acceptInvites", YR.AcceptInvitesSet),
            "Accepts group invites from these players at once. Hold Shift as the invite arrives to decide"
            .. " yourself.")

        -- (the Invite and Leave buttons' card was here: the bar is gone - the owner, 2026-11-10. Its key bindings and
        -- /headstart inv and leave stay, in the game's Key Bindings and /headstart help.)
        if not YR.QuestLFGAvailable then return end         -- (shelved: QuestLFG.lua)
        Section("Quest group finder", "ask chat for a group, see who answers", { find = "lfg looking for group", icon = 133884,
            master = { Opt("questLFG"), function(on) YippRouteDB.questLFG = on end } })
        Row("Group finder window", S.Button(c, "Open", function() YR.QuestLFGToggle() end, nil, 90),
            "Lists your quests, group quests first. Click Ask to post one request in chat; nothing is ever"
            .. " sent without your click. Players who name the quest in chat or whisper you are listed with"
            .. " Invite and Whisper buttons. Also opens from the eye left of the quest tracker (Shift-drag moves"
            .. " it) and /headstart lfg.")
        local chan
        chan = S.Dropdown(c, 220, YR.QuestLFGChannels, function(v)
            YippRouteDB.questLFGChannel = v or nil
            chan:Refresh()
        end)
        function chan:Refresh()
            local id, name = YR.QuestLFGChannel()
            self:SetValue(YippRouteDB.questLFGChannel and name == YippRouteDB.questLFGChannel and (id .. ". " .. name)
                or (id and ("Automatic (" .. id .. ". " .. name .. ")") or "Automatic"))
        end
        Row("Channel", chan, "The chat channel your request is posted in. Automatic: LookingForGroup if you are in it,"
            .. " otherwise channel 2, otherwise your first channel.")
        local words = S.Input(c, { width = 220, placeholder = "LFG {quest}", onCommit = function(t)
            t = strtrim(t or "")
            YippRouteDB.questLFGText = t ~= "" and t or nil
        end })
        function words:Refresh() if not self:HasFocus() then self:SetValue(YippRouteDB.questLFGText or "") end end
        Row("Message", words, "The text that is posted. {quest} is the quest's name and must be included; {level} is its level."
            .. " Default: \"LFG {quest}\".")
        Row("Watch for others", S.Check(c, function() return YippRouteDB.questLFGWatch ~= false end,
            function(on) YippRouteDB.questLFGWatch = on end),
            "Lists players who name one of your quests in chat, and tells you in one chat line. Off: chat is"
            .. " only read while your own request is up.")
        Row("Reset the eye's position", S.Button(c, "Reset", function() YR.QuestLFGResetPosition() end, nil, 90),
            "Moves the eye back to the left of the quest tracker.")
end)

-- The classes whose talent builds can be looked at (the Levelling tab's Talents page).
local TALENT_CLASSES = { { 1, "Warrior" }, { 2, "Paladin" }, { 3, "Hunter" }, { 4, "Rogue" }, { 5, "Priest" },
    { 7, "Shaman" }, { 8, "Mage" }, { 9, "Warlock" }, { 11, "Druid" } }

local BuildReminders = QoLPage("reminders", function(L, c, Section, Row, Opt)
        Section("Reminders", "said when something needs doing", { find = "ding level up trainer talents repair", icon = 134376,
            master = MASTER.reminders })
        Row("New at your trainer", S.Check(c, Opt("remindTrainer"), function(on) YippRouteDB.remindTrainer = on end),
            "A small window when you level: the spells your class trainer has new for you at that level, with about what"
            .. " they cost. Point at one for the spell; trained, it goes from the window. Prices are remembered from your"
            .. " trainer visits. Placed with Arrange on screen.")
        Row("Unspent talent points", S.Check(c, Opt("remindTalents"), function(on)
            YippRouteDB.remindTalents = on
            YR.TalentNotice()
        end), "Tells you while you have talent points to spend: a small icon and a line of words near the top of the"
            .. " screen, out of a fight, gone when the last point is spent. Click it to put it away until your next level.")
        local SHOWN = { { "both", "An icon and words on screen" }, { "text", "Words on screen" }, { "icon", "An icon on screen" },
            { "chat", "A line in chat" } }
        local shown
        shown = S.Dropdown(c, 190, SHOWN, function(v)
            if v == "both" then YippRouteDB.talentNotice = nil else YippRouteDB.talentNotice = v end
            shown:Refresh()
            YR.TalentNotice()
        end)
        function shown:Refresh()
            for _, o in ipairs(SHOWN) do if o[1] == YR.TalentNoticeMode() then self:SetValue(o[2]) end end
        end
        Row("Talent points shown as", shown, "On screen it stays while there are points to spend, and moves in Arrange (/hs move)."
            .. " A line in chat is said once, at the login and when you level.")
        Row("Durability warning", S.Check(c, Opt("durability"), function(on) YippRouteDB.durability = on end),
            "Warns once when your most damaged item drops below the first number, and again when you enter a"
            .. " town or inn below the second.")
        Row("Warn below (percent)", S.Stepper(c, function() return YippRouteDB.durWarn or 25 end,
            function(v) YippRouteDB.durWarn = v end, 5, 95, 5, 110))
        Row("In town, remind below (percent)", S.Stepper(c, function() return YippRouteDB.durTown or 50 end,
            function(v) YippRouteDB.durTown = v end, 5, 100, 5, 110))
        Section("Level-up workout", "exercise every time you level", { icon = 136101,
            find = "workout exercise training fitness push-ups pushups squats sit-ups situps ding",
            master = { Opt("workout"), function(on) YippRouteDB.workout = on YR.ApplyParts() end } })
        Row("About the workout", S.Text(c, 12, S.C.muted),
            "For fun and a little exercise: when you level, a small window says how many to do. Click Done when they are"
            .. " done. The x puts it away until your next level, and what you owe adds up. It waits for a fight to end, and"
            .. " moves in Arrange on screen.")
        local KINDS = { { "pushups", "Push-ups" }, { "squats", "Squats" }, { "situps", "Sit-ups" }, { "turns", "In turn, one a level" } }
        local kinds
        kinds = S.Dropdown(c, 190, KINDS, function(v)
            YippRouteDB.workoutKind = v ~= "pushups" and v or nil
            kinds:Refresh()
        end)
        function kinds:Refresh()
            local now = YippRouteDB.workoutKind or "pushups"
            for _, o in ipairs(KINDS) do if o[1] == now then self:SetValue(o[2]) end end
        end
        Row("Exercise", kinds, "In turn: push-ups, squats and sit-ups, one after the other as you level.")
        local COUNTS = { { "level", "Your new level" }, { "half", "Half your new level" }, { "stamina", "Stamina gained, times 10" } }
        local counts
        counts = S.Dropdown(c, 190, COUNTS, function(v)
            YippRouteDB.workoutCount = v ~= "level" and v or nil
            counts:Refresh()
        end)
        function counts:Refresh()
            local now = YippRouteDB.workoutCount or "level"
            for _, o in ipairs(COUNTS) do if o[1] == now then self:SetValue(o[2]) end end
        end
        Row("How many", counts, "Your new level: 23 at level 23, about 1,800 in all from 1 to 60. Half: about 900 in all."
            .. " Stamina: ten for each point of Stamina the level gave you.")
        local tally = S.Text(c, 12, S.C.sub)
        tally:SetJustifyH("RIGHT")
        tally:SetWidth(320)
        function tally:Refresh()
            local mine, all = YR.WorkoutDone()
            local here, every = YR.WorkoutDoneWords(mine), YR.WorkoutDoneWords(all)
            if here and every and every ~= here then self:SetText("Here " .. here .. "  ·  all " .. every)
            else self:SetText(here or (every and ("Other characters: " .. every)) or "None yet") end
        end
        Row("Done so far", tally, "What you clicked Done on: this character, and all your characters together.")
        Row("Work out now", S.Button(c, "Open", function() YR.WorkoutNow() end, nil, 90),
            "Shows the window now: what you owe, or one for your level. Also /headstart workout.")
        -- Profession cooldowns (Cooldowns.lua): nothing to set but the switch (few settings: the owner, 2026-10-21)
        Section("Profession cooldowns", "told when one is ready, on any character", { icon = 132836,
            find = "cooldown cooldowns profession crafting salt shaker mooncloth transmute arcanite alchemy tailoring"
                .. " leatherworking alt ready",
            master = { Opt("profCooldowns"), function(on) YippRouteDB.profCooldowns = on YR.SettingChanged() end } })
        Row("About profession cooldowns", S.Text(c, 12, S.C.muted),
            "The Salt Shaker, Mooncloth and transmutes. A small notice near the top of the screen says when one is ready,"
            .. " on any of your characters, and 30 minutes before. At login it says how long is left. Ready, it stays until"
            .. " you use it or click it away. Log in once on each character with one, so its time is known. It moves in"
            .. " Arrange on screen.")
        Row("Show now", S.Button(c, "Show", function() YR.ProfCDNow() end, nil, 90),
            "Shows the notice now, with every character's. Also /headstart cd.")
end)


local BuildLoot = QoLPage("loot", function(L, c, Section, Row, Opt)
        local function Sw(key)
            return S.Check(c, function() return YippRouteDB[key] ~= false end, function(on) YippRouteDB[key] = on end)
        end
        Section("Loot feed", "recent loot, in lines that fade", { icon = 133784,
            master = { Opt("lootFeed"), function(on) YippRouteDB.lootFeed = on YR.LootFeedApply() end } })
        local LOOKS = { { "lines", "Lines" }, { "cards", "Cards" } }
        local look
        look = S.Dropdown(c, 180, LOOKS, function(v)
            YippRouteDB.lootStyle = v == "cards" and "cards" or nil
            YR.LootFeedApply()
            look:Refresh()
        end)
        function look:Refresh() self:SetValue(YippRouteDB.lootStyle == "cards" and "Cards" or "Lines") end
        Row("Look", look, "Lines: plain text with a small icon. Cards: each line on a dark plate with a bigger icon.")
        Row("Vendor price", S.Check(c, function()
            if YippRouteDB.lootPrice == nil then return YippRouteDB.lootStyle == "cards" end
            return YippRouteDB.lootPrice == true
        end, function(on)
            YippRouteDB.lootPrice = on
            YR.LootFeedApply()
        end), "Shows what the item sells for to a vendor at the right of its line, for the whole stack.")
        local QUALITY = { { 0, "Everything" }, { 1, "Common (white) and better" }, { 2, "Uncommon (green) and better" },
            { 3, "Rare (blue) and better" } }
        local quality
        quality = S.Dropdown(c, 220, QUALITY, function(v)
            YippRouteDB.lootQuality = v > 0 and v or nil
            quality:Refresh()
        end)
        function quality:Refresh()
            local now = tonumber(YippRouteDB.lootQuality) or 0
            for _, o in ipairs(QUALITY) do if o[1] == now then self:SetValue(o[2]) end end
        end
        Row("Items shown", quality, "Items below this quality are left out of the feed. They are still in the loot log.")
        Row("Looted money", Sw("lootMoney"), "Shows looted money, and your share in a group.")
        Row("Experience", Sw("lootXP"), "Shows experience gained. Kills in a row add up on one line.")
        Row("Reputation", Sw("lootRep"), "Shows reputation gained.")

        -- (the log was a card of its own, with no switch: it is recorded while the loot feed is on - the feed's card)
        L.Sub("Loot log")
        Row("Loot log", S.Button(c, "Open", function() YR.LootLogToggle() end, nil, 90),
            "Opens the log of every item and reputation gain with its time. It also shows this session's"
            .. " totals and hourly rates for money, vendor value and experience. Recorded while the loot feed is"
            .. " on. Also /headstart loot.")
        StaticPopupDialogs["HEADSTART_CLEAR_LOOTLOG"] = {
            text = "Headstart: clear this character's loot log?",
            button1 = "Clear",
            button2 = "Cancel",
            OnAccept = function() YR.LootLogClear() YR:RefreshWindow() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        Row("Clear the log", S.Button(c, "Empty", function() StaticPopup_Show("HEADSTART_CLEAR_LOOTLOG") end, nil, 90), "Deletes every entry for this character. Asks first.")

        -- Gold farm (GoldFarm.lua): what a session earns an hour, priced with TSM
        Section("Gold farm", "what your farming earns an hour", { icon = 237281,
            master = { Opt("goldFarm"), function(on) YippRouteDB.goldFarm = on YR.GoldFarmApply() end } })
        do
            local PRICES = {}
            for _, p in ipairs(YR.GOLD_FARM_PRICES or {}) do PRICES[#PRICES + 1] = { p[1], p[2] } end
            local price
            price = S.Dropdown(c, 220, PRICES, function(v)
                YippRouteDB.goldFarmPrice = v ~= "recent" and v or nil
                YR.GoldFarmApply()
                price:Refresh()
            end)
            function price:Refresh()
                local now = YR.GoldFarmPrice and YR.GoldFarmPrice() or "recent"
                for _, o in ipairs(PRICES) do if o[1] == now then self:SetValue(o[2]) end end
            end
            Row("Price", price, "What an item is worth: TradeSkillMaster's price, or the vendor's where a vendor pays"
                .. " more. Recent is today's price; the averages run high while the economy is young. Without TSM,"
                .. " the vendor's price.")
        end
        Row("Items listed", RowSlider(c, 0, 10, 1, function() return YR.GoldFarmLines and YR.GoldFarmLines() or 5 end,
            function(v) YippRouteDB.goldFarmLines = v YR.GoldFarmApply() end), "How many of the best items the box lists.")
        StaticPopupDialogs["HEADSTART_RESET_GOLDFARM"] = {
            text = "Headstart: end this session (it goes into the log) and start a new one?",
            button1 = "Reset",
            button2 = "Cancel",
            OnAccept = function() YR.GoldFarmReset() YR:RefreshWindow() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        Row("What counts", S.Button(c, "Reset", function() StaticPopup_Show("HEADSTART_RESET_GOLDFARM") end, nil, 90),
            "Items you loot or gather, items you make less the materials they used, and looted money. Mail, the"
            .. " auction house and quest rewards don't count. Reset puts the session in the log and starts a new one"
            .. " (asks first); so does Reset on the box, clicked twice.")
        Row("Session log", S.Button(c, "Open", function() YR.GoldFarmLogToggle() end, nil, 90),
            "Every session as it ended: when, how long, the total and an hour, and the best items. A session goes"
            .. " in when you close the box (its X, which also turns gold farm off) or reset it. Also /headstart farm log.")
end)

-- Glimmer (Glimmer.lua): the preview is the same effect the world gets, in the three states an object
-- can be in, drawn as the settings are now.
local function GlimmerPreview(c)
    local f = CreateFrame("Frame", nil, c)
    f:SetClipsChildren(true)
    S.Fill(f, S.C.field)
    f.title = S.Text(f, 11, S.C.muted)
    f.title:SetPoint("TOPRIGHT", -12, -10)
    f.title:SetText("PREVIEW")
    -- The object: the game's own Silverleaf (the file the client's GameObjectDisplayInfo gives display
    -- 270), the same in all three, each turned a different way, standing still. The camera is placed by
    -- hand once the model has loaded, as Blizzard's own model frames do (MakeCurrentCameraCustom): the
    -- frame's own camera stood so close a node filled it, and standing it back or shrinking the model
    -- only moved the plant out of the bottom of the frame (seen 2026-10-14). Where no model can be
    -- shown, a flat shape of Headstart's own.
    local ART = "Interface\\AddOns\\Headstart\\art\\glimmer\\"
    local HERB = 219487
    -- the plant's middle, and where the camera looks from (yards; 7.5 back drew it a speck, 2026-10-14)
    local TARGET_Z, CAMERA = 0.4, { 2.4, 0, 1.0 }
    -- What the settings are for is the colour, so the preview is the colours you will see: your chance of
    -- a skill-up, and too low. (It was out of reach, in reach and too low - the first two differ only in
    -- how bright, which you see by walking up to a node.)
    local SAMPLES = {
        { state = "ready", label = "Skill-up every time", skill = 10, need = 1, facing = 0.4 },
        { state = "ready", label = "Most times", skill = 30, need = 1, facing = 1.6 },
        { state = "ready", label = "Now and then", skill = 60, need = 1, facing = 2.8 },
        { state = "ready", label = "No skill-up", skill = 120, need = 1, facing = 4.0 },
        { state = "locked", label = "Too low", skill = 90, need = 125, facing = 5.2 },
    }
    local function Aim(model)
        pcall(model.MakeCurrentCameraCustom, model)
        pcall(model.SetCameraTarget, model, 0, 0, TARGET_Z)
        pcall(model.SetCameraPosition, model, CAMERA[1], CAMERA[2], CAMERA[3])
    end
    f.samples = {}
    for i, sm in ipairs(SAMPLES) do
        local cell = CreateFrame("Frame", nil, f)
        cell:SetSize(130, 150)
        cell:SetPoint("TOP", f, "TOP", (i - 3) * 136, 0)
        cell.label = S.Text(cell, 12, S.C.sub)
        cell.label:SetPoint("BOTTOM", 0, 8)
        cell.label:SetText(sm.label)
        -- the plant stands on its shadow above the label; the glimmer is at its middle
        local model = CreateFrame("Model", nil, cell)
        model:SetSize(126, 116)
        model:SetPoint("BOTTOM", 0, 26)
        cell.shadow = cell:CreateTexture(nil, "BORDER")
        cell.shadow:SetSize(60, 14)
        cell.shadow:SetPoint("BOTTOM", model, "BOTTOM", 0, 14)
        cell.shadow:SetTexture(ART .. "halo")
        cell.shadow:SetVertexColor(0, 0, 0, 0.7)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetSize(44, 44)
        cell.icon:SetPoint("BOTTOM", cell.shadow, "CENTER", 0, -4)
        cell.icon:SetTexture(ART .. "herb")
        cell.icon:SetVertexColor(0.47, 0.6, 0.41)
        model:SetScript("OnModelLoaded", Aim)
        if pcall(model.SetModel, model, HERB) then
            Aim(model)
            pcall(model.SetFacing, model, sm.facing)
            cell.icon:Hide()
        else
            model:Hide()
        end
        cell.fx = YR.GlimmerEffect(cell)
        cell.fx:SetFrameLevel(model:GetFrameLevel() + 2)
        cell.fx:SetPoint("CENTER", cell.shadow, "CENTER", 0, 0)      -- (a look is drawn from the ground up)
        cell.sm = sm
        f.samples[i] = cell
    end
    function f:Refresh()
        for _, cell in ipairs(self.samples) do
            local sm = cell.sm
            cell.fx:SetStyle(YR.GlimmerStyle())
            cell.fx:SetLook(math.max(50, math.min(200, tonumber(YippRouteDB.glimmerSize) or 100)) / 100,
                math.max(20, math.min(100, tonumber(YippRouteDB.glimmerBright) or 100)) / 100)
            local mode = YR.GlimmerColorMode()
            local C = YR.GLIMMER_COLORS
            local col
            if mode == "white" then col = C.white
            elseif mode == "accent" then col = sm.state == "locked" and C.grey or C.accent
            elseif sm.state == "locked" then col = C.red
            else col = C[YR.GlimmerSkillColor(sm.skill, sm.need) or "orange"] end
            cell.fx:SetColor(col[1], col[2], col[3])
            cell.fx:SetState(sm.state)
            cell.fx:Show()
        end
    end
    return f
end

local BuildGlimmer = QoLPage("glimmer", function(L, c, Section, Row, Opt)
        local function Sub(key)
            return S.Check(c, function() return YippRouteDB[key] ~= false end, function(on) YippRouteDB[key] = on YR.SettingChanged() end)
        end
        Section("Glimmer", "quest givers, quest objects, herbs, ore and chests light up as you walk up", {
            find = "glimmer sparkle glow shine herbs herbalism ore mining vein node chest treasure quest object bobber fishing",
            icon = 136246, master = { Opt("glimmer"), function(on) YippRouteDB.glimmer = on YR.SettingChanged() end } })
        local preview = L.Block(GlimmerPreview(c), 150)
        -- (a change redraws the preview at once: it was drawn only as the page opened)
        local function Changed() YR.SettingChanged() preview:Refresh() end
        local look
        look = S.Dropdown(c, 180, YR.GLIMMER_LOOKS, function(v)
            YippRouteDB.glimmerStyle = v ~= "glint" and v or nil
            look:Refresh()
            Changed()
        end)
        function look:Refresh()
            for _, o in ipairs(YR.GLIMMER_LOOKS) do if o[1] == YR.GlimmerStyle() then self:SetValue(o[2]) end end
        end
        Row("Look", look, "Glints: twinkles around the object. Halo: a soft glow. Ripple: rings spreading on the ground."
            .. " Beam: a pillar of light. Marker: a diamond over it.")
        local COLOURS = { { "skill", "By chance of a skill-up" }, { "accent", "Headstart orange" }, { "white", "White" } }
        local colour
        colour = S.Dropdown(c, 200, COLOURS, function(v)
            YippRouteDB.glimmerColor = v ~= "skill" and v or nil
            colour:Refresh()
            Changed()
        end)
        function colour:Refresh()
            for _, o in ipairs(COLOURS) do if o[1] == YR.GlimmerColorMode() then self:SetValue(o[2]) end end
        end
        Row("Colour", colour, "By chance of a skill-up: herbs and ore in the trainer's colours (orange, yellow, green, grey) and"
            .. " red when your skill is too low; chests gold, quest objects yellow, the bobber blue.")
        L.Sub("What lights up")
        Row("Herbs", Sub("glimmerHerbs"), "With Herbalism.")
        Row("Ore", Sub("glimmerOre"), "With Mining.")
        Row("Chests", Sub("glimmerChests"))
        Row("Quest objects", Sub("glimmerQuest"), "Objects one of your quests needs: a crate to search, a plant to pick."
            .. " Orange sparkles fall over them, as over quest givers.")
        Row("Their quest line over them", Sub("glimmerQuestText"), "The quest's own line, with its count: \"Gnoll Paw: 3/8\".")
        Row("Quest givers", Sub("glimmerGivers"), "An NPC with a quest for you, to take or to hand in: orange sparkles over it, the"
            .. " game's own quest glimmer made large. With a RestedXP guide leading, only the NPC its step is at.")
        Row("Their quest's name over them", Sub("glimmerGiverText"), "The quest it has for you, and +1 for each more, over its"
            .. " name.")
        Row("Fishing bobber", Sub("glimmerFishing"))
        -- the game's interact key: Glimmer lights nothing without it, and it is yours to turn off (Glimmer.lua)
        local key = CreateFrame("Frame", nil, c)
        key:SetSize(260, 24)
        key.text = S.Text(key, 13, S.C.sub)
        key.text:SetPoint("RIGHT", -100, 0)
        key.button = S.Button(key, "Turn it on", function() YR.GlimmerInteractKeyOn() key:Refresh() end, nil, 90)
        key.button:SetPoint("RIGHT")
        function key:Refresh()
            local on = YR.GlimmerInteractKey and YR.GlimmerInteractKey()
            self.text:SetText(on and "On" or "|cffffb000Off: nothing lights up|r")
            self.text:ClearAllPoints()
            self.text:SetPoint("RIGHT", on and 0 or -100, 0)
            self.button:SetShown(not on)
        end
        Row("Interact key", key, "The game's Enable Interact Key (Options, Controls): Glimmer lights the object it would use."
            .. " Glimmer turns it on as you switch Glimmer on; turned off by you, it stays off until you turn it on here.")
        Row("In instances", S.Check(c, function() return YippRouteDB.glimmerInstances == true end,
            function(on) YippRouteDB.glimmerInstances = on or nil YR.SettingChanged() end),
            "Off: nothing lights up in dungeons and raids.")
        Row("About Glimmer", S.Text(c, 12, S.C.muted),
            "The object your interact key would use lights up: the game picks one, within some fifteen yards. Nothing in a"
            .. " fight. Glimmer turns on the game's soft targeting for objects, and shows the object's name plate while it is lit;"
            .. " both go back as they were when you turn Glimmer off.")
        L.Sub("Quest loot")
        Row("Quest loot sparkle", S.Check(c, function() return YippRouteDB.glimmerLoot == true end,
            function(on) YippRouteDB.glimmerLoot = on or nil YR.SettingChanged() end),
            "The game's own sparkle, on quest givers, quest objects and quest loot, seen from far off: the game draws it"
            .. " only while its outline effect is off, so this turns the outline off (two graphics settings). It is the"
            .. " game's look - Glimmer's looks and colours are for the one object in front of you, as near as the game"
            .. " picks it. Turning it off puts the outline back, but the sparkle stays until you restart the game.")
        -- (a "Put back" button for the game settings was here: the switch does it, and a login with
        -- Glimmer off puts back anything left over - the owner, 2026-10-14: "doesn't the toggle do?")

        -- Herb and ore tracking (Tracking.lua): the other thing here for gathering. Nothing to set but the switch: when
        -- it switches is what lets it stay out of your way, so it is not a choice (the owner, 2026-10-21: few settings).
        Section("Herb and ore tracking", "Find Herbs and Find Minerals take turns on the minimap", {
            find = "tracking track switch swap alternate find herbs find minerals ore mining herbalism minimap gathering nodes",
            icon = 133939, master = { Opt("trackSwap"), function(on) YippRouteDB.trackSwap = on YR.SettingChanged() end } })
        Row("About herb and ore tracking", S.Text(c, 12, S.C.muted),
            "Find Herbs and Find Minerals take turns every 10 seconds, so herb and ore nodes both show on the minimap. For a"
            .. " character with both Herbalism and Mining. Each switch is a spell with the 1.5 second global cooldown, so it"
            .. " only switches while you travel: moving, out of combat, not casting, no enemy targeted, not in a dungeon or a"
            .. " town. Turned off, your tracking goes back to what you had. A key for it is in Key Bindings, AddOns, and"
            .. " /headstart track turns it on or off.")

        -- Minimap node pins (NodePins.lua): a herb or ore dot hovered on the minimap stays as a pin
        Section("Minimap node pins", "a herb or ore you hover on the minimap stays there", {
            find = "minimap pins nodes herbs ore remember mark hover dots gathering tracking",
            icon = 237381, master = { Opt("nodePins"), function(on) YippRouteDB.nodePins = on YR.SettingChanged() end } })
        Row("About minimap node pins", S.Text(c, 12, S.C.muted),
            "Hold the mouse over a herb or ore on the minimap and a pin of its kind stays there, also while the other"
            .. " tracking is on. It goes when you get to it, after 15 minutes, or with Clear.")
        Row("Pins", S.Button(c, "Clear", function() YR.NodePinsClear() YR:RefreshWindow() end, nil, 90),
            "Takes every pin away. Also /headstart pins clear.")
end)

-- Quests & invites: what answers for you in a group - invites accepted and sent on a whisper, quests shared
-- and accepted - and the quest rewards picked for you. Pages of their own under Automation since 2026-10-15
-- (they were rows of Group & invites and the end of Upgrades & rewards): everything that acts for you is
-- where All features has it, one grouping for the menu and that page alike.
-- Quests: the quest helpers, then the rewards picked for you. (Quests shared in a party stood between them until
-- 2026-11-18, when the owner had them taken out. It was "Quests & invites",
-- with the invites first; those are the Group page's now - the owner, 2026-10-20: better categories.)
local BuildQuests = QoLPage("quests", function(L, c, Section, Row, Opt)
        QuestSections(L, c, Section, Row, Opt)

        BuildRewards(L)   -- last: its list of hand-picked rewards grows
end)


-- ---------------------------------------------------------------------------
-- Settings: a menu down the left, grouped, and one page at a time beside it under its own heading
-- ---------------------------------------------------------------------------
-- Trinkets & sets: the buttons, and the keys for the game's equipment sets. (The automatic swaps - by an order of
-- your own, and when mounted or swimming - and their list were here until 2026-11-18: the owner had them taken out.)

-- The trinket buttons as they will be, in the page: two buttons of our own (the real ones are secure,
-- and stand where you put them on screen) drawn from the same settings, and working - rest on one,
-- click it, pick from its list. Three states to look at: ready, on cooldown, and a swap waiting for
-- the fight to end.
local function TrinketPreview(c)
    local f = CreateFrame("Frame", nil, c)
    f:SetClipsChildren(true)
    S.Fill(f, S.C.field)
    f.state = "ready"
    f.chips = {}
    local x = 12
    for _, st in ipairs({ { "ready", "Ready" }, { "cooldown", "On cooldown" }, { "queued", "Swap waiting" } }) do
        local chip = S.Chip(f, st[2], function()
            f.state = st[1]
            f:Refresh()
        end)
        chip:SetPoint("TOPLEFT", x, -10)
        chip.key = st[1]
        x = x + chip:GetWidth() + 6
        f.chips[#f.chips + 1] = chip
    end
    f.title = S.Text(f, 11, S.C.muted)
    f.title:SetPoint("TOPRIGHT", -12, -14)
    f.title:SetText("PREVIEW")
    f.hint = S.Text(f, 11, S.C.muted)
    f.hint:SetPoint("BOTTOMLEFT", 12, 10)
    f.hint:SetPoint("BOTTOMRIGHT", -12, 10)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetWordWrap(false)
    f.holder = CreateFrame("Frame", nil, f)
    f.holder:SetPoint("CENTER", 0, -6)
    local SAMPLE = { "Interface\\Icons\\INV_Jewelry_Talisman_07", "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01",
        "Interface\\Icons\\INV_Jewelry_Necklace_13", "Interface\\Icons\\INV_Misc_Food_54", "Interface\\Icons\\INV_Misc_Orb_05" }
    local function Say(text) f.said = text f.hint:SetText(text) end
    -- the list a button opens
    local fly = CreateFrame("Frame", nil, f)
    fly:SetFrameLevel(f:GetFrameLevel() + 6)
    fly:SetSize(16 + 3 * 40 - 4, 52)
    S.Fill(fly, S.C.window)
    S.Border(fly, S.C.lineHi)
    fly.items = {}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, fly)
        b:SetSize(36, 36)
        b:SetPoint("LEFT", 8 + (i - 1) * 40, 0)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetTexture(SAMPLE[i + 2])
        b:SetScript("OnClick", function(self)
            -- as on screen: it goes on now - or, in the "swap waiting" state, shows in the corner until the fight ends
            local owner = fly.owner
            if f.state == "queued" then
                owner.queued:SetTexture(self.icon:GetTexture())
                owner.queued:Show()
                Say("In a fight the trinket waits in the corner, and goes on when the fight ends.")
            else
                local was = owner.icon:GetTexture()
                owner.icon:SetTexture(self.icon:GetTexture())
                self.icon:SetTexture(was)
                Say("Equipped (in the preview only).")
            end
            fly:Hide()
        end)
        fly.items[i] = b
    end
    fly:Hide()
    f.fly = fly
    local function OpenFly(b)
        local look = YR.TrinketLook()
        if fly:IsShown() and fly.owner == b then fly:Hide() return end
        fly.owner = b
        YR.TrinketFlyPlace(fly, b, look.dir)
        fly.away = 0
        fly:SetScript("OnUpdate", look.hover and function(self, elapsed)
            if self:IsMouseOver() or b:IsMouseOver() then self.away = 0 return end
            self.away = self.away + elapsed
            if self.away > 0.35 then self:Hide() end
        end or nil)
        fly:Show()
    end
    f.buttons = {}
    for i, slot in ipairs({ 13, 14 }) do
        local b = CreateFrame("Button", nil, f.holder)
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
        b.slot = slot
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnEnter", function(self)
            local look = YR.TrinketLook()
            YR.TrinketGlow(self, true)
            if look.hover and not (fly:IsShown() and fly.owner == self) then OpenFly(self) end
            if not look.tips then return end
            GameTooltip:SetOwner(self, look.dir == "up" and "ANCHOR_BOTTOM" or "ANCHOR_TOP")
            if GetInventoryItemID("player", slot) then GameTooltip:SetInventoryItem("player", slot)
            else GameTooltip:AddLine(i == 1 and "Top trinket slot" or "Bottom trinket slot") end
            GameTooltip:AddLine(look.left == "list" and "Click: your other trinkets  ·  Right-click: use"
                or "Click: use  ·  Right-click: your other trinkets", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function(self)
            YR.TrinketGlow(self, false)
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        b:SetScript("OnClick", function(self, which)
            local look = YR.TrinketLook()
            local lists = (which == "LeftButton") == (look.left == "list")
            if lists then
                OpenFly(self)
            else
                -- used: its cooldown starts, as it would
                self.used = GetTime()
                if self.cd.SetCooldown then self.cd:SetCooldown(self.used, 120) end
                Say("Used (in the preview only): the cooldown starts.")
            end
        end)
        f.buttons[i] = b
    end
    function f:Refresh()
        local look = YR.TrinketLook()
        local pitch = look.size + look.gap
        local long = 2 * pitch - look.gap
        if look.vertical then self.holder:SetSize(look.size, long) else self.holder:SetSize(long, look.size) end
        self.holder:SetAlpha(look.alpha)
        for _, chip in ipairs(self.chips) do chip:SetOn(chip.key == self.state) end
        for i, b in ipairs(self.buttons) do
            b:SetSize(look.size, look.size)
            b:ClearAllPoints()
            if look.vertical then b:SetPoint("TOP", 0, -(i - 1) * pitch) else b:SetPoint("LEFT", (i - 1) * pitch, 0) end
            if self.drawn ~= self.state then
                b.icon:SetTexture(GetInventoryItemTexture("player", b.slot) or SAMPLE[i])
                b.used = nil
                b.queued:Hide()
            end
            if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(not look.numbers) end
            if b.cd.SetCooldown then
                if self.state == "cooldown" and i == 1 then
                    if self.drawn ~= self.state then b.cd:SetCooldown(GetTime() - 45, 120) end
                elseif not b.used then
                    b.cd:Clear()
                end
            end
            local q = math.floor(look.size * 0.47)
            b.queued:SetSize(q, q)
            if self.state == "queued" and i == 1 and self.drawn ~= self.state then
                b.queued:SetTexture(SAMPLE[3])
                b.queued:Show()
            end
        end
        if self.drawn ~= self.state then
            self.fly:Hide()
            self.said = nil
        end
        self.drawn = self.state
        if self.fly:IsShown() and self.fly.owner then YR.TrinketFlyPlace(self.fly, self.fly.owner, look.dir) end
        local when = look.show == "combat" and "On screen only in a fight. " or look.show == "nocombat" and "On screen only out of a fight. " or ""
        self.hint:SetText(self.said or (when .. (look.hover and "Rest the mouse on a button for its list" or "Click the buttons")
            .. ": they work here as they will on screen."))
    end
    return f
end

local BuildTrinkets = QoLPage("trinkets", function(L, c, Section, Row, Opt)
        Section("Trinket buttons", "click one to swap in another", { icon = 133434,
            master = { Opt("trinketBar"), function(on) YippRouteDB.trinketBar = on YR.ShowTrinketBar(on) end } })
        local preview = L.Block(TrinketPreview(c), 196)
        -- a setting of the buttons changed: the ones on screen and the preview are as it is now
        local function Applied()
            if YR.TrinketApply then YR.TrinketApply() end
            preview.said = nil
            preview:Refresh()
        end
        local function Num(key, fallback) return function() return tonumber(YippRouteDB[key]) or fallback end end
        local function SetNum(key) return function(v) YippRouteDB[key] = v Applied() end end
        local function Pick(key, choices, fallback)
            local dd
            dd = S.Dropdown(c, 180, choices, function(v)
                YippRouteDB[key] = v ~= fallback and v or nil
                Applied()
                dd:Refresh()
            end)
            function dd:Refresh()
                local now = YippRouteDB[key]
                local shown
                for _, o in ipairs(choices) do
                    if o[1] == now then shown = o[2] end
                end
                if not shown then for _, o in ipairs(choices) do if o[1] == fallback then shown = o[2] end end end
                self:SetValue(shown)
            end
            return dd
        end
        local function Flag(key, offUnlessOn)
            return S.Check(c, function()
                if offUnlessOn then return YippRouteDB[key] == true end
                return YippRouteDB[key] ~= false
            end, function(on)
                YippRouteDB[key] = on
                Applied()
            end)
        end
        Row("Size", RowSlider(c, 24, 64, 2, Num("trinketBarSize", 38), SetNum("trinketBarSize")))
        -- (gap and tooltips were taken off the page with "Shorter pages" and are back: the owner, 2026-11-13)
        Row("Gap", RowSlider(c, 0, 24, 1, Num("trinketBarGap", 6), SetNum("trinketBarGap")), "The space between the two buttons.")
        Row("Tooltips", Flag("trinketBarTips"), "Shows the trinket's tooltip when the mouse rests on a button. Off: the button only"
            .. " lights up.")
        local DIRS = { { "side", "Side by side" }, { "stacked", "One above the other" } }
        local dir
        dir = S.Dropdown(c, 180, DIRS, function(v)
            YippRouteDB.trinketBarVertical = v == "stacked" or nil
            Applied()
            dir:Refresh()
        end)
        function dir:Refresh() self:SetValue(YippRouteDB.trinketBarVertical == true and "One above the other" or "Side by side") end
        Row("Buttons", dir)
        Row("When shown", Pick("trinketBarShow", { { "always", "Always" }, { "combat", "In combat" }, { "nocombat", "Out of combat" } }, "always"),
            "When the buttons are on screen.")
        Row("Left-click", Pick("trinketBarLeft", { { "list", "Lists your trinkets" }, { "use", "Uses the trinket" } }, "list"),
            "What a left-click on a button does. A right-click does the other. Changes out of combat.")
        Row("List on hover", Flag("trinketFlyHover", true), "Opens a button's list of trinkets when the mouse rests on it, and closes it when the"
            .. " mouse leaves. Off: the list opens on a click.")
        Row("About trinket buttons", S.Text(c, 12, S.C.muted),
            "Shows your trinket slots as buttons with their cooldowns. One click lists the trinkets in"
            .. " your bags, and a click on one equips it. In combat the swap waits until the fight ends."
            .. " The other click uses the trinket. The preview works: try the settings on it.")

        Section("Equipment sets", "key bindings for the game's sets", { icon = 132739 })
        local sets = S.Text(c, 12)
        sets:SetJustifyH("RIGHT")
        sets:SetWidth(320)
        function sets:Refresh()
            local list = YR.GearSets()
            local parts = {}
            for i, s in ipairs(list) do if i <= 5 then parts[#parts + 1] = i .. ": " .. s.name end end
            self:SetText(#parts > 0 and table.concat(parts, "   ") or "none yet")
        end
        Row("Your sets", sets, "Create sets in the character window's equipment manager. The first five get key bindings (Key"
            .. " Bindings, AddOns, Headstart). Or use /headstart gear with the set's name or number. In combat"
            .. " the set is equipped when the fight ends.")

end)

-- XP bar (XPBar.lua): every setting applies at once, so the bar on screen is the preview.
local function Swatch(c, key, colour, apply)
    colour = colour or function() return YR.XPBarDB()[key] end
    apply = apply or function() YR.XPBarApply() end
    local b = CreateFrame("Button", nil, c)
    b:SetSize(46, 20)
    S.Border(b, S.C.lineHi)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetPoint("TOPLEFT", 1, -1)
    b.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    b.tex:SetColorTexture(1, 1, 1, 1)
    function b:Refresh() self.tex:SetVertexColor(unpack(colour())) end
    b:SetScript("OnClick", function()
        local col = colour(true)          -- true: about to be changed (a colour kept only once it is)
        local before = { col[1], col[2], col[3], col[4] }
        local function Set(r, g, bl, a)
            col[1], col[2], col[3] = r, g, bl
            if a and col[4] then col[4] = a end
            b:Refresh()
            apply()
        end
        if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
        ColorPickerFrame:SetupColorPickerAndShow({
            r = col[1], g = col[2], b = col[3], opacity = col[4], hasOpacity = col[4] ~= nil,
            swatchFunc = function()
                local r, g, bl = ColorPickerFrame:GetColorRGB()
                Set(r, g, bl, ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or nil)
            end,
            opacityFunc = function()
                local r, g, bl = ColorPickerFrame:GetColorRGB()
                Set(r, g, bl, ColorPickerFrame.GetColorAlpha and ColorPickerFrame:GetColorAlpha() or nil)
            end,
            cancelFunc = function() Set(before[1], before[2], before[3], before[4]) end,
        })
    end)
    return b
end

local BuildXPBar = QoLPage("xpbar", function(L, c, Section, Row, Opt)
        local db = YR.XPBarDB
        local function Set(key) return function(v) db()[key] = v YR.XPBarApply() end end
        local function Get(key) return function() return db()[key] end end
        Section("XP bar", "replaces Blizzard's", { find = "experience rested", icon = 236562,
            master = { function() return YR.XPBarOn() end, Set("on") } })
        Row("Hide Blizzard's bar", S.Check(c, Get("hideBlizz"), Set("hideBlizz")),
            "Hides Blizzard's experience and reputation bar while Headstart's bar is shown.")

        L.Sub("Look")
        local TEX = { { "flat", "Flat" }, { "smooth", "Smooth" }, { "blizzard", "Blizzard's" } }
        local tex
        tex = S.Dropdown(c, 170, TEX, function(v) Set("texture")(v) tex:Refresh() end)
        function tex:Refresh() for _, o in ipairs(TEX) do if o[1] == db().texture then self:SetValue(o[2]) end end end
        Row("Texture", tex)
        local pal
        pal = S.Dropdown(c, 180, YR.XPBAR_PALETTES, function(v) YR.XPBarPalette(v) pal:Refresh() end)
        function pal:Refresh()
            local shown = "Your own"
            for _, o in ipairs(YR.XPBAR_PALETTES) do if o[1] == db().palette then shown = o[2] end end
            self:SetValue(shown)
        end
        Row("Colours", pal, "The bar's colours, as a set: your XP, the same while rested, the completed-quests part and how far"
            .. " your rested XP reaches.")
        Row("Text size", RowSlider(c, 8, 20, 1, Get("font"), Set("font"), 260))

        L.Sub("Text")
        local layout
        layout = S.Dropdown(c, 180, YR.XPBAR_LAYOUTS, function(v) YR.XPBarLayout(v) YR:RefreshWindow() end)
        function layout:Refresh()
            local now = YR.XPBarLayoutNow()
            for _, o in ipairs(YR.XPBAR_LAYOUTS) do if o[1] == now then self:SetValue(o[2]) end end
        end
        Row("Text", layout, "What is written on, over and under the bar, as a ready layout. Your own: you write it yourself in"
            .. " the card below.")
        Row("Show text on mouseover only", S.Check(c, Get("textHover"), Set("textHover")))

        Section("XP bar: your own text", "used while Text is Your own", { icon = 134327, on = function() return YR.XPBarLayoutNow() == "own" end })
        local TOKENS = "{level} {xp} {max} {left} {pct} {pctq} {rested} {restedpct} {rate} {ding} {mobs} {kill} {played}"
            .. " {levelplayed} {session} {quest} {questpct} {quests}"
        local function TextRow(label, key)
            local box = S.Input(c, { width = 320, onCommit = function(t) Set(key)(t) end })
            function box:Refresh() if not self:HasFocus() then self:SetValue(db()[key] or "") end end
            Row(label, box, "Write anything, with these filled in: " .. TOKENS .. ". {rate} is XP an hour, {ding} the"
                .. " time to ding at that rate, {mobs} the kills to ding (by your last kills' XP), {played} and"
                .. " {levelplayed} your played time in all and this level, {session} since you logged in, {quest}"
                .. " {questpct} {quests} the XP, share of the level and number of your quests done and not handed in,"
                .. " {pctq} your percent once they are."
                .. " Empty: nothing")
        end
        TextRow("Left", "left")
        TextRow("Middle", "center")
        TextRow("Right", "right")
        Row("Text above the bar", S.Check(c, Get("over"), Set("over")), "Adds three more text slots just above the bar.")
        TextRow("Over, left", "left0")
        TextRow("Over, middle", "center0")
        TextRow("Over, right", "right0")
        Row("Text below the bar", S.Check(c, Get("under"), Set("under")), "Adds three more text slots just below the bar.")
        TextRow("Under, left", "left2")
        TextRow("Under, middle", "center2")
        TextRow("Under, right", "right2")
end)

-- Swing timer (Swing.lua): Blizzard's own swing bars, restyled. What is here is the look; a bar's size,
-- place, title, time and when it shows are Edit Mode's, and the first card says so.
local BuildSwing = QoLPage("swing", function(L, c, Section, Row, Opt)
        local db = YR.SwingDB
        local function Set(key) return function(v) db()[key] = v YR.SwingApply() end end
        local function Get(key) return function() return db()[key] end end
        local function Pick(key, options, width)
            local d
            d = S.Dropdown(c, width or 210, options, function(v) Set(key)(v) d:Refresh() end)
            function d:Refresh() for _, o in ipairs(options) do if o[1] == db()[key] then self:SetValue(o[2]) end end end
            return d
        end

        local function Choice(options, now, pick)
            local d
            d = S.Dropdown(c, 180, options, function(v) pick(v) d:Refresh() YR:RefreshWindow() end)
            function d:Refresh()
                local key = now()
                local shown = "Your own"
                for _, o in ipairs(options) do if o[1] == key then shown = o[2] end end
                self:SetValue(shown)
            end
            return d
        end

        Section("Swing timer", "Blizzard's bars restyled, or Headstart's own", { icon = 132349,
            master = { function() return db().on == true end, Set("on") } })
        Row("Bars", Pick("style", { { "blizzard", "Blizzard's, restyled" }, { "own", "Headstart's own" } }, 180),
            "Blizzard's: the game's swing bars in this look, placed and sized in Edit Mode. Headstart's own: bars drawn by"
            .. " Headstart, placed and sized in Arrange; Blizzard's are made invisible while they show. The ranged bar"
            .. " stands in the main hand's place: the one swinging shows.")
        Row("When shown", Pick("show", { { "always", "Always" }, { "combat", "In combat" }, { "swing", "While swinging" },
            { "fade", "Faded between swings" } }, 180),
            "When Headstart's own swing bars show. Faded between swings: always there, see-through until they swing."
            .. " Blizzard's bars have their own setting in Edit Mode (Esc, Edit Mode: click a swing bar), with their size and place.")
        -- sample swings on the bars while this page is open, so a change is seen as it is made (it was a switch)
        local function SwingSamples() if db().on == true and not InCombatLockdown() then YR.SwingPreview(true) end end
        if c.HookScript then
            c:HookScript("OnShow", SwingSamples)
            c:HookScript("OnHide", function() if YR.SwingPreviewing() then YR.SwingPreview(false) end end)
        end
        -- (only if the page is seen: a search builds every page, and a page never shown is never hidden - the samples
        -- ran on your bars until the next fight; the review, 2026-10-21)
        if c.IsVisible and c:IsVisible() then SwingSamples() end
        L.Sub("Look")
        local LOOKS = { { "soft", "Soft" }, { "slim", "Slim" }, { "classic", "Classic" } }
        local looks
        looks = S.Dropdown(c, 210, LOOKS, function(v) YR.SwingPreset(v) YR:RefreshWindow() end)
        function looks:Refresh()
            local now = db().preset
            self:SetValue(now == "soft" and "Soft" or now == "slim" and "Slim" or now == "classic" and "Classic" or "Pick a look...")
        end
        Row("Preset", looks, "Sets texture, text and colours in one go. Soft: softly shaded bars in muted colours on a half-clear"
            .. " back, with only the name on them. Slim: flat bars in quiet colours with a bright front edge."
            .. " Classic: shaded bars in blue and orange.")
        Row("Colours", Choice(YR.SWING_PALETTES, function() return db().palette end, YR.SwingPalette),
            "The bars' colours, as a set: the three hands, a hand out of range, and the health bar.")
        Row("Text size", S.Stepper(c, Get("font"), Set("font"), 8, 24, 1, 110),
            "The bars' words; the range text is four sizes larger.")
        L.Sub("Range")
        Row("Range bar", S.Check(c, Get("rangeBar"), Set("rangeBar")),
            "A bar that says Melee range, Charge range (a spell with a least reach), Dead zone (too near for that, too far for"
            .. " melee), In range (within your spells' reach) or Out of range, in red, for the target you"
            .. " have, each in its own colour, with how far it is in steps of 5 yards. Made narrow, it shows the yards alone."
            .. " Shows while you have a living target you can attack. A hunter's says Melee range, In range, Dead zone or Out of range.")
        Row("Range text", S.Check(c, Get("rangeText"), Set("rangeText")),
            "How far your target is, in yards, as a line of text of its own that you can put anywhere with Arrange."
            .. " /headstart range says how it was told.")

        local function OwnBar(key)
            return S.Check(c, function() return db()[key] == true end, function(on)
                db()[key] = on or nil
                YR.ApplyParts()
                YR.SwingApply()
                YR:RefreshWindow()
            end)
        end
        -- One card for everything about health and power: Headstart's own two bars, and the two changes
        -- to Blizzard's own resource bar. Its switch is all of it: off, none of the four is on (what
        -- was on is remembered, and comes back with the switch); on with nothing remembered, the two
        -- bars of ours.
        local function Parts()
            local d = db()
            return d.health == true, d.power == true, YippRouteDB.powerFlashOff == true, YippRouteDB.resourceLook == true,
                YR.ResourceBarWanted("combo")
        end
        Section("Health and power bars", "Headstart's own health, power and combo bars",
            { find = "health power mana rage energy resource bar own spend flash", icon = 136048,
              master = { function()
                  local health, power, flash, look, points = Parts()
                  return health or power or flash or look or points
              end, function(on)
                  local d = db()
                  if on then
                      local was = YippRouteDB.resBarsWere
                      if type(was) ~= "table" or not (was[1] or was[2] or was[3] or was[4] or was[5]) then
                          was = { true, true, false, false, true }
                      end
                      d.health, d.power, d.combo = was[1] or nil, was[2] or nil, was[5] or nil
                      YippRouteDB.powerFlashOff, YippRouteDB.resourceLook = was[3] or nil, was[4] or nil
                  else
                      YippRouteDB.resBarsWere = { Parts() }
                      d.health, d.power, d.combo = nil, nil, nil
                      YippRouteDB.powerFlashOff, YippRouteDB.resourceLook = nil, nil
                  end
                  YR.ApplyParts()
                  YR.SwingApply()
                  YR.PowerFlashApply()
                  YR.ResourceLookApply()
              end } })
        Row("Health bar", OwnBar("health"), "A bar of your health, drawn by Headstart.")
        Row("Power bar", OwnBar("power"), "A bar of your rage, energy or mana, in the game's colour for it.")
        Row("Combo points", S.Check(c, function() return YR.ResourceBarWanted("combo") end, function(on)
            db().combo = on and true or false
            YR.ApplyParts()
            YR.SwingApply()
            YR:RefreshWindow()
        end), "Your combo points as a row of squares that fill, in the same look. On with the power bar unless you turn it"
            .. " off. Only on a class that has them.")
        Row("When shown", Pick("resShow", { { "always", "Always" }, { "combat", "In combat" } }, 180))
        Row("Health in class colour", S.Check(c, function() return db().healthClass == true end, Set("healthClass")))
        L.Sub("Look")
        Row("Text", Pick("resText", { { "all", "Percent and number" }, { "pct", "Percent" }, { "value", "Number" }, { "none", "None" } }, 180),
            "What the health and power bars say: the percent at the left, how much you have at the right.")
        Row("Colours", Pick("resTone", { { "bright", "Blizzard's" }, { "muted", "Darker" } }, 180),
            "Blizzard's: the game's own colours for health, energy, rage and mana. Darker takes them down a little."
            .. " The frame and texture are the swing timer's.")
        L.Sub("Blizzard's own resource bar")
        Row("Hide while Headstart's bars show", S.Check(c, function() return db().resHideBlizz ~= false end, function(on)
            if on then db().resHideBlizz = nil else db().resHideBlizz = false end
            YR.SwingApply()
        end), "Makes Blizzard's resource bar and its combo points invisible while Headstart's health or power bar is on, so"
            .. " you do not see both. It shows again in Edit Mode.")
        Row("Hide the spend flash", S.Check(c, function() return YippRouteDB.powerFlashOff == true end, function(on)
            YippRouteDB.powerFlashOff = on or nil
            YR.ApplyParts()
            YR.PowerFlashApply()
        end), "Removes the pale block Blizzard leaves where the resource you spent was. The bar drops to its new value at"
            .. " once and fills again from there. For the player frame, the personal resource display and the nameplate bar.")

        -- The cast bar: a bar of Headstart's own for your casts, in the swing timer's look.
        local function CastSwitch(key)
            return S.Check(c, function() return db()[key] ~= false end, function(on)
                if on then db()[key] = nil else db()[key] = false end
                YR.SwingApply()
            end)
        end
        Section("Cast bar", "your casts and channels, in the swing timer's look",
            { find = "cast bar casting channel spell interrupt own", icon = 136048,
              master = { function() return db().cast == true end, function(on)
                  db().cast = on or nil
                  YR.ApplyParts()
                  YR.SwingApply()
              end } })
        Row("Spell icon", CastSwitch("castIcon"), "The spell's icon to the left of the bar.")
        Row("Time left", CastSwitch("castTime"), "The seconds left, at the right end of the bar.")
        Row("Hide Blizzard's cast bar", CastSwitch("castHideBlizz"),
            "Makes Blizzard's own cast bar invisible while Headstart's is on, so you do not see both.")
end)


-- ---------------------------------------------------------------------------
-- Journey: the logging, and the window that tells it (Journey.lua, and Journey.lua here)
-- ---------------------------------------------------------------------------
local BuildJourney = QoLPage("journey", function(L, c, Section, Row, Opt)
        Section("Journey", "your road logged, and told as a story", { find = "journey wrapped stats log distance gold time played travelled",
            icon = 134939, master = { function() return YippRouteDB.journey ~= false end, function(on)
                if on then YippRouteDB.journey = nil else YippRouteDB.journey = false end
                YR.ApplyParts()
            end } })
        Row("Open your journey", S.Button(c, "Open", function() YR.JourneyOpen() end, "primary", 90),
            "Your latest chapter: how far you travelled, where the hours went, the gold you earned, your best find and more, a page"
            .. " at a time. A chapter is written when you reach level 20, 30, 40, 50 and 60, and at no other level - before the"
            .. " first, the window says when it comes. Also /hs journey")
        Row("Note when a chapter is written", S.Check(c, function() return YippRouteDB.journeyToast ~= false end, function(on)
            if on then YippRouteDB.journeyToast = nil else YippRouteDB.journeyToast = false end
        end), "A small note at the top of the screen for a few seconds when you reach level 20, 30, 40, 50 or 60. Click it to read the"
            .. " chapter. Off: the chapter is written all the same.")
        -- (asked first, as every other button that deletes: it went at one click, with the chapters written)
        StaticPopupDialogs["HEADSTART_JOURNEY_RESET"] = {
            text = "Headstart: forget this character's whole journey, the chapters already written too?",
            button1 = "Forget it",
            button2 = "Cancel",
            OnAccept = function() YR.JourneyReset() YR:RefreshWindow() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        Row("Start over", S.Button(c, "Reset", function() StaticPopup_Show("HEADSTART_JOURNEY_RESET") end, nil, 90),
            "Forgets everything logged for this character, the chapters too. It counts again from now. Asks first.")
        -- Level splits: your time at each level against your best run (Splits.lua). On the Route settings page until the
        -- routes went (2026-11-18), with Stop run and "a run to beat" on This run; here since the owner kept them.
        do
            local function st() return YR:SplitsStyle() end
            local function Style(field) return function(v) st()[field] = v YR:ApplySplitsStyle() end end
            Section("Level splits", "your time at each level, against your best run", { icon = 236562,
                find = "splits time level best run compare stop", master = { Opt("showSplits"), function(on) YR:ShowSplits(on) end } })
            Row("XP per hour", S.Check(c, function() return st().rate end, Style("rate")))
            Row("Time to ding", S.Check(c, function() return st().ding end, Style("ding")))
            local COMPARE = { { "any", "Any run" }, { "class", "Same class" }, { "race", "Same class and race" },
                { "route", "Same class and start route" }, { "pin", "One run I pick" } }
            local compare
            compare = S.Dropdown(c, 190, COMPARE, function(v)
                YippRouteDB.splitsCompare = v ~= "any" and v or nil
                compare:Refresh()
                YR:ApplySplitsStyle()
            end)
            function compare:Refresh()
                for _, o in ipairs(COMPARE) do if o[1] == (YippRouteDB.splitsCompare or "any") then self:SetValue(o[2]) end end
            end
            Row("Compare with", compare, "Which of your runs the comparison columns use: any run, only your class, your class and race,"
                .. " or your class on the same start route (a Lean opener against Lean runs). Dwarf and Gnome count as one, since they share a start.")
            local runPick = S.Dropdown(c, 240, function()
                local out = {}
                for _, r in ipairs(YR.SplitsRunList and YR.SplitsRunList() or {}) do out[#out + 1] = { r[1], r[2] } end
                if #out == 0 then out[1] = { false, "No timed runs", S.C.muted } end
                return out
            end, function(k)
                if not k then return end
                YippRouteDB.splitsPin, YippRouteDB.splitsCompare = k, "pin"
                compare:Refresh()
                YR:ApplySplitsStyle()
            end)
            function runPick:Refresh()
                local pin = YippRouteDB.splitsPin
                for _, r in ipairs(YR.SplitsRunList and YR.SplitsRunList() or {}) do
                    if r[1] == pin then return self:SetValue(r[2]) end
                end
                self:SetValue("Pick a run...")
            end
            Row("The run to compare with", runPick, "For One run I pick: your splits against that run alone, say the stress"
                .. " test's run on launch day. Picking one turns it on")
            Row("Level column", S.Check(c, function() return st().levelCol end, Style("levelCol")),
                "Shows how long each level took.")
            Row("Total column", S.Check(c, function() return st().totalCol end, Style("totalCol")),
                "Shows your played time from level 1 at each level.")
            Row("Vs best column", S.Check(c, function() return st().vs end, Style("vs")),
                "Shows your total against your best run at each level: ahead in green, behind in red.")
            Row("The ± level column", S.Check(c, function() return st().levelVs end, Style("levelVs")),
                "Shows what each level gained or lost against the same level of your best run: -0:40 is 40"
                .. " seconds faster.")
            Row("Text size", RowSlider(c, 10, 24, 1, function() return st().size end, Style("size")))
            Row("Levels listed", RowSlider(c, 1, 60, 1, function() return st().rows end, Style("rows")),
                "How many finished levels are listed below the current one.")
            -- Stop run: the clock and the levels stop here, so a run finished (or abandoned) is timed to that moment
            local stop = S.Button(c, "Stop this run", function()
                if YR:RunStopped() then YR:ResumeRun() else YR:StopRun() end
                YR:RefreshWindow()
            end, nil, 150)
            function stop:Refresh() self:SetLabel(YR:RunStopped() and "Resume this run" or "Stop this run") end
            Row("This character's run", stop, "Stop: its time and levels stop here, so a run you finished or gave up is timed to"
                .. " that moment. Resume: it carries on, and the time it was stopped doesn't count.")
            Row("A run to beat", S.Check(c, function() return YR:RunCounts() end, function(on) YR:SetRunCounts(on) end),
                "Other characters' splits compare against this run. Off for a run with a mistake in it.")
        end
        RoadSections(L, c, Section, Row, Opt)
end)


-- Skins: another look for the game's damage meter (DamageSkin.lua), and its colours. (RestedXP's window had one too, and
-- Edit Mode clean outlines instead of blue sheets: both taken out 2026-11-18.)
local BuildSkins = QoLPage("skins", function(L, c, Section, Row, Opt)
        do
            Section("Damage meter skin", "a tidy top bar for the game's meter", { find = "dps details", icon = 132349,
                master = MASTER.dmgSkin })
            -- (Blizzard's own is the switch off: not a choice of look as well)
            local LOOKS = { { "headstart", "Headstart" }, { "blizzard", "Blizzard, tidied" } }
            local look
            look = S.Dropdown(c, 190, LOOKS, function(v)
                YR.SetDamageSkin(v)
                if v ~= "off" and not YR.DamageSkinAvailable() then
                    YR.Print("the damage meter isn't on screen: turn it on in the game's options and the look is put on it.")
                end
                look:Refresh()
            end)
            function look:Refresh()
                local set = YippRouteDB.dmgSkin        -- as you picked it, also while quality of life is off
                set = (set == "headstart" or set == "blizzard") and set or "headstart"
                for _, o in ipairs(LOOKS) do if o[1] == set then self:SetValue(o[2]) end end
            end
            Row("Look", look, "Both looks tidy the top bar: the title on the left, the timer and buttons on the right."
                .. " Headstart: a flat dark card in your colours. Blizzard, tidied: the game's dark fill, thin frame"
                .. " and gold title. The bars themselves are set in Edit Mode.")

            L.Sub("Colours, for the Headstart look")
            local function Accent(change)
                if change then YippRouteDB.dmgSkinAccent = YippRouteDB.dmgSkinAccent or { unpack(YR.DamageSkinAccent()) } end
                return YippRouteDB.dmgSkinAccent or YR.DamageSkinAccent()
            end
            local function FrameColour(change)
                if change then YippRouteDB.dmgSkinFrame = YippRouteDB.dmgSkinFrame or { unpack(YR.DamageSkinFrame()) } end
                return YippRouteDB.dmgSkinFrame or YR.DamageSkinFrame()
            end
            Row("Accent colour", Swatch(c, "accent", Accent, YR.DamageSkinApply), "Colours the title and the line under the top bar.")
            Row("Use class colour", S.Check(c, function() return YippRouteDB.dmgSkinClass == true end, function(on)
                YippRouteDB.dmgSkinClass = on
                YR.DamageSkinApply()
            end))
            Row("Background", Swatch(c, "frame", FrameColour, YR.DamageSkinApply), "The window's fill colour and opacity.")
            Row("Reset colours", S.Button(c, "Reset", function()
                YippRouteDB.dmgSkinAccent, YippRouteDB.dmgSkinFrame, YippRouteDB.dmgSkinClass = nil, nil, nil
                YR.DamageSkinApply()
                YR:RefreshWindow()
            end, nil, 90))
        end
end)

-- Chat: Blizzard's buttons beside the chat (BarHide.lua), and the whisper sound (Whisper.lua).
local BuildChat = QoLPage("chat", function(L, c, Section, Row, Opt)
        Section("Chat buttons", "slim or hide the buttons beside chat", { icon = "Interface\\Icons\\INV_Misc_Note_01",
            master = MASTER.chatButtons })
        local STRIP = { { "show", "As Blizzard has it" }, { "slim", "Slim, with small icons" }, { "hide", "Hidden" } }
        local strip
        strip = S.Dropdown(c, 210, STRIP, function(v)
            YippRouteDB.chatStrip = v ~= "show" and v or nil
            YR.BarHideApply()
            strip:Refresh()
        end)
        function strip:Refresh()
            local now = YippRouteDB.chatStrip or "show"
            for _, o in ipairs(STRIP) do if o[1] == now then self:SetValue(o[2]) end end
        end
        Row("Button strip", strip, "Slim: the strip beside chat is a third narrower, with small plain buttons. Hidden: the strip and"
            .. " the chat menu are removed. Either way, the chat window can then sit closer to the screen edge"
            .. " in Edit Mode.")
        Row("Hide the text-to-speech button", S.Check(c, function() return YippRouteDB.chatTTSHide == true end, function(on)
            YippRouteDB.chatTTSHide = on or nil
            YR.BarHideApply()
        end), "Hides the speaker button above the strip.")
        Row("Hide the social button", S.Check(c, function() return YippRouteDB.chatSocialHide == true end, function(on)
            YippRouteDB.chatSocialHide = on or nil
            YR.BarHideApply()
        end), "Hides the friends button above chat. Your key binding for the social window still works.")

        Section("Chat log", "search and copy chat, past sessions too", { find = "copy chat history", icon = 134939,
            master = { Opt("chatLog"), function(on) YippRouteDB.chatLog = on YR.ChatLogApply() end } })
        Row("About the chat log", S.Text(c, 12, S.C.muted),
            "Records every line your chat windows show, per character. The combat log is not recorded. The"
            .. " log window shows the lines as text you can select and copy. Filter by chat window, and search."
            .. " Lines the game marks as secret are not recorded.")
        Row("Chat log window", S.Button(c, "Open", function() YR.ChatLogOpen() end, nil, 90), "Opens the log. Also /headstart chat, and the button beside chat.")
        Row("Button beside chat", S.Check(c, function() return YippRouteDB.chatLogButton ~= false end, function(on)
            YippRouteDB.chatLogButton = on
            YR.ChatLogApply()
        end), "Adds a small button beside chat that opens the log.")
        Row("Restore chat after reload", S.Check(c, function() return YippRouteDB.chatLogRestore ~= false end,
            function(on) YippRouteDB.chatLogRestore = on end),
            "Puts the last lines back into each chat window after a login or reload, so you can scroll up as"
            .. " before.")
        Row("Keep between sessions", S.Check(c, function() return YippRouteDB.chatLogKeep ~= false end,
            function(on) YippRouteDB.chatLogKeep = on end),
            "Keeps the log when you log out, with a marker where each session began. Off: the log starts"
            .. " empty at every login.")
        StaticPopupDialogs["HEADSTART_CLEAR_CHATLOG"] = {
            text = "Headstart: clear this character's chat log?",
            button1 = "Clear",
            button2 = "Cancel",
            OnAccept = function() YR.ChatLogClear() YR:RefreshWindow() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        Row("Clear the log", S.Button(c, "Empty", function() StaticPopup_Show("HEADSTART_CLEAR_CHATLOG") end, nil, 90),
            "Deletes this character's chat log. Asks first.")

        Section("Whisper sound", "your own sound for whispers", { icon = 133469, master = MASTER.whisperSound })
        local sound
        sound = S.Dropdown(c, 240, YR.WhisperSounds, function(v)
            YippRouteDB.whisperSound = v ~= "off" and v or nil
            sound:Refresh()
        end, { icon = "sound", tip = "Listen", shows = function(v) return v ~= "off" end,
            onClick = function(v) YR.PlayWhisperSound(v) end })
        function sound:Refresh() self:SetValue(YR.WhisperSoundName()) end
        Row("Sound", sound, "The sound played when you are whispered. Click the speaker on a line to hear it. Sounds from"
            .. " LibSharedMedia addons such as Details and WeakAuras are listed too. The game's own whisper"
            .. " sound still plays.")
        Row("Battle.net whispers too", S.Check(c, Opt("whisperBNet"), function(on) YippRouteDB.whisperBNet = on end),
            "Plays the sound for a Battle.net whisper as well.")
end)

-- Blizzard's bars and windows: the bag bar and micro menu out of the way (BarHide.lua), Blizzard's windows scaled,
-- and the bag windows moved (Movers.lua). (The talent window is the Talents page's.)
local BuildWindows = QoLPage("windows", function(L, c, Section, Row, Opt)
        Section("Bag bar and micro menu", "hidden, or shown on mouseover", { find = "blizzard bars hide", icon = 133633,
            master = MASTER.bagBars })
        local BAR = { { "show", "As Blizzard has it" }, { "hover", "Only under the mouse" }, { "hide", "Hidden" } }
        local function BarDrop(key)
            local d
            d = S.Dropdown(c, 190, BAR, function(v) YR.SetBarHide(key, v) d:Refresh() end)
            function d:Refresh()
                local now = YippRouteDB[key] or "show"
                for _, o in ipairs(BAR) do if o[1] == now then self:SetValue(o[2]) end end
            end
            return d
        end
        Row("Bag bar", BarDrop("bagBar"), "The row of bags at the bottom right. On mouseover: invisible until you point at it. Hidden:"
            .. " removed, and B still opens your bags. It keeps its Edit Mode position and shows while Edit Mode"
            .. " is open.")
        Row("Micro menu", BarDrop("microMenu"), "The row of small menu buttons. Same choices as the bag bar. Your key bindings keep working.")

        Section("Window scale", "100 is Blizzard's size", { find = "window sizes", icon = 134063, master = MASTER.windowScale })
        Row("Social window (percent)", RowSlider(c, 50, 150, 5, function() return YR.WindowScale("social") end,
            function(v) YR.SetWindowScale("social", v) end, 260),
            "Scale of the friends and guild window.")
        Row("Group finder (percent)", RowSlider(c, 50, 150, 5, function() return YR.WindowScale("lfg") end,
            function(v) YR.SetWindowScale("lfg", v) end, 260), "Scale of the group finder window.")
        Row("Reset scale", S.Button(c, "Reset", function()
            YR.SetWindowScale("social", 100)
            YR.SetWindowScale("lfg", 100)
            YR:RefreshWindow()
        end, nil, 90))

        Section("Bag position", "move the bag windows", { icon = "Interface\\Icons\\INV_Misc_Bag_09", master = MASTER.bagMove })
        Row("Move the combined bag", S.Check(c, function() return YippRouteDB.moveBag == true end, function(on)
            YippRouteDB.moveBag = on
            YR.MoverPlace("bag")
        end), "Drag Blizzard's combined bag by its title bar. It opens there from then on. Not in combat.")
        Row("Move the reagent bag", S.Check(c, function() return YippRouteDB.moveReagentBag == true end, function(on)
            YippRouteDB.moveReagentBag = on
            YR.MoverPlace("reagentBag")
        end), "The same for the reagent bag.")
        Row("Reset positions", S.Button(c, "Reset", function()
            YR.MoverReset("bag")
            YR.MoverReset("reagentBag")
        end, nil, 90), "Both bags open where Blizzard puts them again.")

        -- (NpcMarkers.lua: the game's own layout puts the icon under Forever's level badge - the owner, 2026-11-10)
        Section("Nameplate crowd control", "beside the level, not under it", { find = "nameplate sap stun cc level", icon = 132310,
            master = { Opt("plateCC"), function(on) YippRouteDB.plateCC = on YR.ApplyParts() end } })
        Row("About it", S.Text(c, 12, S.C.muted),
            "The game shows a Sap, stun or fear on an enemy's nameplate as an icon at the right end of its health bar,"
            .. " where the level badge covers it. On, the icon sits to the right of the level instead.")
end)

-- Talents: the talent window (TalentFade.lua: see-through, size, moving it) and the talent builds (Talents.lua).
-- (Both were cards on Bars & windows, until the Interface tab gave them room: 2026-10-20.)
-- (the builds first: their card is the page's width, and a half card before it left a hole beside it)
-- The talent window (TalentFade.lua). Talent builds - what to take at each level - were a card here until 2026-10-21;
-- they are the Levelling tab's Talents page now ("the talent planner belongs somewhere else than Interface" - the owner).
local BuildTalents = QoLPage("talents", function(L, c, Section, Row, Opt)
        Section("Talent window", "see-through and movable", { find = "fade transparent", icon = 136243, master = MASTER.talentWin, wide = true })
        Row("Background transparency (percent)", RowSlider(c, 0, 100, 5, YR.TalentFade, YR.SetTalentFade, 260),
            "How much of the talent window's background is faded out. 0: Blizzard's own. Talents, text and"
            .. " buttons stay solid.")
        Row("Sliders on the talent window", S.Check(c, Opt("talentFadeSlider"), function(on)
            YippRouteDB.talentFadeSlider = on
            YR.TalentFadeApply()
        end), "Adds transparency and scale sliders to the bottom of the talent window.")
        Row("Scale (percent)", RowSlider(c, 50, 150, 1, YR.TalentScale, YR.SetTalentScale, 260),
            "Makes the talent window smaller or larger. 100: Blizzard's size; never larger than fits your screen. Not in combat.")
        Row("Talents before level 10", S.Check(c, Opt("talentEarly"), function(on)
            YippRouteDB.talentEarly = on
            YR.ApplyParts()
            if YR.TalentEarlyApply then YR.TalentEarlyApply() end
        end), "Your talent key (N) opens Headstart's Talents page before level 10: your class's trees and what to take"
            .. " at each level, to look at and plan. The points to spend come at 10.")
        Row("Move by dragging", S.Check(c, Opt("talentMove"), function(on)
            YippRouteDB.talentMove = on
            YR.TalentPlace()
        end), "Drag the talent window by its title bar or any empty area. It opens there from then on. The"
            .. " spellbook is the same window and moves with it. Not in combat.")
        Row("Reset position", S.Button(c, "Reset", function() YR.TalentResetPosition() end, nil, 90),
            "Moves the window back to the middle of the screen.")
end)

-- General: what is about no one thing you do - the game's cinematics, and Headstart itself (its minimap button,
-- the colour of its windows). The owner looked for Skip cinematics under Bars & windows and would never have
-- found it there (2026-10-14). First in the menu after All features, under no group: where you look for what fits
-- nowhere.
local BuildGeneral = QoLPage("general", function(L, c, Section, Row, Opt)
        Section("Intro cinematic", "skipped on a new character", { find = "skip cinematic intro movie opening", icon = 133885,
            master = { Opt("skipCinematic"), function(on) YippRouteDB.skipCinematic = on end } })
        Row("About skipping it", S.Text(c, 12, S.C.muted),
            "Ends a new character's opening flight over its zone as it starts. Every other cinematic plays. Hold Shift as"
            .. " you enter the world to watch it. On unless you turn it off.")

        -- (its only switch was on the routes' settings page, which is not there while the routes are off -
        -- as on every new install)
        Section("Headstart's minimap button", "the button by the minimap", { find = "minimap icon button hide", icon = 134269,
            master = { function() return YR.OptionSet("minimapButton") end, function(on) YR:ShowMinimapButton(on) end } })
        Row("About the button", S.Text(c, 12, S.C.muted),
            "Headstart's own button by the minimap: left click opens this window, right click a menu of its windows. Off: /headstart"
            .. " and /hs still open them.")

        Section("Headstart's look", "the colour of Headstart's own windows", { find = "accent colour color theme", icon = 134123 })
        local options = {}
        for _, a in ipairs(S.ACCENTS) do options[#options + 1] = { a[1], a[2] } end
        local accent
        accent = S.Dropdown(c, 190, options, function(v)
            local was = YippRouteDB.accent
            YippRouteDB.accent = v ~= "ember" and v or nil
            -- (said once, in chat: a row kept for these words stood empty under the colour until one was picked)
            if YippRouteDB.accent ~= was then YR.Print("the new colour shows after Reload UI (the button at the bottom of this window).") end
            YR:RefreshWindow()
        end)
        function accent:Refresh()
            local now = YippRouteDB.accent or "ember"
            for _, a in ipairs(S.ACCENTS) do if a[1] == now then self:SetValue(a[2]) end end
        end
        Row("Accent colour", accent, "The colour of Headstart's windows: their edges, switches and buttons. A new one shows after"
            .. " Reload UI.")

        Section("Put back everything", "your screen as it was before Headstart", { find = "undo revert reset restore uninstall remove put back",
            icon = 134520 })
        Row("Put back everything Headstart changed", S.Button(c, "Put back...", function() YR.AskPutBack() end, nil, 110),
            "Turns quality of life and Character setup off, and puts this character's bars, macros, key bindings, game settings,"
            .. " Edit Mode layout and chat windows back as they were before Headstart first changed them. Asks first. Also"
            .. " /headstart putback")
end)

local function QoLRefresh(key, extra)
    return function()
        for _, ctl in ipairs(qolPages[key].controls) do if ctl.Refresh then ctl:Refresh() end end
        if extra then extra() end
    end
end

-- ---------------------------------------------------------------------------
-- All features: the first page. Everything Headstart does as one card each - its name, one line, and
-- its switch - so nothing has to be found before it can be turned on. A click on a card opens its
-- settings. A feature with more than one switch (or a choice instead of a switch) says where it
-- stands in place of the switch.
--   f: icon, name, desc, page (a QoL page's key), section (the card on that page), get/set (its one
--   switch), state() (the words shown without a switch), go() (opens something else than a QoL page)
-- ---------------------------------------------------------------------------
local front = { cards = {} }
local function HomeFeatures()
    local function Toggle(key, after)
        return function() return YR.OptionSet(key) end, function(on)
            YippRouteDB[key] = on and true or false
            if after then after(on) end
        end
    end
    local function F(icon, name, desc, page, section, get, set)
        return { icon = icon, name = name, desc = desc, page = page, section = section, get = get, set = set }
    end
    -- a setting on a card that holds other things too: not a switch for the whole card (see QoLPage)
    local function Plain(f) f.plain = true return f end
    local setup = F(134166, "Bar profiles & planner", "Your bars, macros and interface on every character.", nil, nil,
        function() return YR.SetupOn() end, YR.SetSetupOn)
    setup.go = function() YR:ShowSettingsTab("setup") end
    local talents = F(132222, "Talent builds", "What to take at each level, followed here.", nil, nil,
        function() return YR.TalentFollowed and YR.TalentFollowed() ~= nil end, function(on)
            if not on then YR.TalentFollow(nil) return end
            local list = YR.TalentBuildsOf and YR.TalentBuildsOf(YR.TalentClassID()) or {}
            if list[1] then YR.TalentFollow(list[1].key) end
        end)
    talents.go = function() YR:ShowSettingsTab("builds") end
    -- (General's two cards - the intro cinematic, the minimap button - stood first until 2026-10-20: "general
    -- settings don't need to be in All features" - the owner. They are on General, last in the menu.)
    local groups = {
        { "Levelling",
            F(132181, "World marker", "Your map pin, shown in the world.", "quests", "World marker",
                Toggle("waypoint", function() YR.ApplyParts() end)),
            F(133631, "Quest item buttons", "Quest items and rewards you use, a click away.", "quests", "Quest item buttons",
                Toggle("questItems", function() YR.QuestItemsApply() end)),
            F(131013, "Quest mob markers", "Enemies you need for a quest, marked.", "quests", "Quest mob markers",
                Toggle("npcMarkers", function() YR.ApplyParts() end)),
            F(132049, "Quests on NPC tooltips", "What an NPC has for you, when you hover it.", "quests",
                "Quests on NPC tooltips", Toggle("questTips", function() YR.ApplyParts() end)),
            F(132739, "Quest rewards", "A reward picked and the quest handed in, up to a level.", "quests", "Quest rewards",
                function() return YR:RewardSettings().on == true end, function(on) YR:RewardSettings().on = on end),
            F(134939, "Journey", "Your road logged: distance, time, gold, loot.", "journey", "Journey",
                function() return YippRouteDB.journey ~= false end,
                function(on) if on then YippRouteDB.journey = nil else YippRouteDB.journey = false end YR.ApplyParts() end),
            F(236562, "Level splits", "Your time at each level, against your best run.", "journey", "Level splits",
                Toggle("showSplits", function(on) YR:ShowSplits(on) end)),
            F(132239, "Flight timer", "Time left while you fly.", "journey", "Flight timer",
                Toggle("flightTimer", function(on) YR:SetFlightTimer(on) end)),
            F(134440, "Boat timer", "When the boat at your dock leaves.", "journey", "Boat timer",
                Toggle("boatTimer", function() YR.BoatTimerApply() end)),
            F(135805, "Camp icon", "Lit near a camp, or while its buff runs.", "journey", "Camp icon",
                Toggle("camp", function(on) YR.SetCampIcon(on) end)),
            F(134376, "Reminders", "Trainer, talent points and repairs, said in time.", "reminders", "Reminders",
                MASTER.reminders[1], MASTER.reminders[2]),
            F(136101, "Level-up workout", "Push-ups when you level, for fun and fitness.", "reminders", "Level-up workout",
                Toggle("workout", function() YR.ApplyParts() end)),
            F(132836, "Profession cooldowns", "Salt Shaker, Mooncloth, transmutes: told when ready.", "reminders",
                "Profession cooldowns", Toggle("profCooldowns", function() YR.SettingChanged() end)),
            talents,
        },
        { "Loot & gear",
            F(136246, "Glimmer", "Herbs, ore, chests and quest objects light up.", "glimmer", "Glimmer",
                Toggle("glimmer", function() YR.SettingChanged() end)),
            F(133939, "Herb and ore tracking", "Find Herbs and Find Minerals take turns.", "glimmer", "Herb and ore tracking",
                Toggle("trackSwap", function() YR.SettingChanged() end)),
            F(237381, "Minimap node pins", "A herb or ore you hover on the minimap stays until you get there.", "glimmer",
                "Minimap node pins", Toggle("nodePins", function() YR.SettingChanged() end)),
            F(133784, "Loot feed", "Recent loot, in lines that fade.", "loot", "Loot feed",
                Toggle("lootFeed", function() YR.LootFeedApply() end)),
            F(237281, "Gold farm", "What your farming earns an hour, priced with TSM.", "loot",
                "Gold farm", Toggle("goldFarm", function() YR.GoldFarmApply() end)),
            F("Interface\\Icons\\INV_Misc_Bag_09", "Characters", "Bags, bank and gold of your other characters.", "alts",
                "Characters", Toggle("alts")),
        },
        { "Social",
            F("Interface\\Icons\\INV_Misc_Note_01", "Chat buttons", "Slim or hide the buttons beside chat.", "chat", "Chat buttons",
                MASTER.chatButtons[1], MASTER.chatButtons[2]),
            F(134939, "Chat log", "Search and copy chat, past sessions too.", "chat", "Chat log",
                Toggle("chatLog", function() YR.ChatLogApply() end)),
            F(133469, "Whisper sound", "Your own sound for whispers.", "chat", "Whisper sound",
                MASTER.whisperSound[1], MASTER.whisperSound[2]),
            F(134149, "Accept invites", "Group invites accepted, and who whispers \"inv\" invited.", "group", "Invites",
                MASTER.invites[1], MASTER.invites[2]),
            F(133884, "Quest group finder", "Ask chat for a group, see who answers.", "group", "Quest group finder",
                Toggle("questLFG")),
        },
        { "On screen",
            F(236562, "XP bar", "Rested and quest XP on a bar of your own.", "xpbar", "XP bar",
                function() return YR.XPBarOn() end, function(on) YR.XPBarDB().on = on YR.XPBarApply() end),
            F(132349, "Swing timer", "Bars for your auto-attacks.", "swing", "Swing timer",
                function() return YR.SwingDB().on == true end, function(on) YR.SwingDB().on = on YR.SwingApply() end),
            F(136048, "Health bar", "Your health on a bar of Headstart's own.", "swing", "Health and power bars",
                function() return YR.SwingDB().health == true end,
                function(on) YR.SwingDB().health = on or nil YR.ApplyParts() YR.SwingApply() end),
            F(136048, "Power bar", "Your rage, energy or mana on a bar of Headstart's own.", "swing", "Health and power bars",
                function() return YR.SwingDB().power == true end,
                function(on) YR.SwingDB().power = on or nil YR.ApplyParts() YR.SwingApply() end),
            Plain(F(136048, "Hide spend flash", "No pale block where you spent energy, rage or mana.", "swing", "Health and power bars",
                function() return YippRouteDB.powerFlashOff == true end,
                function(on) YippRouteDB.powerFlashOff = on or nil YR.PowerFlashApply() end)),
            F(136048, "Cast bar", "Your casts on a bar of Headstart's own.", "swing", "Cast bar",
                function() return YR.SwingDB().cast == true end,
                function(on) YR.SwingDB().cast = on or nil YR.ApplyParts() YR.SwingApply() end),
            F(133434, "Trinket buttons", "Your trinkets on screen. Click one to swap.", "trinkets", "Trinket buttons",
                Toggle("trinketBar", function(on) YR.ShowTrinketBar(on) end)),
        },
        { "Blizzard's UI",
            F(133633, "Bag bar and micro menu", "Hidden, or shown on mouseover.", "windows", "Bag bar and micro menu",
                MASTER.bagBars[1], MASTER.bagBars[2]),
            F(134063, "Window scale", "Blizzard's windows smaller or larger.", "windows", "Window scale",
                MASTER.windowScale[1], MASTER.windowScale[2]),
            F(132310, "Nameplate crowd control", "A Sap or stun beside the level, not under it.", "windows",
                "Nameplate crowd control", Toggle("plateCC", function() YR.ApplyParts() end)),
            F(136243, "Talent window", "See-through and movable.", "talents", "Talent window",
                MASTER.talentWin[1], MASTER.talentWin[2]),
            F(132349, "Damage meter skin", "A tidy top bar for the game's damage meter.", "skins", "Damage meter skin",
                MASTER.dmgSkin[1], MASTER.dmgSkin[2]),
        },
        { "Character setup", setup },
    }
    -- a feature that is shelved has no card (QuestLFG.lua)
    for _, group in ipairs(groups) do
        for i = #group, 2, -1 do
            if group[i].name == "Quest group finder" and not YR.QuestLFGAvailable then table.remove(group, i) end
        end
    end
    return groups
end

local function HomeGo(f)
    if f.go then f.go() return end
    settings.ShowTab(f.page)
    for _, e in ipairs(settings.index) do
        if e.card and e.key == f.page and e.label == f.section then YR.SettingsGo(e) return end
    end
end

local function HomeCard(parent, f, w)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 58)
    S.Fill(b, S.C.card)
    local edge = S.Border(b, S.C.line)
    local hl = S.Fill(b, S.C.hover, "BACKGROUND", 1)
    hl:Hide()
    local icon = S.Icon(b, f.icon, 24)
    icon:SetPoint("TOPLEFT", 12, -10)
    local name = S.Text(b, 13)
    name:SetPoint("TOPLEFT", 46, -9)
    name:SetWidth(w - 46 - 62)
    name:SetText(f.name)
    local desc = S.Text(b, 11, S.C.muted)
    desc:SetPoint("TOPLEFT", 46, -27)
    desc:SetWidth(w - 46 - 62)
    desc:SetHeight(26)
    desc:SetWordWrap(true)
    desc:SetJustifyV("TOP")
    desc:SetText(f.desc)
    local sw, state
    if f.get then
        sw = S.Switch(b, f.get, function(on) f.set(on) YR:RefreshWindow() end)
        sw:SetPoint("TOPRIGHT", -12, -9)
    else
        state = S.Text(b, 11, S.C.muted)
        state:SetPoint("TOPRIGHT", -12, -11)
        state:SetJustifyH("RIGHT")
    end
    b:SetScript("OnEnter", function() hl:Show() edge:Color(S.C.lineHi) end)
    b:SetScript("OnLeave", function() hl:Hide() edge:Color(S.C.line) end)
    b:SetScript("OnClick", function() HomeGo(f) end)
    function b:Refresh()
        local on
        if sw then
            sw:Refresh()
            on = f.get() and true or false
        else
            local text = f.state()
            state:SetText(text)
            on = text ~= "Off" and text ~= "No recipient" and not text:find("^0 of")
            state:SetTextColor(unpack(on and S.C.accent or S.C.muted))
        end
        on = on and (f.go ~= nil or YR.QoLOn())
        icon:SetDesaturated(not on)
        icon:SetAlpha(on and 1 or 0.6)
        name:SetTextColor(unpack(on and S.C.text or S.C.sub))
    end
    return b
end

-- What is new in this version: the same cards, first on the page, until you hide them.
local NEWS_FOR = "0.10.0"
local NEWS = { ["World marker"] = true, ["Quest item buttons"] = true, ["Quest mob markers"] = true, ["Quests on NPC tooltips"] = true }
function YR.HomeNews() return NEWS_FOR, NEWS end

local function BuildHome(page)
    local area = S.ScrollArea(page, CW - 24, CH - 64)
    area:SetPoint("TOPLEFT", 16, -4)
    local c = area.content
    c:SetWidth(CW - 40)
    local gap = 8
    local w = math.floor((CW - 40 - 2 * gap) / 3)
    local groups = HomeFeatures()
    local function Grid(parent, list, y)
        for i, f in ipairs(list) do
            local col = (i - 1) % 3
            local card = HomeCard(parent, f, w)
            card:SetPoint("TOPLEFT", col * (w + gap), y)
            front.cards[#front.cards + 1] = card
            if col == 2 or i == #list then y = y - 58 - gap end
        end
        return y
    end
    local function Head(parent, text, y)
        local head = S.Text(parent, 11, S.C.muted)
        head:SetPoint("TOPLEFT", 2, y - 6)
        head:SetText(text:upper())
        return y - 26
    end

    -- everything under the news is one frame, so it moves up as one when the news is hidden
    local body = CreateFrame("Frame", nil, c)
    body:SetSize(CW - 40, 10)
    local newsH, bodyH = 0, 0
    local news
    local newsUp, Lay = false, nil
    -- In a test client (the beta): what you set up is kept in that client's own folder, which the
    -- live game never reads, and nothing moves it for you. Said at the top of this page, with the
    -- way to keep it one click away (Move settings). It is about something to do later, so hiding
    -- it is for a week at a time; on the live game it is never there.
    local BANNER_H = 62
    local banner = CreateFrame("Frame", "HeadstartBetaBanner", c)
    banner:SetSize(CW - 40, BANNER_H)
    S.Fill(banner, S.C.accentD)
    S.Border(banner, S.C.accent)
    local bannerTitle = S.Text(banner, 14)
    bannerTitle:SetPoint("TOPLEFT", 14, -10)
    bannerTitle:SetText("Your beta settings stay in the beta")
    local bannerNote = S.Text(banner, 12, S.C.sub)
    bannerNote:SetPoint("TOPLEFT", 14, -30)
    bannerNote:SetPoint("RIGHT", -300, 0)
    bannerNote:SetJustifyH("LEFT")
    bannerNote:SetWordWrap(true)
    bannerNote:SetText("The live game keeps its own settings, and nothing moves yours there. Before launch, copy one file into the"
        .. " live game's folder, or save your settings as a text.")
    local how = S.Button(banner, "Show me how", function() YR.TransferShow() end, "primary", 130)
    how:SetPoint("RIGHT", -150, 0)
    local later = S.Button(banner, "Hide for a week", function()
        YippRouteDB.betaNoteUntil = time() + 7 * 86400
        Lay()
    end, "ghost", 130)
    later:SetPoint("RIGHT", -12, 0)
    banner:Hide()
    function Lay()
        local up = YR.BetaClient() and time() >= (tonumber(YippRouteDB.betaNoteUntil) or 0)
        local y = 0
        banner:SetShown(up)
        if up then
            banner:ClearAllPoints()
            banner:SetPoint("TOPLEFT", 0, -2)
            y = y - BANNER_H - 10
        end
        if news and newsUp then
            news:ClearAllPoints()
            news:SetPoint("TOPLEFT", 0, y)
            y = y - newsH
        end
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", 0, y)
        c:SetHeight(-y + bodyH + 30)
        if area.UpdateScrollChildRect then area:UpdateScrollChildRect() end
    end
    front.lay = Lay
    if YippRouteDB.newsSeen ~= NEWS_FOR then
        news = CreateFrame("Frame", nil, c)
        news:SetPoint("TOPLEFT", 0, 0)
        news:SetSize(CW - 40, 10)
        local fresh = {}
        for _, group in ipairs(groups) do
            for i = 2, #group do if NEWS[group[i].name] then fresh[#fresh + 1] = group[i] end end
        end
        local y = Head(news, "New in this version", -4)
        local hide = S.Button(news, "Hide", function()
            YippRouteDB.newsSeen = NEWS_FOR
            news:Hide()
            newsUp = false
            Lay()
        end, "ghost", 60)
        hide:SetHeight(20)
        hide:SetPoint("TOPRIGHT", 0, -4)
        y = Grid(news, fresh, y)
        newsH = -y + 6
        news:SetHeight(newsH)
        newsUp = true
    end
    body:SetPoint("TOPLEFT", 0, -newsH)

    -- Each group folds to its heading: a click on it and its cards go, again and they are back; the heading says how
    -- many of its features are on, folded or not (the owner, 2026-10-20: "should there be some collapse here too?").
    -- Open is how a group starts, as a page's cards do; the ones you fold are remembered (YippRouteDB.homeFolded).
    local heads = {}
    local function LayBody()
        local folded = type(YippRouteDB.homeFolded) == "table" and YippRouteDB.homeFolded or {}
        local y = -4
        for _, h in ipairs(heads) do
            local top, shut = y, folded[h.name] == true
            h.shut = shut
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, y)
            h.arrow:SetRotation(shut and -math.pi / 2 or math.pi)     -- (the art points up: turned right, or down)
            h:Count()
            y = y - 26
            for i, card in ipairs(h.cards) do
                card:SetShown(not shut)
                if not shut then
                    local col = (i - 1) % 3
                    card:ClearAllPoints()
                    card:SetPoint("TOPLEFT", col * (w + gap), y)
                    if col == 2 or i == #h.cards then y = y - 58 - gap end
                end
            end
            y = y - 4
            if h.span then          -- (the group the tour points at: its heading and its cards)
                h.span:ClearAllPoints()
                h.span:SetPoint("TOPLEFT", 0, top)
                h.span:SetSize(CW - 40, math.max(22, top - y - 6))
            end
        end
        bodyH = -y
        body:SetHeight(bodyH)
    end
    for _, group in ipairs(groups) do
        local h = CreateFrame("Button", nil, body)
        h:SetSize(CW - 40, 22)
        h.name = group[1]
        h.arrow = h:CreateTexture(nil, "ARTWORK")
        h.arrow:SetSize(10, 10)
        h.arrow:SetPoint("LEFT", 2, -2)
        S.ArtTexture(h.arrow, "up")
        h.arrow:SetVertexColor(unpack(S.C.muted))
        h.text = S.Text(h, 11, S.C.muted)
        h.text:SetPoint("LEFT", 18, -2)
        h.text:SetText(group[1]:upper())
        h.count = S.Text(h, 11, S.C.muted)
        h.count:SetPoint("RIGHT", -2, -2)
        h.count:SetJustifyH("RIGHT")
        h.cards, h.span, h.shut = {}, false, false
        for i = 2, #group do
            local card = HomeCard(body, group[i], w)
            front.cards[#front.cards + 1] = card
            h.cards[#h.cards + 1] = card
        end
        function h:Count()
            local on = 0
            for i = 2, #group do
                local f = group[i]
                if f.get and f.get() then on = on + 1 end
            end
            self.count:SetText(("%d of %d on"):format(on, #group - 1))
        end
        h:SetScript("OnEnter", function(self) self.text:SetTextColor(unpack(S.C.text)) end)
        h:SetScript("OnLeave", function(self) self.text:SetTextColor(unpack(S.C.muted)) end)
        h:SetScript("OnClick", function(self)
            YippRouteDB.homeFolded = type(YippRouteDB.homeFolded) == "table" and YippRouteDB.homeFolded or {}
            YippRouteDB.homeFolded[self.name] = (not YippRouteDB.homeFolded[self.name]) or nil
            LayBody()
            Lay()
        end)
        if group[1] == "Automation" then
            h.span = CreateFrame("Frame", nil, body)
            tourAt.automation = h.span
        end
        heads[#heads + 1] = h
    end
    front.heads, front.layBody = heads, LayBody
    LayBody()
    Lay()
end

local function RefreshHome()
    for _, card in ipairs(front.cards) do card:Refresh() end
    if front.layBody then front.layBody() end   -- (each heading's count of what is on)
    if front.lay then front.lay() end           -- (the beta's banner: there, or hidden for now)
end
--- All features' group headings once the page is built (for the tests): each with its name, shut, cards.
function YR.HomeHeads() return front.heads end
--- The cards on the first page (for the tests): { { name, on or state }, ... } once it has been opened.
function YR.HomeFeatures() return HomeFeatures() end
function YR.SettingsIndex() return settings.index or {} end
--- A QoL page's layout once it is built: its cards, and Reflow (the tests).
function YR.SettingsLayout(key) return qolPages[key] and qolPages[key].L end
--- How far down QoL's menu reaches, and the room it has (for the tests).
function YR.SettingsMenuFits() return settings.navBottom, PH end

-- The menu, on two tabs - and the All features page has the same groups in the same order (the owner,
-- 2026-10-15: "All features has another grouping than the menu - what is best?"; one map to learn, not two).
-- Every page is named after the thing it is about, the name a player would look for, and one thing has one place.
-- QoL, what Headstart does for you:
--   Levelling       the quest helpers and rewards; the journey and its timers; reminders
--   Loot & gear     Glimmer and herb and ore tracking, the loot feed and log, your other characters
--   (Automation - the class trainer, restock, the bank and mail - and upgrades, instances and the death recap were
--   taken out 2026-11-18: the owner kept what he plays with.)
--   Social          chat; invites and the quest group finder
--   Headstart       General: cinematics, Headstart's minimap button, the colour of its windows (last: not a feature)
-- Interface, what it puts on your screen and does to Blizzard's:
--   On screen       the XP bar, combat bars, trinkets
--   Blizzard's UI   Blizzard's bars and windows, the talent window and builds, a skin for the damage meter
-- (Regrouped 2026-10-14 at the owner's asking; the small pages merged and Quality of life's switch moved to All
-- features the same day; General, Automation and one grouping for both on 2026-10-15; the Interface tab, the
-- Quests and Talents pages, invites to Group and General last on 2026-10-20: "better sidebar groups".)
-- Each page says what is on it under its name (its sections, as links: PageHead).
local BuildBuilds, RefreshBuilds          -- (made in a block of their own, below)
local CATEGORIES = {
    -- QoL: what Headstart does for you
    { key = "home", tab = "qol", label = "All features", build = BuildHome, refresh = RefreshHome, icon = "Interface\\AddOns\\Headstart\\art\\logo",
      scope = "Every character on this account",
      desc = "Everything Headstart does. Switch a feature on here; click its card for the settings." },
    { group = "Levelling", tab = "qol" },
    { key = "quests", label = "Quests", build = BuildQuests, refresh = QoLRefresh("quests", RefreshRewards), icon = 236664,
      status = function() return YR.Option("waypoint") or YR.Option("questItems") or YR.Option("npcMarkers") or YR.Option("questTips")
          or YR:RewardSettings().on == true end,
      scope = "Every character; quest rewards per class",
      desc = "Your map pin in the world, quest items a click away, quest mobs marked, quests on tooltips and rewards." },
    -- (a Levelling tab page for a day, 2026-10-21, then here: "keep Levelling, and move Talents in" - the owner)
    { key = "builds", label = "Talents", build = function(f) BuildBuilds(f) end, refresh = function() RefreshBuilds() end, icon = 132222,
      status = function() return YR.TalentFollowed and YR.TalentFollowed() ~= nil end,
      scope = "Every character; the build you follow per character",
      desc = "What to take at each level. Follow a build, and the talent points notice says which talent is next." },
    { key = "journey", label = "Journey", build = BuildJourney, refresh = QoLRefresh("journey"), icon = 134939,
      status = function() return YippRouteDB.journey ~= false or YR.Option("showSplits") or YR.Option("flightTimer") or YR.Option("camp")
          or YR.Option("boatTimer") end,
      scope = "Every character; each has its own journey and run",
      desc = "Your road as a story, your level splits, the flight and boat timers, and the camp icon." },
    { key = "reminders", label = "Reminders", build = BuildReminders, refresh = QoLRefresh("reminders"), icon = 134376,
      status = function() return YR.Option("remindTrainer") or YR.Option("remindTalents") or YR.Option("durability") or YR.Option("workout")
          or YR.Option("profCooldowns") end, scope = "Every character on this account",
      desc = "Said when something needs doing: the trainer, talent points to spend (on screen), repairs, a workout as you level,"
          .. " profession cooldowns." },
    { group = "Loot & gear" },
    { key = "glimmer", label = "Glimmer & tracking", build = BuildGlimmer, refresh = QoLRefresh("glimmer"), icon = 136246,
      status = function() return YR.Option("glimmer") or YR.Option("trackSwap") or YR.Option("nodePins") end,
      scope = "Every character on this account",
      desc = "Herbs, ore, chests, quest objects and your bobber light up as you walk up to them, herb and ore tracking take"
          .. " turns, and a node you hover on the minimap stays as a pin." },
    { key = "loot", label = "Loot & gold farm", build = BuildLoot, refresh = QoLRefresh("loot"), icon = 133784,
      status = function() return YR.Option("lootFeed") or YR.Option("goldFarm") end,
      scope = "Every character; the log and the gold farm session per character",
      desc = "Recent loot as lines on screen, a log with session totals, and what your farming earns an hour." },
    { key = "alts", label = "Other characters", build = BuildAlts, refresh = QoLRefresh("alts"), icon = "Interface\\Icons\\INV_Misc_Bag_09",
      status = function() return YR.Option("alts") end, scope = "Every character on this account",
      desc = "The bags, bank and gold of your other characters." },
    { group = "Social" },
    { key = "chat", label = "Chat", build = BuildChat, refresh = QoLRefresh("chat"), icon = "Interface\\Icons\\INV_Misc_Note_01",
      status = function() return YippRouteDB.chatStrip ~= nil or YippRouteDB.chatTTSHide == true or YippRouteDB.chatSocialHide == true
          or YippRouteDB.whisperSound ~= nil or YR.Option("chatLog") end, scope = "Every character on this account",
      desc = "A chat log to search and copy from, a whisper sound, and fewer buttons beside chat." },
    { key = "group", label = "Group", build = BuildGroup, refresh = QoLRefresh("group"), icon = 134149,
      status = function() return YR.AcceptInvitesSet() ~= "off" or YR.WhisperInviteSet() ~= "off" or YR.QuestLFGOn() end,
      scope = "Every character on this account",
      desc = YR.QuestLFGAvailable and "Invites accepted and sent on a whisper, and a group finder for your quests."
          or "Invites accepted and sent on a whisper." },
    { group = "Headstart" },
    { key = "general", label = "General", build = BuildGeneral, refresh = QoLRefresh("general"), icon = 134064,
      status = function() return YR.Option("skipCinematic") end, scope = "Every character on this account",
      desc = "The intro cinematic skipped, Headstart's minimap button, the colour of its windows, and putting everything back." },
    -- Interface: what Headstart puts on your screen, and what it does to Blizzard's
    { group = "On screen", tab = "interface" },
    { key = "xpbar", label = "XP bar", build = BuildXPBar, refresh = QoLRefresh("xpbar"), icon = 236562,
      status = function() return YR.XPBarOn() end, scope = "Every character on this account",
      desc = "Your own experience bar: size, position, colours and text." },
    { key = "swing", label = "Combat bars", build = BuildSwing, refresh = QoLRefresh("swing"), icon = "Interface\\Icons\\INV_Sword_04",
      status = function() return YR.SwingOn() or YippRouteDB.powerFlashOff == true end, scope = "Which bars show per character; the look for all",
      desc = "Swing timer, health, power, cast and range bars, and Blizzard's resource bar without the spend flash." },
    { key = "trinkets", label = "Trinkets & gear sets", build = BuildTrinkets, refresh = QoLRefresh("trinkets"),
      icon = 133434, status = function() return YR.Option("trinketBar") end,
      scope = "Every character on this account",
      desc = "Trinket buttons, and key bindings for equipment sets." },
    { group = "Blizzard's UI" },
    { key = "windows", label = "Bars & windows", build = BuildWindows, refresh = QoLRefresh("windows"), icon = 136243,
      status = function() return YippRouteDB.moveBag == true or YippRouteDB.moveReagentBag == true
          or YippRouteDB.bagBar ~= nil or YippRouteDB.microMenu ~= nil
          or (type(YippRouteDB.windowScale) == "table" and next(YippRouteDB.windowScale) ~= nil) end,
      scope = "Every character on this account",
      desc = "Blizzard's bag bar and micro menu hidden, its windows scaled, and the bags moved." },
    { key = "talents", label = "Talent window", build = BuildTalents, refresh = QoLRefresh("talents"), icon = 136243,
      status = function() return YR.TalentFade() > 0 or YR.Option("talentMove") end,
      scope = "Every character on this account",
      desc = "The talent window see-through, larger or smaller, movable, and open before level 10." },
    { key = "skins", label = "Skins", build = BuildSkins, refresh = QoLRefresh("skins"), icon = 132906,
      status = function() return YR.DamageSkinMode() ~= "off" end, scope = "Every character on this account",
      desc = "Another look for the game's damage meter." },
}
-- each page is on the tab of the group it is under
do
    local tab = "qol"
    for _, t in ipairs(CATEGORIES) do
        if t.tab then tab = t.tab else t.tab = tab end
    end
end
--- Which top tab a QoL page is on: "qol" or "interface".
local function CategoryTab(key)
    for _, t in ipairs(CATEGORIES) do if t.key == key then return t.tab end end
    return "qol"
end
--- The menu's group of each page, for the tests: { [page key] = group name }, "General" for the pages above
--- the first group (All features).
function YR.SettingsMenuGroups()
    local out, group = {}, "General"
    for _, t in ipairs(CATEGORIES) do
        if t.group then group = t.group elseif t.key then out[t.key] = group end
    end
    return out
end
-- Older names for a page ("qol" was the one long page; the talent window had its own, the two skins and
-- the camps too).
local CATEGORY_ALIAS = { qol = "home", main = "home", start = "home", rxpskin = "skins", dmgskin = "skins", camps = "journey",
    rewards = "quests", invites = "group", waypoint = "quests", interface = "xpbar",
    talentwin = "talents", talentbuilds = "builds", characters = "alts" }

-- A main switch at the top of a side menu: its name, the switch at the right, and what it does when you
-- point at it. QoL's menu has Quality of life, Character setup's has its own.
local function MasterRow(side, width, label, get, set, tip)
    local r = CreateFrame("Frame", nil, side)
    r:SetSize(width - 24, 30)
    S.Fill(r, S.C.card)
    S.Border(r, S.C.line)
    r.text = S.Text(r, 13)
    r.text:SetPoint("LEFT", 10, 0)
    r.text:SetText(label)
    local sw = S.Switch(r, get, function(on) set(on) YR:RefreshWindow() end)
    sw:SetPoint("RIGHT", -8, 0)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self) S.Tip(self, tip) end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.masters = ui.masters or {}
    ui.masters[#ui.masters + 1] = sw
    return r
end

-- quiet: the caller draws the window itself afterwards
local function ShowTab(key, quiet)
    key = CATEGORY_ALIAS[key] or key
    settings.tab = key
    settings.lastOn = settings.lastOn or {}
    settings.lastOn[CategoryTab(key)] = key          -- (the page each tab opens on, coming back to it)
    if quiet then return end
    for _, t in ipairs(CATEGORIES) do
        if t.key then
            t.frame:SetShown(t.key == key)
            t.button:Select(t.key == key)
            if t.key == key then settings.Header(t) end
        end
    end
    S.CloseMenu()
    YR:RefreshWindow()
end
settings.ShowTab = ShowTab

--- Build every page not built yet (the search looks through all of them).
local function BuildAllSettings()
    for _, t in ipairs(CATEGORIES) do
        if t.key and not t.built then
            settings.building = t.key
            t.build(t.frame)
            t.built = true
        end
    end
    settings.building = nil
end

local function LabelOf(key)
    for _, t in ipairs(CATEGORIES) do if t.key == key then return t.label end end
    return key
end

-- A page's header: its icon, name and what it's for, and who the settings on it are for, over a rule.
-- Returns the function that fills it in from a page's entry ({ icon, label, desc, scope }).
local function PageHead(page)
    local frame = CreateFrame("Frame", nil, page)
    frame:SetSize(42, 42)
    frame:SetPoint("TOPLEFT", 20, -11)
    S.Border(frame, S.C.lineHi)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local title = S.Text(page, 17)
    title:SetPoint("TOPLEFT", frame, "TOPRIGHT", 12, -2)
    local scopeText = S.Text(page, 11, S.C.muted)
    scopeText:SetPoint("TOPRIGHT", page, "TOPRIGHT", -20, -14)
    scopeText:SetJustifyH("RIGHT")
    local desc = S.Text(page, 12, S.C.muted)
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    desc:SetPoint("RIGHT", page, "RIGHT", -20, 0)
    desc:SetJustifyH("LEFT")
    -- Quality of life's own switch - every feature on this tab on or off - on All features only, where
    -- the scope would be. (It was a row at the top of the menu; the menu was too full, 2026-10-14.)
    local master = CreateFrame("Frame", nil, page)
    master:SetSize(170, 26)
    master:SetPoint("TOPRIGHT", page, "TOPRIGHT", -20, -10)
    master.switch = S.Switch(master, function() return YR.QoLOn() end, function(on) YR.SetQoLOn(on) YR:RefreshWindow() end)
    master.switch:SetPoint("RIGHT")
    master.text = S.Text(master, 13)
    master.text:SetPoint("RIGHT", master.switch, "LEFT", -10, 0)
    master.text:SetText("Quality of life")
    master:EnableMouse(true)
    master:SetScript("OnEnter", function(self) S.Tip(self, "Turns every feature in this menu off at once. Your settings are kept and"
        .. " return when you turn it back on. Account-wide. Reload to finish. Also /headstart qol on|off.") end)
    master:SetScript("OnLeave", function() GameTooltip:Hide() end)
    master:Hide()
    ui.masters = ui.masters or {}
    ui.masters[#ui.masters + 1] = master.switch
    tourAt.qol = master
    local strip = page:CreateTexture(nil, "BORDER")
    strip:SetPoint("TOPLEFT", 16, -TITLE_H + 4)
    strip:SetPoint("TOPRIGHT", -16, -TITLE_H + 4)
    S.Hair(strip, "h")
    S.Set(strip, S.C.line)
    -- (A row of links to the page's sections stood under its description: a ledger is one short list, and the
    -- links were one more row of orange to read past - the owner, 2026-10-21.)
    return function(t)
        icon:SetTexture(t.icon)
        title:SetText(t.label)
        desc:SetText((t.key and not YR.QoLOn())
            and (t.key == "home" and "|cffffb000Quality of life is off, so none of this is running. Turn it on at the top right.|r"
                or "|cffffb000Quality of life is off, so nothing on this page is running. Turn it on at the top of All features.|r")
            or (t.desc or ""))
        local scope = type(t.scope) == "function" and t.scope() or t.scope
        scopeText:SetText(scope and ("Saved as you change it\n" .. scope) or "Saved as you change it")
        master:SetShown(t.key == "home")
        scopeText:SetShown(t.key ~= "home")
        desc:SetPoint("RIGHT", page, "RIGHT", t.key == "home" and -200 or -20, 0)     -- (clear of the switch)
    end
end

-- QoL: its menu is the window's left side on that tab (ui.sideQ); the page is what is beside it.
local function BuildSettings(page)
    settings.index = {}
    -- (what is on the Levelling tab but searched for with the settings: found here, opened there)
    settings.index[1] = { key = "builds", label = "Talent builds",
        tip = "What to take at each level, and a build followed on this character.",
        find = "talent build spec tree level points levelling follow planner", go = function() ShowTab("builds") end }
    settings.sections = {}          -- [page key] = { { title, y, area }, ... }, filled as a page is built
    local nav = ui.sideQ

    -- Find a setting: every row's name and details, on every page.
    local results = CreateFrame("Frame", nil, page)
    results:SetPoint("TOPLEFT", 0, 0)
    results:SetPoint("BOTTOMRIGHT")
    results:SetFrameLevel(page:GetFrameLevel() + 40)
    S.Fill(results, S.C.window)
    results:EnableMouse(true)
    results:Hide()
    results.head = S.Text(results, 13, S.C.sub)
    results.head:SetPoint("TOPLEFT", 22, -18)
    results.items = {}
    local search
    local function Go(e)
        search:SetValue("")
        search:ClearFocus()             -- or the keys you move with would go on typing into it
        results:Hide()
        if e.go then e.go() return end          -- (on another tab)
        ShowTab(e.key)
        if e.of and e.of.open then e.of.open() end        -- a setting in a folded card: the card opened
        -- a page just built for the search has never been laid out: its length is worked out first
        if e.area.UpdateScrollChildRect then e.area:UpdateScrollChildRect() end
        local range = e.area.GetVerticalScrollRange and e.area:GetVerticalScrollRange() or 0
        if e.area.SetVerticalScroll then e.area:SetVerticalScroll(math.max(0, math.min(range, -e.y - 60))) end
        e.row.flash:Show()
        C_Timer.After(1.6, function() e.row.flash:Hide() end)
    end
    local function Search(text)
        text = strtrim(text or ""):lower()
        if text == "" then results:Hide() return end
        BuildAllSettings()
        -- what is named so comes first, then what only says it (a page's place in the menu is no rank: the
        -- minimap button's own card under a tip that mentions it on a page higher up)
        local found, said = {}, {}
        for _, e in ipairs(settings.index) do
            -- what a setting is found by is the same at every keystroke: put together once
            e.hay = e.hay or (e.label .. " " .. (e.tip or "") .. " " .. LabelOf(e.key) .. " " .. (e.find or "")):lower()
            e.name = e.name or (e.label .. " " .. (e.find or "")):lower()
            if e.name:find(text, 1, true) then found[#found + 1] = e
            elseif e.hay:find(text, 1, true) then said[#said + 1] = e end
        end
        for _, e in ipairs(said) do found[#found + 1] = e end
        results.head:SetText(#found == 0 and ("Nothing matches \"" .. text .. "\"")
            or ("%d setting%s"):format(#found, #found == 1 and "" or "s"))
        for i = 1, math.min(#found, 12) do
            local b = results.items[i]
            if not b then
                b = CreateFrame("Button", nil, results)
                b:SetSize(CW - 44, 40)
                b:SetPoint("TOPLEFT", 16, -44 - (i - 1) * 42)
                b.hl = S.Fill(b, S.C.hover)
                b.hl:Hide()
                b.name = S.Text(b, 13)
                b.name:SetPoint("TOPLEFT", 10, -5)
                b.where = S.Text(b, 11, S.C.muted)
                b.where:SetPoint("TOPLEFT", 10, -22)
                b.where:SetPoint("RIGHT", -10, 0)
                b.where:SetJustifyH("LEFT")
                b.where:SetWordWrap(false)
                b:SetScript("OnEnter", function(self) self.hl:Show() end)
                b:SetScript("OnLeave", function(self) self.hl:Hide() end)
                b:SetScript("OnClick", function(self) Go(self.e) end)
                results.items[i] = b
            end
            local e = found[i]
            b.e = e
            b.name:SetText(strtrim(e.label))
            b.where:SetText((e.where or LabelOf(e.key)) .. (e.tip and ("  ·  " .. FirstSentence(e.tip)) or ""))
            b:Show()
        end
        for i = math.min(#found, 12) + 1, #results.items do results.items[i]:Hide() end
        results:Show()
        return found
    end
    search = S.Input(nav, { width = NAV_W - 24, placeholder = "Search settings", onChange = Search })
    search:SetPoint("TOPLEFT", 12, -12)
    tourAt.search = search
    YR.SettingsSearch, YR.SettingsGo = Search, Go      -- for tests
    function YR.SettingsSearching() return results:IsShown() end
    -- A tab at the top clears it too, as a page picked in the menu does: QoL and Interface are one page, and the
    -- results stood over the other tab's pages (the review, 2026-10-21).
    function settings.ClearSearch()
        search:SetValue("")
        search:ClearFocus()
        results:Hide()
    end

    -- (Quality of life's own switch, everything on this tab on or off, was at the top of this menu; it is
    -- at the top of All features now - PageHead - and the menu is the pages alone.)
    -- The menu is the pages of the tab that shows - QoL's or Interface's - under their groups (LayNav).
    local items = {}
    for _, t in ipairs(CATEGORIES) do
        if t.group then
            local g = S.Text(nav, 11, S.C.muted)
            g:SetText(t.group:upper())
            items[#items + 1] = { tab = t.tab, label = g }
        else
            local b = CreateFrame("Button", nil, nav)
            -- (21 high, a group's name 22 with room above it)
            b:SetSize(NAV_W - 16, 21)
            items[#items + 1] = { tab = t.tab, button = b }
            b.bg = S.Fill(b, { 0, 0, 0, 0 })
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(20, 20)
            b.icon:SetPoint("LEFT", 10, 0)
            b.icon:SetTexture(t.icon)
            b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.text = S.Text(b, 13, S.C.sub)
            b.text:SetPoint("LEFT", 38, 0)
            b.text:SetText(t.label)
            -- on or off at a glance: green while something on the page is switched on
            b.dot = b:CreateTexture(nil, "OVERLAY")
            b.dot:SetSize(7, 7)
            b.dot:SetPoint("RIGHT", -10, 0)
            S.ArtTexture(b.dot, "dot")
            function b:Select(on)
                self.selected = on
                self.bg:SetColorTexture(unpack(on and S.C.raised or { 0, 0, 0, 0 }))
                self.text:SetTextColor(unpack(on and S.C.text or S.C.sub))
                self.icon:SetDesaturated(not on)
                self.icon:SetAlpha(on and 1 or 0.8)
                if t.status then
                    self.dot:Show()
                    -- green only while it is really running: nothing is, with quality of life off
                    self.dot:SetVertexColor(unpack((t.status() and YR.QoLOn()) and S.C.green or S.C.muted))
                else
                    self.dot:Hide()
                end
                -- a page with nothing switched on is dimmed, so what is running stands out
                self:SetAlpha((on or not t.status or (t.status() and YR.QoLOn())) and 1 or 0.6)
            end
            b:SetScript("OnEnter", function(self) if not self.selected then self.bg:SetColorTexture(unpack(S.C.hover)) end end)
            b:SetScript("OnLeave", function(self) if not self.selected then self.bg:SetColorTexture(0, 0, 0, 0) end end)
            b:SetScript("OnClick", function() search:SetValue("") search:ClearFocus() results:Hide() ShowTab(t.key) end)
            t.button = b
            tourAt["menu:" .. t.key] = b
        end
    end
    --- The menu of one tab: its groups and pages, top down; the other tab's hidden.
    settings.navBottoms = {}
    function settings.LayNav(tab)
        settings.navTab = tab
        local y = -48
        for _, it in ipairs(items) do
            local f = it.label or it.button
            f:SetShown(it.tab == tab)
            if it.tab == tab then
                f:ClearAllPoints()
                if it.label then
                    f:SetPoint("TOPLEFT", 18, y - 8)
                    y = y - 22
                else
                    f:SetPoint("TOPLEFT", 8, y)
                    y = y - 21
                end
            end
        end
        -- how far down the menu reaches (it has to end inside the window): the longer tab's
        settings.navBottoms[tab] = -y
        settings.navBottom = math.max(settings.navBottoms.qol or 0, settings.navBottoms.interface or 0)
    end
    settings.LayNav("interface")
    settings.LayNav("qol")
    settings.Header = PageHead(page)

    for _, t in ipairs(CATEGORIES) do
        if t.key then
            local f = CreateFrame("Frame", nil, page)
            f:SetPoint("TOPLEFT", 0, -TITLE_H)
            f:SetPoint("BOTTOMRIGHT")
            f:Hide()
            t.frame = f          -- built the first time it's shown (RefreshSettings): a fast first open
        end
    end
    -- The foot of the window: one button that looks like one, Arrange on screen (where every bar, button and icon of
    -- ours stands is set there and nowhere else); the rest quiet words. (Five buttons of one weight stood here, Close
    -- among them, with the window's own X above: the owner, 2026-10-21.)
    local reload = S.Button(page, "Reload UI", function() ReloadUI() end, "ghost", 90)
    reload:SetPoint("BOTTOMLEFT", 10, 14)
    reload:SetTextColour(S.C.sub)
    local arrange = S.Button(page, "Arrange on screen", function()
        if YR.ArrangeOpen() then win:Hide() end
    end, nil, 140)
    arrange:SetPoint("BOTTOMRIGHT", -16, 14)
    tourAt.arrange = arrange
    arrange.tip = "Move Headstart's bars, buttons and icons on a grid: drag them, or click one and use the arrow keys. Also /hs move"
    -- (a new install is shown around by the tour, hints over this window: Welcome.lua)
    local welcome = S.Button(page, "Tour", function() YR.WelcomeShow() end, "ghost", 70)
    welcome:SetPoint("RIGHT", arrange, "LEFT", -6, 0)     -- (pages have buttons of their own beside Reload UI)
    welcome:SetTextColour(S.C.sub)
    welcome.tip = "A quick look around this window: where everything is, a hint at a time"
    local move = S.Button(page, "Move settings", function() YR.TransferShow() end, "ghost", 110)
    move:SetPoint("RIGHT", welcome, "LEFT", -2, 0)
    move:SetTextColour(S.C.sub)
    move.tip = "Your settings, bar profiles and routes as a text, to take to another install: the live game, another computer, a friend. Also /headstart transfer"
    settings.tab = "home"
end

local function RefreshSettings()
    win.subtitle:SetText("")
    -- the tab of the page that shows (a card on All features, or the search, can lead to the other tab's)
    local tab = CategoryTab(settings.tab)
    if settings.navTab ~= tab then settings.LayNav(tab) end
    for name, b in pairs(ui.topTabs or {}) do b:Select(name == tab) end
    for _, t in ipairs(CATEGORIES) do
        if t.key then
            t.frame:SetShown(t.key == settings.tab)
            t.button:Select(t.key == settings.tab)     -- and its on/off dot, as the settings are now
            if t.key == settings.tab then
                if not t.built then
                    settings.building = t.key
                    t.build(t.frame)
                    t.built = true
                    settings.building = nil
                end
                settings.Header(t)
                t.refresh()
            end
        end
    end
end

-- (Talents: its own block, under Lua's two hundred names at a time in one file; its names are
-- declared above CATEGORIES)
do
-- ---------------------------------------------------------------------------
-- Talents: Headstart's builds for a class (Talents.lua) - its three trees with each talent's points, and what to take
-- at each level beside them - and one followed on this character (the talent points notice then says what is next).
-- A card on Interface's Talents page until 2026-10-21; the talent window's own settings stay there (Talent window).
-- ---------------------------------------------------------------------------
local builds = { cells = {}, tabs = {}, rows = {} }
local function Hex(c) return ("%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end   -- (a colour for |cff)
local CELL, CELL_GAP, TREE_GAP = 30, 8, 22     -- a talent's icon, the room between two, and between two trees
local ORDER_ROW = 26

local function BuildsOf(class) return YR.TalentBuildsOf and YR.TalentBuildsOf(class) or {} end
-- The build in view: the one picked, else the one followed (of your class), else the class's first.
local function BuildInView()
    local list = BuildsOf(builds.class)
    for _, b in ipairs(list) do if b.key == builds.key then return b end end
    local followed = builds.class == YR.TalentClassID() and YR.TalentFollowed and YR.TalentFollowed()
    builds.key = followed and followed.key or (list[1] and list[1].key)
    for _, b in ipairs(list) do if b.key == builds.key then return b end end
    return nil
end

-- A talent on the trees, under the mouse: the spell, the levels the build in view takes it at, your own ranks - and on your
-- own build what a click would do, or why it can't.
function builds.Enter(self)
    if not self.spell then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(self.spell) end
    if self.levels and #self.levels > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("This build: level " .. table.concat(self.levels, ", "), 1, 0.82, 0)
    end
    if self.mine then GameTooltip:AddLine(("You have %d of %d"):format(self.mine, self.max), 0.6, 0.9, 0.6) end
    if builds.own and self.node then
        GameTooltip:AddLine(" ")
        if self.refused then GameTooltip:AddLine(self.refused, 1, 0.45, 0.4, true) end
        local why = YR.TalentWhyNot(builds.class, builds.ownPoints or {}, self.node)
        if why then GameTooltip:AddLine("Can't add a point: " .. why, 0.75, 0.75, 0.75, true)
        else GameTooltip:AddLine("Click to add a point", 0.6, 0.9, 0.6) end
        if (self.got or 0) > 0 then GameTooltip:AddLine("Right-click to take one off", 0.75, 0.75, 0.75) end
    end
    GameTooltip:Show()
end
-- Your own build: a click adds a point to the talent, a right-click takes its last one off; what the rules don't allow is
-- refused, and the tooltip says why.
function builds.Click(self, button)
    if not (builds.own and self.node) then return end
    local ok, why
    if button == "RightButton" then ok, why = YR.TalentOwnRemove(builds.class, self.node)
    else ok, why = YR.TalentOwnAdd(builds.class, self.node) end
    YR:RefreshWindow()
    self.refused = (not ok and button == "RightButton") and ("Can't take it off: " .. tostring(why)) or false
    builds.Enter(self)
end

function BuildBuilds(page)
    builds.class = YR.TalentClassID and YR.TalentClassID() or 1
    local top = -12             -- (under QoL's heading: the page is the frame beneath it)
    local classOpts = {}
    for _, o in ipairs(TALENT_CLASSES) do classOpts[#classOpts + 1] = { o[1], o[2] } end
    builds.classes = S.Dropdown(page, 140, classOpts, function(v) builds.class, builds.key = v, nil YR:RefreshWindow() end)
    builds.classes:SetPoint("TOPLEFT", 16, top - 3)
    local function Pick(v)
        builds.key = v
        -- (a build picked while one of your class is followed: that one is followed from now on)
        if builds.class == YR.TalentClassID() and YR.TalentFollowed and YR.TalentFollowed() then YR.TalentFollow(v) end
        YR:RefreshWindow()
    end
    builds.Pick = Pick
    builds.pick = S.Dropdown(page, 290, {}, Pick)
    builds.pick:SetPoint("LEFT", builds.classes, "RIGHT", 8, 0)
    -- (its list is made again as it opens, for the class shown)
    builds.pick:SetScript("OnClick", function(self)
        local opts = {}
        for _, b in ipairs(BuildsOf(builds.class)) do opts[#opts + 1] = { b.key, b.name } end
        S.OpenMenu(self, opts, Pick, 290)
    end)
    builds.follow = S.Switch(page, function() return YR.TalentFollowed and YR.TalentFollowed() ~= nil end, function(on)
        if not on then YR.TalentFollow(nil) YR:RefreshWindow() return end
        -- the build in view when it is your class's, else your class's first
        local own = YR.TalentClassID()
        local key = builds.class == own and builds.key or (BuildsOf(own)[1] and BuildsOf(own)[1].key)
        if key then YR.TalentFollow(key) end
        YR:RefreshWindow()
    end)
    builds.follow:SetPoint("TOPRIGHT", -24, top - 5)
    builds.followText = CreateFrame("Button", nil, page)
    builds.followText.text = S.Text(builds.followText, 13)
    builds.followText.text:SetPoint("RIGHT")
    builds.followText.text:SetText("Follow it on this character")
    builds.followText:SetSize(builds.followText.text:GetStringWidth() + 4, 20)
    builds.followText:SetPoint("RIGHT", builds.follow, "LEFT", -10, 0)
    builds.followText:SetScript("OnClick", function() builds.follow:Click() end)
    builds.followText:SetScript("OnEnter", function(self) S.Tip(self, "This character follows the build in view (of your own"
        .. " class): the talent points notice says which talent it takes next, and its tooltip the next ones. Pick another"
        .. " build and that one is followed.") end)
    builds.followText:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the three trees
    local panelTop = top - 30 - 12
    local h = CH + panelTop - 56                -- (clear of the foot's buttons)
    local col = CELL + CELL_GAP
    local treeW = 4 * col - CELL_GAP
    local trees = CreateFrame("Frame", nil, page)
    trees:SetPoint("TOPLEFT", 16, panelTop)
    trees:SetSize(3 * treeW + 2 * TREE_GAP + 32, h)
    Panel(trees, true)
    for t = 1, 3 do
        local x = 16 + (t - 1) * (treeW + TREE_GAP)
        builds.tabs[t] = S.Text(trees, 14)
        builds.tabs[t]:SetPoint("TOPLEFT", x, -14)
        for row = 1, 7 do
            for c4 = 1, 4 do
                local b = CreateFrame("Button", nil, trees)
                b:SetSize(CELL, CELL)
                b:SetPoint("TOPLEFT", x + (c4 - 1) * col, -40 - (row - 1) * col)
                b.icon = b:CreateTexture(nil, "ARTWORK")
                b.icon:SetAllPoints()
                b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                b.edge = S.Border(b, S.C.line)
                b.rank = S.Text(b, 11, S.C.text)
                b.rank:SetFont(S.FONT, 11, "OUTLINE")
                b.rank:SetPoint("BOTTOMRIGHT", 4, -4)
                b:SetScript("OnEnter", builds.Enter)
                b:SetScript("OnLeave", function(self) self.refused = false GameTooltip:Hide() end)
                b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                b:SetScript("OnClick", builds.Click)
                b:Hide()
                builds.cells[t .. ":" .. row .. ":" .. c4] = b
            end
        end
    end
    -- what the edges say: taken (yours), in the build
    local function Legend(x, color, label)
        local sq = CreateFrame("Frame", nil, trees)
        sq:SetSize(11, 11)
        sq:SetPoint("BOTTOMLEFT", x, 18)
        S.Fill(sq, S.C.field)
        S.Border(sq, color)
        local t = S.Text(trees, 12, S.C.muted)
        t:SetPoint("LEFT", sq, "RIGHT", 7, 0)
        t:SetText(label)
        return x + 18 + t:GetStringWidth() + 18
    end
    Legend(Legend(16, S.C.boxOn, "Taken"), S.C.boxLine, "In this build")
    -- (what follows a build says it in the talent points notice: its settings are QoL's, Reminders)
    local notice = S.Button(trees, "Talent points notice settings", function() YR:ShowSettingsTab("reminders") end, "ghost", 190)
    notice:SetTextColour(S.C.sub)
    notice:SetHeight(24)
    notice:SetPoint("BOTTOMRIGHT", -10, 10)
    notice.tip = "How the notice tells you of points to spend, and which talent is next: QoL, Reminders"
    builds.notice = notice
    -- your own build's two, in the notice's place: start it from one of Headstart's, or empty it. Either asks first when
    -- yours has points.
    StaticPopupDialogs["HEADSTART_OWN_TALENTS"] = {
        text = "Headstart: %s\n\nYour own build's points are replaced.",
        button1 = "Replace", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
        OnAccept = function(_, to) YR.TalentOwnSet(builds.class, to) YR:RefreshWindow() end,
    }
    local function ReplaceOwn(to, what)
        if #(builds.ownPoints or {}) == 0 then YR.TalentOwnSet(builds.class, to) YR:RefreshWindow() return end
        StaticPopup_Show("HEADSTART_OWN_TALENTS", what, nil, to)
    end
    builds.clear = S.Button(trees, "Clear", function() ReplaceOwn({}, "clear your own build?") end, "ghost", 70)
    builds.clear:SetHeight(24)
    builds.clear:SetPoint("BOTTOMRIGHT", -10, 10)
    builds.clear.tip = "Takes every point off your own build. Asks first."
    builds.copy = S.Button(trees, "Start from a build", function()
        local opts = {}
        for _, b in ipairs(BuildsOf(builds.class)) do if not b.own then opts[#opts + 1] = { b.key, b.name } end end
        S.OpenMenu(builds.copy, opts, function(key)
            local from = YR.TalentBuild(builds.class, key)
            if from then ReplaceOwn(from.points, ("start your own build from %s?"):format(from.name)) end
        end, 290)
    end, "ghost", 150)
    builds.copy:SetHeight(24)
    builds.copy:SetPoint("RIGHT", builds.clear, "LEFT", -8, 0)
    builds.copy.tip = "Your own build becomes a copy of one of Headstart's, to change from there."
    builds.none = S.Text(trees, 13, S.C.sub)
    builds.none:SetPoint("CENTER")
    builds.none:SetText("No talent trees for this class yet.")

    -- the order, by level, beside them
    local list = CreateFrame("Frame", nil, page)
    list:SetPoint("TOPLEFT", trees, "TOPRIGHT", 12, 0)
    list:SetPoint("TOPRIGHT", page, "TOPRIGHT", -24, panelTop)
    list:SetHeight(h)
    Panel(list)
    local cap = S.Text(list, 11, S.C.muted)
    cap:SetPoint("TOPLEFT", 14, -14)
    cap:SetText("BY LEVEL")
    local listW = PW - 40 - (3 * treeW + 2 * TREE_GAP + 32) - 12
    builds.area = S.ScrollArea(list, listW - 2, h - 40)
    builds.area:SetPoint("TOPLEFT", 1, -34)
    builds.cw = listW - 2 - 14
end

local function OrderRow(c, w)
    local r = CreateFrame("Frame", nil, c)
    r:SetSize(w, ORDER_ROW)
    r.bg = S.Fill(r, { 0, 0, 0, 0 })
    r.lvl = S.Text(r, 12, S.C.muted)
    r.lvl:SetPoint("LEFT", 14, 0)
    r.name = S.Text(r, 13, S.C.sub)
    r.name:SetPoint("LEFT", 58, 0)
    r.name:SetPoint("RIGHT", -40, 0)
    r.rank = S.Text(r, 12, S.C.muted)
    r.rank:SetPoint("RIGHT", -12, 0)
    return r
end

function RefreshBuilds()
    win.subtitle:SetText("")
    local class = builds.class
    local build = BuildInView()
    builds.own = build and build.own or false
    builds.ownPoints = builds.own and build.points or nil
    builds.notice:SetShown(not builds.own)
    builds.clear:SetShown(builds.own)
    builds.copy:SetShown(builds.own)
    for _, o in ipairs(TALENT_CLASSES) do if o[1] == class then builds.classes:SetValue(o[2]) end end
    builds.pick:SetValue(not build and "No builds for this class yet"
        or build.own and ("%s  (%d of 51)"):format(build.name, #build.points) or build.name)
    builds.follow:Refresh()
    local tree = YR.TalentTrees and YR.TalentTrees[class]
    for _, b in pairs(builds.cells) do b:Hide() end
    for t = 1, 3 do builds.tabs[t]:SetText("") end
    builds.none:SetShown(tree == nil)
    for _, r in ipairs(builds.rows) do r:Hide() end
    if not tree then return end
    local want, levels, spent = {}, {}, { 0, 0, 0 }
    for i, node in ipairs(build and build.points or {}) do
        want[node] = (want[node] or 0) + 1
        levels[node] = levels[node] or {}
        levels[node][#levels[node] + 1] = 9 + i
        spent[tree.nodes[node][3]] = spent[tree.nodes[node][3]] + 1
    end
    local mine = class == YR.TalentClassID() and YR.TalentRanksNow() or nil
    for t = 1, 3 do
        builds.tabs[t]:SetText(("%s  |cff%s%d|r"):format(tree.tabs[t], Hex(S.C.muted), spent[t]))
        builds.tabs[t]:SetTextColor(unpack(spent[t] > 0 and S.C.text or S.C.muted))
    end
    for node, n in pairs(tree.nodes) do
        local b = builds.cells[n[3] .. ":" .. n[4] .. ":" .. n[5]]
        if b then
            local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(n[1])
            b.icon:SetTexture(tex or 134400)
            local got, have = want[node] or 0, mine and mine[node] or 0
            b.icon:SetDesaturated(got == 0 and have == 0)
            b.icon:SetAlpha((got == 0 and have == 0) and 0.4 or 1)
            b.rank:SetText(have > 0 and (have .. "/" .. n[2]) or got > 0 and (got .. "/" .. n[2]) or "")
            b.rank:SetTextColor(unpack(have > 0 and S.C.text or S.C.sub))
            b.edge:Color(have > 0 and S.C.boxOn or got > 0 and S.C.boxLine or S.C.line)
            b.spell, b.levels, b.max = n[1], levels[node], n[2]
            b.node, b.got = node, got
            b.mine = mine and mine[node]
            b:Show()
        end
    end
    -- the order: runs of points in one talent, as levels; the next one to take lit (your own class)
    local runs, run, count = {}, nil, {}
    for i, node in ipairs(build and build.points or {}) do
        count[node] = (count[node] or 0) + 1
        if run and run.node == node and run.to == 8 + i then
            run.to, run.rank = 9 + i, count[node]
        else
            run = { node = node, from = 9 + i, to = 9 + i, rank = count[node] }
            runs[#runs + 1] = run
        end
    end
    local w = builds.cw
    local lit = false
    builds.lit = nil
    for i, ru in ipairs(runs) do
        local r = builds.rows[i] or OrderRow(builds.area.content, w)
        builds.rows[i] = r
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ORDER_ROW)
        r:Show()
        local have = mine and (mine[ru.node] or 0)
        local nextOne = have and not lit and have < ru.rank
        if nextOne then lit, builds.lit = true, i end
        local name = YR.TalentNodeName(class, ru.node)
        r.lvl:SetText(ru.from == ru.to and tostring(ru.from) or (ru.from .. "-" .. ru.to))
        r.name:SetText(name .. ((nextOne and have > 0) and ("  (%d of %d taken)"):format(have, ru.rank) or ""))
        r.name:SetTextColor(unpack(nextOne and S.C.text or S.C.sub))
        r.rank:SetText(("%d/%d"):format(ru.rank, tree.nodes[ru.node][2]))
        r.rank:SetTextColor(unpack(nextOne and S.C.text or S.C.muted))
        r.bg:SetColorTexture(unpack(nextOne and S.C.raised or { 0, 0, 0, 0 }))
    end
    builds.area.content:SetHeight(math.max(10, #runs * ORDER_ROW + 4))
    if builds.area.UpdateBar then builds.area:UpdateBar() end
end
--- For the tests: the Talents page as shown - { class, key, cells (talents drawn), rows (lines of the order), follow }.
function YR.BuildsShown()
    local cells, rows, byNode = 0, 0, {}
    for _, b in pairs(builds.cells) do if b:IsShown() then cells = cells + 1 byNode[b.node or 0] = b end end
    for _, r in ipairs(builds.rows) do if r:IsShown() then rows = rows + 1 end end
    return { class = builds.class, key = builds.key, cells = cells, rows = rows, follow = builds.follow, lit = builds.lit,
        own = builds.own, byNode = byNode, pick = builds.Pick, clear = builds.clear, copy = builds.copy, notice = builds.notice }
end

end

-- ---------------------------------------------------------------------------
-- A tab that is switched off: what it is, and its switch. Nothing else of the tab is shown.
--   o: icon, title, text, get(), set(on), state() (the line under the title), reload() (whether to
--   offer a reload now)
-- ---------------------------------------------------------------------------
local function OffCard(page, o)
    local f = CreateFrame("Frame", nil, page)
    f:SetSize(600, 250)
    f:SetPoint("CENTER", 0, 30)
    S.Rounded(f, "BACKGROUND", "round"):SetVertexColor(unpack(S.C.card))
    S.Rounded(f, "BORDER", "roundline"):SetVertexColor(unpack(S.C.lineHi))
    local icon = S.Icon(f, o.icon, 40)
    icon:SetPoint("TOPLEFT", 24, -24)
    local title = S.Text(f, 18)
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -1)
    title:SetText(o.title)
    local state = S.Text(f, 12, S.C.muted)
    state:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    local sw = S.Switch(f, o.get, function(on) o.set(on) YR:RefreshWindow() end)
    sw:SetPoint("TOPRIGHT", -24, -32)
    local body = S.Text(f, 13, S.C.sub)
    body:SetPoint("TOPLEFT", 24, -86)
    body:SetPoint("RIGHT", -24, 0)
    body:SetWordWrap(true)
    body:SetJustifyV("TOP")
    body:SetSpacing(3)
    body:SetText(o.text)
    local reload = S.Button(f, "Reload UI", function() ReloadUI() end, "primary", 110)
    reload:SetPoint("BOTTOMRIGHT", -24, 20)
    function f:Refresh()
        sw:Refresh()
        state:SetText(o.state())
        reload:SetShown(o.reload ~= nil and o.reload() and true or false)
    end
    return f
end

-- Character setup: its own tab. On: the page. Off (or its addon not there): only the switch.
local SETUP_PAGE = { icon = 134166, label = "Character setup",
    scope = function() return "Bars: every " .. (CLASS_NAME[ViewClass()] or "character") .. "'s own. Interface: every character's" end,
    desc = "Profiles for your action bars, and your bars, macros and interface on every character." }
local setupTab = {}
local function BuildSetupPage(page)
    setupTab.head = PageHead(page)
    setupTab.inner = CreateFrame("Frame", nil, page)
    setupTab.inner:SetPoint("TOPLEFT", 0, -TITLE_H)
    setupTab.inner:SetPoint("BOTTOMRIGHT")
    setupTab.off = OffCard(page, { icon = 134166, title = "Character setup",
        text = "Profiles for your action bars. Plan every button ahead, including spells you haven't learned, and"
            .. " apply your bars, macros, key bindings, chat windows and Edit Mode layout to a new character in"
            .. " one click. Can be undone.\n\nWhile off, none of it is loaded and nothing is ever placed on your"
            .. " bars.",
        get = function() return YR.SetupOn() end, set = YR.SetSetupOn,
        state = function()
            if YR.SetupOn() and not YR.SetupLoaded() then return "On, but the Headstart_Setup addon is missing or disabled" end
            return YR.SetupOn() and "On" or "Off"
        end })
end

local function RefreshSetupPage()
    win.subtitle:SetText("")
    local on = YR.SetupOn() and YR.SetupLoaded()
    if on and not setupTab.built then
        setupTab.built = true
        BuildSetup(setupTab.inner)
    end
    setupTab.head(SETUP_PAGE)
    setupTab.inner:SetShown(on)
    if setup.nav then setup.nav:SetShown(on) end
    setupTab.off:SetShown(not on)
    setupTab.off:Refresh()
    if on then
        -- this character's bars and macros kept for good, the first time Character setup is looked at here
        if YR.Setup and YR.Setup.KeepFirst then YR.Setup.KeepFirst() end
        RefreshSetup()
    end
end

-- ---------------------------------------------------------------------------
-- The window: three tabs at the top - QoL, Interface, Character setup - each with its own menu down the left
-- ---------------------------------------------------------------------------
-- tab: which top tab a page is under ("settings" is QoL's and Interface's, as the page showing on it is: TabOf).
local PAGES = {
    { key = "settings", tab = "qol", build = BuildSettings, refresh = RefreshSettings },
    { key = "setup", tab = "setup", build = BuildSetupPage, refresh = RefreshSetupPage },
}
local PAGE_TAB, PAGE_BY = {}, {}
for _, p in ipairs(PAGES) do PAGE_TAB[p.key], PAGE_BY[p.key] = p.tab, p end
local function TabOf(key)
    if key == "settings" then return CategoryTab(settings.tab) end
    return PAGE_TAB[key]
end
function YR.WindowTab() return TabOf(current) end      -- for the tests
function YR.WindowPage() return current end
--- Whether the window is up on this page (Character setup, or a QoL or Interface page by its key).
function YR.WindowShowing(key)
    return (win and win:IsShown() and (current == key or (current == "settings" and settings.tab == key))) and true or false
end

local function Show(key)
    if key == "character" then key = "setup" end        -- its name while it was a QoL page
    if not PAGE_TAB[key] then           -- a QoL page by its own name ("instances", "camps", ...)
        ShowTab(key, true)
        key = "settings"
    end
    current = key
    local tab = TabOf(key)
    S.CloseMenu()
    ui.sideQ:SetShown(tab == "qol" or tab == "interface")
    ui.sideS:SetShown(tab == "setup")
    for name, b in pairs(ui.topTabs) do b:Select(name == tab) end
    for _, q in ipairs(PAGES) do
        -- a page is made the first time it is shown (QoL with the window)
        if q.key == key and not q.built then
            q.built = true
            q.build(pages[q.key])
        end
        pages[q.key]:SetShown(q.key == key)
    end
    YR:RefreshWindow()
end

-- Open QoL on one of its pages ("camps", "reminders", ...), or Character setup ("setup", "character").
function YR:ShowSettingsTab(key)
    settings.viewClass = nil          -- this character's class
    if key == "setup" or key == "character" then YR:ToggleWindow(key) return end
    YR:ToggleWindow(CATEGORY_ALIAS[key] or key or "settings")
end

-- The tabs: one switch in the middle of the title bar, the part that's showing filled in. Each part has its icon
-- and name; another lights up under the mouse.
local SEG_W, SEG_H = 128, 28
-- A tab: its icon and name, and under the one you are on a line of the accent (it was the whole tab filled with it:
-- the owner, 2026-10-21, "too much orange"; the icons stay: "I don't like that you removed the icons").
local function Segment(parent, label, icon)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SEG_W, SEG_H)
    b.text = S.Text(b, 14, S.C.sub)
    b.text:SetPoint("CENTER", 11, 0)
    b.text:SetText(label)
    b.icon = S.Icon(b, icon, 16)
    b.icon:SetPoint("RIGHT", b.text, "LEFT", -7, 0)
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetHeight(2)
    b.line:SetPoint("TOPLEFT", b.icon, "BOTTOMLEFT", 0, -6)
    b.line:SetPoint("TOPRIGHT", b.text, "BOTTOMRIGHT", 2, -6)
    S.Set(b.line, S.C.accent)
    local function Paint(self, over)
        local on = self.selected
        self.line:SetShown(on and true or false)
        self.text:SetTextColor(unpack((on or over) and S.C.text or S.C.sub))
        self.icon:SetDesaturated(not on)
        self.icon:SetAlpha((on or over) and 1 or 0.7)
    end
    function b:Select(on)
        self.selected = on
        Paint(self, false)
    end
    b:SetScript("OnEnter", function(self) Paint(self, true) end)
    b:SetScript("OnLeave", function(self) Paint(self, false) end)
    b:Select(false)
    return b
end

-- All three in their track, centred in the title bar (head). Returns { qol = , interface = , setup = }.
local function TopTabs(head, onQoL, onSetup, onInterface)
    local track = CreateFrame("Frame", nil, head)
    track:SetSize(SEG_W * 3 + 6, SEG_H + 6)
    track:SetPoint("CENTER", head, "CENTER", 0, 0)
    track:SetFrameLevel(head:GetFrameLevel() + 2)      -- over the bar you drag the window by
    local qol = Segment(track, "QoL", "Interface\\Icons\\Trade_Engineering")
    qol:SetPoint("LEFT", 3, 0)
    qol:SetScript("OnClick", onQoL)
    local interface = Segment(track, "Interface", 134063)
    interface:SetPoint("LEFT", qol, "RIGHT", 0, 0)
    interface:SetScript("OnClick", onInterface)
    local setupSeg = Segment(track, "Character setup", 134166)
    setupSeg:SetPoint("RIGHT", -3, 0)
    setupSeg:SetScript("OnClick", onSetup)
    return { qol = qol, interface = interface, setup = setupSeg }, track
end

local function Build()
    win = S.Window("HeadstartWindow", W, H, "Headstart")
    -- The tabs in the middle of the title bar; what a page says about itself (win.subtitle) stays
    -- after the title, cut short where the tabs begin.
    local track
    local function Tab(go) return function() if settings.ClearSearch then settings.ClearSearch() end go() end end
    ui.topTabs, track = TopTabs(win.title:GetParent(),
        Tab(function() Show(settings.lastOn and settings.lastOn.qol or "home") end), Tab(function() Show("setup") end),
        Tab(function() Show(settings.lastOn and settings.lastOn.interface or "xpbar") end))
    win.subtitle:SetPoint("RIGHT", track, "LEFT", -16, 0)
    tourAt.setup, tourAt.interface = ui.topTabs.setup, ui.topTabs.interface
    win.subtitle:SetJustifyH("LEFT")
    win.subtitle:SetWordWrap(false)
    -- One menu down the left per tab: QoL's and Interface's (one: BuildSettings fills it with the tab's pages),
    -- Character setup's.
    local function Side(width, color)
        local f = CreateFrame("Frame", nil, win)
        f:SetPoint("TOPLEFT", 1, -HEAD)
        f:SetPoint("BOTTOMLEFT", 1, 1)
        f:SetWidth(width)
        S.Fill(f, color)
        local rule = f:CreateTexture(nil, "BORDER")
        rule:SetPoint("TOPRIGHT") rule:SetPoint("BOTTOMRIGHT") S.Hair(rule, "v")
        S.Set(rule, S.C.line)
        f:Hide()
        return f
    end
    ui.sideQ, ui.sideS = Side(NAV_W, S.C.side), Side(NAV_W, S.C.side)
    -- Character setup's side: its switch, and what the tab is
    local setupRow = MasterRow(ui.sideS, NAV_W, "Character setup", function() return YR.SetupOn() end, YR.SetSetupOn,
        "On: the bar planner, and a main's bars, macros and interface on a new character. Off: none of it is"
        .. " loaded, and nothing is ever placed on your bars for you. For the whole account")
    setupRow:SetPoint("TOPLEFT", 12, -12)
    -- (Whose each thing is - bars each class's, the interface everyone's - stood under the menu here as three entries
    -- with icons, which read as more settings (the owner, 2026-10-20: "a bit confusing that all of these are settings").
    -- It is said in the page's own corner now, where every page says whose its settings are: SETUP_PAGE's scope.)
    pages = {}
    for _, p in ipairs(PAGES) do
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", NAV_W, -HEAD)
        page:SetPoint("BOTTOMRIGHT")
        pages[p.key] = page
        -- QoL (its menu) with the window; Character setup the first time it is shown
        if p.key == "settings" then
            p.built = true
            p.build(page)
        end
    end
    local version = S.Text(win, 11, S.C.muted)
    version:SetPoint("RIGHT", win.close, "LEFT", -12, 0)
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("Headstart", "Version")
    version:SetText(meta and ("v" .. meta) or "")
end

function YR:RefreshWindow()
    if not (win and win:IsShown()) then return end
    for _, sw in ipairs(ui.masters or {}) do sw:Refresh() end
    for _, p in ipairs(PAGES) do
        if p.key == current then p.refresh() end
    end
end

-- /hs: Settings, or closes the window when Settings is already open.
function YR:ToggleSettings()
    if win and win:IsShown() and current == "settings" then win:Hide() return end
    YR:ToggleWindow("settings")
end

function YR:ToggleWindow(page)
    if not win then Build() end
    if win:IsShown() and not page then win:Hide() return end
    win:Show()
    -- first open: QoL
    Show(page or current or "settings")
end

YR.windowLoaded = true          -- the window's functions above have taken the place of Core.lua's stand-ins

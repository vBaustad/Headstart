-- Gear for sims: what you wear, and the gear in your bags and bank, as one text to paste into WoWSims or a BiS page
-- (the owner, 2026-12-09: "hente ut alle items fra bag, character og bank osv.. og enchants og alt det der").
-- /headstart sim, or "Gear for sims" in the minimap button's menu.
--   The text is JSON in the shape WoWSims' addon import reads (ui/features/import-export/importers/addon.ts in
--   wowsims/forever): flavor "forever", class, race, level, professions, and gear = { items = { 17 slots, head to
--   ranged, null for an empty one } }, each item { id, enchant, random_suffix }. A race or profession it doesn't know
--   makes that import fail, so a race not on its list and a secondary profession are left out.
--   Forever gives a random suffix as a link's bonus ID ("of the Bandit" is bonus list 12751), with the link's suffix
--   field empty, and WoWSims' item data names suffixes by that bonus list (tools/database/tables.go,
--   ChildItemBonusListID). So an item with one bonus ID has it as its random_suffix; one with more has them all in
--   "bonus" and no random_suffix.
--   What WoWSims' import passes over and a BiS page reads: spec and trees (talent points in each tab), bags, bank and
--   accountBank (gear only: an item you can wear, green or better, of an item level above yours less 15), and bankSeen.
--   The bank: the game shows what is in it only while it is open. So with this window open, opening the bank reads
--   it, and what was read is kept for this character (YippSetupCharDB.simBank = { seen, items, account }) for the
--   next text. Nothing listens for the bank while the window is shut.
--   Part of Headstart_Options (load on demand): none of it is in memory until it is asked for.
local YR = _G.HeadstartNS

-- WoWSims' order of the slots: head, neck, shoulder, back, chest, wrist, hands, waist, legs, feet, two rings, two
-- trinkets, main hand, off hand, ranged
local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local NOT_GEAR = { [""] = true, INVTYPE_NON_EQUIP_IGNORE = true, INVTYPE_BODY = true, INVTYPE_TABARD = true,
    INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true, INVTYPE_PROFESSION_TOOL = true,
    INVTYPE_PROFESSION_GEAR = true }
local PROFESSIONS = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism",
    [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting", [393] = "Skinning" }
local RACES = { Human = "Human", Dwarf = "Dwarf", NightElf = "Night Elf", Gnome = "Gnome", Orc = "Orc",
    Scourge = "Undead", Undead = "Undead", Tauren = "Tauren", Troll = "Troll", BloodElf = "Blood Elf" }
local GREEN, BELOW = 2, 15

local function Index(name, fallback)
    local e = Enum and Enum.BagIndex
    return e and e[name] or fallback
end

-- One item of a link, as WoWSims reads it: { id, enchant, random_suffix } (or bonus), or nil. The fields after
-- "item:": 1 item, 2 enchant, 3-6 gems, 7 suffix, ..., 13 how many bonus IDs, then those (as Alts.lua's Worn reads).
local function Item(link)
    local s = type(link) == "string" and link:match("item:([%-%d:]+)")
    if not s then return nil end
    local f, n = {}, 0
    for v in (s .. ":"):gmatch("([^:]*):") do n = n + 1 f[n] = v end
    local id = tonumber(f[1])
    if not id then return nil end
    local it = { id = id }
    local enchant = tonumber(f[2])
    if enchant and enchant > 0 then it.enchant = enchant end
    local bonus = {}
    for i = 14, 13 + math.min(tonumber(f[13]) or 0, n - 13) do
        local b = tonumber(f[i])
        if b then bonus[#bonus + 1] = b end
    end
    local suffix = tonumber(f[7])
    if #bonus == 1 then
        it.random_suffix = bonus[1]
    elseif #bonus > 1 then
        table.sort(bonus)
        it.bonus = bonus
    elseif suffix and suffix ~= 0 then
        it.random_suffix = suffix
    end
    return it
end

-- Whether an item in a bag is gear worth a look: something you can wear (not a shirt, tabard, bag or ammo), green or
-- better, and not far below your level. What the game can't say yet (an item it hasn't loaded) is kept.
local function Gear(link, quality, level)
    local _, _, _, equip = C_Item.GetItemInfoInstant(link)
    if not equip or NOT_GEAR[equip] then return false end
    local _, _, q, ilvl = C_Item.GetItemInfo(link)
    q = quality or q
    if type(q) == "number" and q < GREEN then return false end
    if type(ilvl) == "number" and ilvl <= level - BELOW then return false end
    return true
end

local function ReadBags(first, last, level)
    local out = {}
    for bag = first, last do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link then
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if Gear(link, info and info.quality, level) then
                    local it = Item(link)
                    if it then out[#out + 1] = it end
                end
            end
        end
    end
    return out
end

local function Store()
    local c = YippSetupCharDB
    if type(c) ~= "table" then c = {} YippSetupCharDB = c end
    return c
end

--- The bank, read now (it must be open): this character's tabs and the account's, kept for the next text.
function YR.SimExportNoteBank()
    local level = UnitLevel("player") or 60
    Store().simBank = {
        seen = time(),
        items = ReadBags(Index("CharacterBankTab_1", 6), Index("CharacterBankTab_9", 14), level),
        account = ReadBags(Index("AccountBankTab_1", 15), Index("AccountBankTab_8", 22), level),
    }
end

-- Points in each of the class's three talent tabs, from Headstart's own copy of the trees (Talents.lua), or nil.
local function Trees()
    local ranks = YR.TalentRanksNow and YR.TalentRanksNow()
    local tree = ranks and type(YR.TalentTrees) == "table" and YR.TalentTrees[YR.TalentClassID()]
    if not tree then return nil end
    local sum = { 0, 0, 0 }
    for node, n in pairs(ranks) do
        local t = tree.nodes[node] and tree.nodes[node][3]
        if sum[t] then sum[t] = sum[t] + n end
    end
    local best = 1
    for t = 2, 3 do if sum[t] > sum[best] then best = t end end
    return sum, sum[best] > 0 and tree.tabs[best] or nil
end

local function Professions()
    local out = {}
    if not GetProfessions then return out end
    local one, two = GetProfessions()
    for _, index in ipairs({ one or 0, two or 0 }) do
        if index > 0 then
            local _, _, rank, _, _, _, line = GetProfessionInfo(index)
            if PROFESSIONS[line] then out[#out + 1] = { name = PROFESSIONS[line], level = rank } end
        end
    end
    return out
end

--- Everything the text holds, as a table (the text is this, written as JSON).
function YR.SimExportData()
    local _, class = UnitClass("player")
    local _, race = UnitRace("player")
    local level = UnitLevel("player") or 60
    local meta = C_AddOns and C_AddOns.GetAddOnMetadata
    local version = meta and meta("Headstart", "Version")
    local d = { version = "Headstart " .. tostring(version or ""), flavor = "forever", name = UnitName("player"),
        class = type(class) == "string" and class:lower() or nil, level = level }
    if race == "Skyborne" then
        local faction = UnitFactionGroup("player")
        d.race = faction == "Horde" and "Windshaper Skyborne" or faction == "Alliance" and "High Order Skyborne" or nil
    else
        d.race = RACES[race]
    end
    local trees, spec = Trees()
    d.trees, d.spec = trees, spec and spec:lower() or nil
    d.professions = Professions()
    local gear = {}
    for i, slot in ipairs(SLOTS) do gear[i] = Item(GetInventoryItemLink("player", slot)) or false end
    d.gear = { items = gear }
    d.bags = { items = ReadBags(0, Index("ReagentBag", 5), level) }
    local bank = Store().simBank
    if type(bank) == "table" and type(bank.items) == "table" then
        d.bank = { items = bank.items }
        d.accountBank = { items = type(bank.account) == "table" and bank.account or {} }
        d.bankSeen = bank.seen
    end
    return d
end

-- JSON, as much of it as the text needs: strings, numbers, true, false as null (an empty slot), arrays (a table with
-- [1]; an empty table is an empty array) and objects with their keys in a fixed order.
local ORDER = { "version", "flavor", "name", "race", "class", "level", "spec", "trees", "professions", "gear", "bags",
    "bank", "accountBank", "bankSeen", "items", "id", "enchant", "random_suffix", "bonus" }
local RANK = {}
for i, k in ipairs(ORDER) do RANK[k] = i end
local function Str(s)
    s = tostring(s):gsub("[%c]", ""):gsub("[\\\"]", function(c) return "\\" .. c end)
    return '"' .. s .. '"'
end
local function Json(v)
    local kind = type(v)
    if kind == "string" then return Str(v) end
    if kind == "number" then return v == math.floor(v) and ("%d"):format(v) or ("%.4f"):format(v) end
    if kind ~= "table" then return v == true and "true" or "null" end
    local out = {}
    if v[1] ~= nil or next(v) == nil then
        for i = 1, #v do out[i] = Json(v[i]) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return (RANK[a] or 99) < (RANK[b] or 99) or (RANK[a] == RANK[b] and a < b) end)
    for _, k in ipairs(keys) do out[#out + 1] = Str(k) .. ":" .. Json(v[k]) end
    return "{" .. table.concat(out, ",") .. "}"
end

--- The text: the JSON of SimExportData.
function YR.SimExportText()
    return Json(YR.SimExportData())
end

-- ---------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------
local win
local W, H = 620, 400

local function BankOpen()
    local pim, kind = C_PlayerInteractionManager, Enum and Enum.PlayerInteractionType
    if not (pim and pim.IsInteractingWithNpcOfType and kind and kind.Banker) then return false end
    local ok, yes = pcall(pim.IsInteractingWithNpcOfType, kind.Banker)
    return ok and yes == true
end

local function When(t)
    if type(t) ~= "number" then return nil end
    if date("%Y%m%d", t) == date("%Y%m%d", time()) then return "today at " .. date("%H:%M", t) end
    return date("%d %b", t)
end

local function Fill()
    local d = YR.SimExportData()
    win.text = Json(d)
    win.box:SetText(win.text)
    win.box:SetFocus()
    win.box:HighlightText()
    local worn = 0
    for _, it in ipairs(d.gear.items) do if it then worn = worn + 1 end end
    local bank = d.bank and (#d.bank.items + #d.accountBank.items)
    win.count:SetText(("%d worn, %d in your bags, %s"):format(worn, #d.bags.items,
        bank and ("%d in your bank (seen %s)"):format(bank, When(d.bankSeen) or "before") or "bank not read yet"))
    win.bankNote:SetShown(not d.bank)
end

local function Build()
    if win then return end
    local S = YR.Style
    win = S.Window("HeadstartSimExportWindow", W, H, "Gear for sims")
    win.subtitle:SetText("for WoWSims and BiS lists")
    local intro = S.Text(win, 13, S.C.sub)
    intro:SetPoint("TOPLEFT", 22, -64)
    intro:SetWidth(W - 44)
    intro:SetJustifyH("LEFT")
    intro:SetWordWrap(true)
    intro:SetText("Your worn gear with its enchants, and the gear in your bags and bank, as one text. It is marked:"
        .. " press Ctrl+C to copy it, then paste it into WoWSims' addon import or a BiS list that reads it.")

    local area = S.ScrollArea(win, W - 40, 190)
    area:SetPoint("TOPLEFT", 20, -112)
    S.Fill(area, S.C.field)
    S.Border(area)
    local box = CreateFrame("EditBox", nil, area)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    box:SetFont(S.FONT, 11, "")
    box:SetTextColor(unpack(S.C.text))
    box:SetWidth(W - 56)
    box:SetTextInsets(8, 8, 8, 8)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    -- (it is there to be copied: anything typed into it is put back)
    box:SetScript("OnTextChanged", function(self, user)
        if user and win.text then self:SetText(win.text) self:HighlightText() end
    end)
    area:SetScrollChild(box)
    area:SetScript("OnMouseDown", function() box:SetFocus() end)
    win.box = box

    win.count = S.Text(win, 12, S.C.sub)
    win.count:SetPoint("TOPLEFT", 22, -312)
    win.count:SetWidth(W - 44)
    win.count:SetJustifyH("LEFT")
    win.bankNote = S.Text(win, 12, S.C.muted)
    win.bankNote:SetPoint("TOPLEFT", win.count, "BOTTOMLEFT", 0, -6)
    win.bankNote:SetWidth(W - 44)
    win.bankNote:SetJustifyH("LEFT")
    win.bankNote:SetWordWrap(true)
    win.bankNote:SetText("To add your bank, open it while this window is open. It is remembered for next time.")

    local again = S.Button(win, "Refresh", Fill, "primary", 100)
    again:SetPoint("BOTTOMLEFT", 20, 16)
    again.tip = "Read your gear, bags and bank again"

    -- the bank, while this window is open: read a moment after it opens (its tabs come in a little later)
    local ear = CreateFrame("Frame", nil, win)
    ear:SetScript("OnEvent", function()
        C_Timer.After(0.5, function()
            if win:IsShown() and BankOpen() then
                YR.SimExportNoteBank()
                Fill()
            end
        end)
    end)
    win:HookScript("OnShow", function() ear:RegisterEvent("BANKFRAME_OPENED") end)
    win:HookScript("OnHide", function() ear:UnregisterEvent("BANKFRAME_OPENED") end)
end

--- The window (/headstart sim; "Gear for sims" in the minimap button's menu), with the text made and marked.
function YR.SimExportShow()
    Build()
    win:Show()
    if BankOpen() then YR.SimExportNoteBank() end
    Fill()
    return true
end

-- Herb and ore tracking: Find Herbs and Find Minerals take turns on the minimap, for a character that knows both, so
-- herb and ore nodes both show as you travel (the owner, 2026-11-19, levelling a paladin with Herbalism and Mining).
-- The game lets only one of them be on: both are its "track resources" aura (aura 45, misc value 2 and 3; build 70888),
-- and the owner saw the one turn the other off.
--   Off until you turn it on: it casts spells for you (quiet defaults). Account option trackSwap; a character
--   without both professions does nothing with it.
--   Each switch is a cast, and the two spells are on the global cooldown (StartRecoveryTime 1500, recovery category
--   133; spellcooldowns, build 70888): 1.5 seconds in which no other spell of yours can go. So it switches only where
--   that can't stand in front of what you do:
--     - while you travel: moving, two looks a second apart. Gathering, mounting, fishing, crafting and any spell
--       with a cast time all need you standing still, so a switch is never in front of those;
--     - not in a fight, and not for 3 seconds after one, or after a spell of your own (you are busy);
--     - not while you cast or channel, nor while a global cooldown already runs (it would fail, with the game's
--       error and its sound);
--     - not with a living enemy targeted (you are about to pull it), and not stealthed (about to open);
--     - not dead, on a flight, in a dungeon, raid or battleground, resting in a town or inn (no nodes there), in a
--       vehicle, without full control of your character, with a spell waiting for its target, or with the loot
--       window open.
--   Every 10 seconds while you travel: long enough to see where the dots are before they change (5 was too quick
--   to see them: the owner, 2026-11-20), short enough that each kind shows at least once while a node is in reach
--   (it stays on the minimap for some 25 seconds mounted, 40 on foot), and the global cooldown it costs is on for
--   at most 15% of your travel time.
--   Turned off, tracking goes back to what it was when the switching began: what was on then is remembered for the
--   character (YippRouteDB.trackSwapHad) until it has been put back, so a reload or a logout in between loses
--   nothing, and turning it off on another character puts this one's back at its next login. Only what the
--   switching took away comes back; a tracking of yours that is still on is left as it is.
--   C_Minimap.SetTracking works from a timer, with no click (the owner's test, 2026-11-19). The entries are found by
--   spellID each time (Blizzard's own menu does the same: Blizzard_Minimap/Mainline/Minimap.lua); their order is
--   not fixed. 8387 and 8388 are the same two spells in another build (that menu's art table names both).
--   Free while off: nothing listens and nothing ticks. On, on a character without both: one event, to notice the
--   second one learned.
local _, YR = ...

local HERBS = { [2383] = true, [8387] = true }
local ORE = { [2580] = true, [8388] = true }
local EVERY = 10        -- seconds between switches, while you travel
local QUIET = 3         -- seconds after a fight or a spell of your own
local TRIES = 60        -- putting back: looked at once a second for a minute at most (then again at the next login)

local function KnowsBoth()
    return (IsPlayerSpell(2383) or IsPlayerSpell(8387)) and (IsPlayerSpell(2580) or IsPlayerSpell(8388)) and true or false
end

--- Whether Herb and ore tracking is on (the setting; a character without both professions does nothing with it).
function YR.TrackSwapOn() return YR.Option("trackSwap") end
-- Paused from the gold farm box (GoldFarm.lua) for this session: the setting stays on, the switching stops and what
-- you had comes back (as when it is turned off); a reload or a login carries on switching. Not saved on purpose: a
-- pause nobody can see (the box is shown only while gold farm is on) must not outlive the session.
local paused = false
local function Wanted() return YR.TrackSwapOn() and not paused and KnowsBoth() end
--- Whether this character can use it: knows both Find Herbs and Find Minerals.
function YR.TrackSwapKnowsBoth() return KnowsBoth() end
function YR.TrackSwapPaused() return paused end
--- Pause (true) or carry on (false) for this session, the setting left on.
function YR.TrackSwapPause(on)
    paused = on and true or false
    YR.SettingChanged()
end

-- What was on before the first switch, for this character: { spellID, ... } (empty: nothing), or nil.
local function Had()
    local all = YippRouteDB and YippRouteDB.trackSwapHad
    local mine = type(all) == "table" and all[YR.CharKey()]
    return type(mine) == "table" and mine or nil
end
local function SetHad(list)
    local all = YippRouteDB.trackSwapHad
    if list then
        if type(all) ~= "table" then all = {} YippRouteDB.trackSwapHad = all end
        all[YR.CharKey()] = list
    elseif type(all) == "table" then
        all[YR.CharKey()] = nil
        if next(all) == nil then YippRouteDB.trackSwapHad = nil end
    end
end

-- The minimap's tracking entries that are spells: { { index, spellID, active }, ... }.
local function Entries()
    local out = {}
    local n = C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetNumTrackingTypes() or 0
    for i = 1, n do
        local info = C_Minimap.GetTrackingInfo(i)
        if type(info) == "table" and type(info.spellID) == "number" then
            out[#out + 1] = { index = i, spellID = info.spellID, active = info.active == true }
        end
    end
    return out
end

-- A reason not to cast now, or nil. Asked for a switch and for putting back alike.
local quietUntil = 0
local function Busy(spellID)
    if InCombatLockdown() or UnitAffectingCombat("player") then return "fight" end
    if UnitIsDeadOrGhost("player") then return "dead" end
    if UnitOnTaxi("player") then return "flight" end
    if UnitCastingInfo("player") or UnitChannelInfo("player") then return "casting" end
    if SpellIsTargeting() then return "targeting" end
    if not HasFullControl() or UnitInVehicle("player") then return "control" end
    if GetTime() < quietUntil then return "quiet" end
    -- the global cooldown (isActive is never secret: SpellSharedDocumentation, SpellCooldownInfo)
    local cd = C_Spell.GetSpellCooldown(spellID)
    if type(cd) == "table" and cd.isActive == true then return "cooldown" end
    return nil
end

-- Where a switch is out of place even when nothing is being cast: a reason, or nil.
local function NotHere()
    if IsInInstance() then return "instance" end
    if IsResting() then return "resting" end
    if IsStealthed() then return "stealth" end
    local hostile = UnitCanAttack("player", "target")
    if issecretvalue and issecretvalue(hostile) then return "target" end          -- (can't be told: taken as an enemy)
    if hostile and not UnitIsDeadOrGhost("target") then return "target" end
    if (GetNumLootItems() or 0) > 0 then return "loot" end
    return nil
end

-- ---------------------------------------------------------------------------
-- Switching
-- ---------------------------------------------------------------------------
local lastSwitch, wasMoving = 0, false
local switching

local function Switch()
    local moving = IsPlayerMoving() and true or false
    local was = wasMoving
    wasMoving = moving
    if not (moving and was) then return "standing" end
    if GetTime() - lastSwitch < EVERY then return "soon" end
    local why = NotHere()
    if why then return why end
    local list, herbs, ore = Entries(), nil, nil
    for _, e in ipairs(list) do
        if HERBS[e.spellID] then herbs = herbs or e elseif ORE[e.spellID] then ore = ore or e end
    end
    if not herbs or not ore then return "entries" end                   -- (not read in yet, after a login)
    -- the other one; with neither on, herbs first
    local to = herbs.active and ore or herbs
    why = Busy(to.spellID)
    if why then return why end
    if not Had() then
        -- what you had, before the first switch changes it
        local had = {}
        for _, e in ipairs(list) do if e.active then had[#had + 1] = e.spellID end end
        SetHad(had)
    end
    C_Minimap.SetTracking(to.index, true)
    lastSwitch = GetTime()
    return "switched"
end
--- For the tests: one look, as the ticker takes it. Returns what it did, or why not.
YR.TrackSwapLook = Switch

-- what you do: a spell of your own, a fight ending
local function OnEvent(_, event, unit, _, spellID)
    if event == "SPELLS_CHANGED" then
        if not KnowsBoth() then YR.SettingChanged() end                 -- one of the two forgotten: off
    elseif event == "PLAYER_REGEN_ENABLED" then
        quietUntil = GetTime() + QUIET
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and unit == "player" then
        if not (HERBS[spellID] or ORE[spellID]) then quietUntil = GetTime() + QUIET end
    end
end

switching = YR.Part(Wanted, { "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED", { "UNIT_SPELLCAST_SUCCEEDED", "player" } }, OnEvent, {
    every = 1, tick = function() Switch() end,
    -- the first switch no sooner than EVERY seconds from now (after a login, the minimap's entries must be read in)
    start = function() lastSwitch, wasMoving = GetTime(), false end,
})

-- On, but the character hasn't both: the second one learned is what turns it on.
YR.Part(function() return YR.TrackSwapOn() and not KnowsBoth() end, { "SPELLS_CHANGED" }, function()
    if KnowsBoth() then YR.SettingChanged() end
end)

-- ---------------------------------------------------------------------------
-- Putting back what you had, once the switching is off (here, or on another character since)
-- ---------------------------------------------------------------------------
local putting = false

local function PutBack()
    if putting then return end
    putting = true
    local tries, asked = 0, {}
    local function Pass()
        local had = Had()
        if switching.on or not had then putting = false return end      -- (on again: it carries on from here)
        tries = tries + 1
        local want = {}
        for _, id in ipairs(had) do want[id] = true end
        -- one thing at a time: a tracking you had that the switching turned off, on again (a cast); then one of the
        -- two you didn't have, off. Each spell is asked three times at most: one the game won't give is let be.
        local list, todo = Entries(), nil
        for _, e in ipairs(list) do
            if want[e.spellID] and not e.active and (asked[e.spellID] or 0) < 3 then todo = { e, true } break end
        end
        if not todo then
            for _, e in ipairs(list) do
                if (HERBS[e.spellID] or ORE[e.spellID]) and e.active and not want[e.spellID] and (asked[e.spellID] or 0) < 3 then
                    todo = { e, false }
                    break
                end
            end
        end
        if not todo then
            if #list == 0 and tries < TRIES then C_Timer.After(1, Pass) return end      -- (not read in yet)
            SetHad(nil)                                                 -- as you had it: done
            putting = false
            YR.SettingChanged()
            return
        end
        if Busy(todo[1].spellID) then
            if tries < TRIES then C_Timer.After(1, Pass) else putting = false end
            return
        end
        asked[todo[1].spellID] = (asked[todo[1].spellID] or 0) + 1
        C_Minimap.SetTracking(todo[1].index, todo[2])
        if tries < TRIES then C_Timer.After(1, Pass) else putting = false end
    end
    C_Timer.After(0, Pass)
end

-- wanted while something is left to put back and the switching is not on
YR.Part(function() return Had() ~= nil and not Wanted() end, nil, nil, { start = PutBack })

--- Herb and ore tracking on or off (the slash command and the key binding). say: answer in chat (the slash command);
--- else a line in the middle of the screen.
function YR.SetTrackSwap(on, say)
    YippRouteDB.trackSwap = on and true or false
    YR.SettingChanged()
    YR:RefreshWindow()
    local text = "Herb and ore tracking " .. (on and "on" or "off")
    if on and not KnowsBoth() then text = text .. ": this character needs both Find Herbs and Find Minerals" end
    if say then
        YR.Print(text .. ".")
    elseif UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1, 0.82, 0.3)
    end
end

function Headstart_ToggleTrackSwap() YR.SetTrackSwap(not YR.TrackSwapOn()) end
BINDING_NAME_HEADSTART_TRACKSWAP = "Herb and ore tracking on/off"

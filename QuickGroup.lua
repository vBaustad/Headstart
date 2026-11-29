-- Quick group: get into a group for a kill and out again without typing. With 200 players on every
-- quest mob at launch, grouping up to share the tag is half the game.
--   * Key bindings to invite your target and to leave the group (Key Bindings, AddOns, Headstart), and
--     /headstart inv and /headstart leave. (A bar with Invite and Leave buttons was here until 2026-11-10:
--     the owner had it taken out.)
--   * Invite whoever whispers you "inv" (the word can be changed): guildies and friends, anyone, or nobody.
--   * Accept group invites: from guildies and friends, anyone, or nobody (the game asks as usual).
--     Hold Shift as the invite comes in to be asked anyway.
-- Account options (YippRouteDB, Settings, QoL): whisperInvite ("friends" default | "anyone" | "off"), whisperWord
-- ("inv"), acceptInvites ("friends" default | "anyone" | "off").
local ADDON, YR = ...

local function Choice(key, default)
    local v = YippRouteDB[key]
    if v == "anyone" or v == "friends" or v == "off" then return v end
    return default
end
-- Both are off until you choose who (they join and form groups for you), and off with quality of life.
function YR.WhisperInviteSet() return Choice("whisperInvite", "off") end
function YR.AcceptInvitesSet() return Choice("acceptInvites", "off") end
function YR.WhisperInvite() return YR.QoLOn() and YR.WhisperInviteSet() or "off" end
function YR.AcceptInvites() return YR.QoLOn() and YR.AcceptInvitesSet() or "off" end
function YR.WhisperWord()
    local w = YippRouteDB.whisperWord
    return (type(w) == "string" and w ~= "") and w:lower() or "inv"
end

--- Can we invite at all: solo, or leading a group with room in it.
local function CanInvite()
    if not IsInGroup() then return true end
    if not YR.Open(UnitIsGroupLeader("player")) and not YR.Open(UnitIsGroupAssistant("player")) then return false, "you're not the leader" end
    if not IsInRaid() and GetNumGroupMembers() >= 5 then return false, "the group is full" end
    return true
end

--- Invite your target: a player, not you, not already with you.
function YR.InviteTarget()
    if not UnitExists("target") then YR.Print("target someone to invite.") return end
    if not UnitIsPlayer("target") or YR.Open(UnitIsUnit("target", "player")) ~= false then YR.Print("that's not a player you can invite.") return end
    if YR.Open(UnitInParty("target")) or YR.Open(UnitInRaid("target")) then YR.Print("they're already in your group.") return end
    local ok, why = CanInvite()
    if not ok then YR.Print("can't invite: " .. why .. ".") return end
    local name = GetUnitName("target", true)
    if (issecretvalue and issecretvalue(name)) or not name then
        YR.Print("the game doesn't tell addons who that is here: invite them from their portrait.")
        return
    end
    C_PartyInfo.InviteUnit(name)
end

function YR.LeaveGroup()
    if not IsInGroup() then YR.Print("you're not in a group.") return end
    C_PartyInfo.LeaveParty()
end

-- ---------------------------------------------------------------------------
-- Whispers and invites
-- ---------------------------------------------------------------------------
--- A guildie or a friend (in-game or Battle.net), by unit, name or GUID. (It was the quest sharing's, PartyQuests.lua,
--- until that was taken out on 2026-11-18.)
local function Friendly(unit, name, guid)
    local ok, yes = pcall(function()
        if unit and UnitIsInMyGuild and UnitIsInMyGuild(unit) then return true end
        guid = guid or (unit and UnitGUID(unit))
        if guid and C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) then return true end
        if guid and C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID
            and C_BattleNet.GetGameAccountInfoByGUID(guid) then return true end
        if name and C_FriendList and C_FriendList.GetFriendInfo and C_FriendList.GetFriendInfo(Ambiguate(name, "none")) then
            return true
        end
        -- the guild roster by name, for a whisper (it gives only the name)
        if name and IsInGuild() then
            local short = Ambiguate(name, "none")       -- once, not for each of a few hundred guildies
            for i = 1, GetNumGuildMembers() do
                local full = GetGuildRosterInfo(i)
                if full and Ambiguate(full, "none") == short then return true end
            end
        end
        return false
    end)
    return ok and yes or false
end

local function Allowed(mode, unit, name, guid)
    if mode == "anyone" then return true end
    if mode == "friends" then return Friendly(unit, name, guid) end
    return false
end

local function OnWhisper(text, sender, guid)
    local mode = YR.WhisperInvite()
    if mode == "off" or type(text) ~= "string" then return end
    if strtrim(text):lower() ~= YR.WhisperWord() then return end
    if not Allowed(mode, nil, sender, guid) then return end
    if not CanInvite() then return end
    if UnitInParty(Ambiguate(sender, "none")) or UnitInRaid(Ambiguate(sender, "none")) then return end
    C_PartyInfo.InviteUnit(sender)
end

local function OnInvite(name, guid)
    local mode = YR.AcceptInvites()
    if mode == "off" or IsShiftKeyDown() or IsInGroup() then return end
    if not Allowed(mode, nil, name, guid) then return end
    AcceptGroup()
    -- Hide the game's question the way its own Accept button does: marked accepted first, because
    -- the popup declines the invite when it is hidden without that mark.
    local dialog = StaticPopup_FindVisible and StaticPopup_FindVisible("PARTY_INVITE")
    if dialog then
        dialog.inviteAccepted = 1
        StaticPopup_Hide("PARTY_INVITE")
    end
    -- (the game says you joined: ours said it twice - 2026-10-21)
end

-- Free while off (YR.Part, Core.lua). Two parts, each listening only while it has something to do:
-- whispers are read only while a whispered word invites; an invite is looked at only while invites are
-- accepted for you. The key bindings and the slash commands need neither.
local function WhisperOn() return YR.WhisperInvite() ~= "off" end
local function AcceptOn() return YR.AcceptInvites() ~= "off" end

local function OnWhisperEvent(_, _, a, b, ...)
    -- During chat lockdown whispers arrive as secret values, which can't be read: skip them.
    if issecretvalue and (issecretvalue(a) or issecretvalue(b)) then return end
    local guid = select(10, ...)          -- arg12: the sender's GUID
    pcall(OnWhisper, a, b, guid)
end
local function OnInviteEvent(_, _, a, _, ...)
    local guid = select(5, ...)           -- arg7: inviterGUID
    OnInvite(a, guid)
end

local started
function YR.StartQuickGroup()
    if started then return end
    started = true
    YR.Part(WhisperOn, { "CHAT_MSG_WHISPER" }, OnWhisperEvent)
    YR.Part(AcceptOn, { "PARTY_INVITE_REQUEST" }, OnInviteEvent)
end

-- Key bindings (Bindings.xml)
function Headstart_InviteTarget() YR.InviteTarget() end
function Headstart_LeaveGroup() YR.LeaveGroup() end
BINDING_HEADER_HEADSTART = "Headstart"
BINDING_NAME_HEADSTART_INVITE = "Invite target"
BINDING_NAME_HEADSTART_LEAVE = "Leave group"

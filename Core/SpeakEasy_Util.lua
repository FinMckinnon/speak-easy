-- Chat output, table helpers, the error guard, and client API wrappers.
local ADDON, L = ...

L.Util = {}
L.Compat = {}

-- Where the game's own low health warning starts: LowHealthFrame.lowHealthPercentStart.
L.Compat.LOW_HEALTH_WARNING_PERCENT = 35

local unpack = unpack or table.unpack

local COLOUR_INFO = "1E90FF"
local COLOUR_ERROR = "DC143C"

-- The same error is printed at most once in this many seconds.
local ERROR_REPEAT = 10

-- Emote indexes have gaps, so the scan runs past the last known one.
local MAX_EMOTE_SCAN = 1000

-- input: a message string and an optional tone of "error"
-- output: nothing
-- Prints a coloured SpeakEasy message to your own chat frame.
function L.Util.Print(message, tone)
    local colour = tone == "error" and COLOUR_ERROR or COLOUR_INFO
    DEFAULT_CHAT_FRAME:AddMessage("|cff" .. colour .. L.Text.CHAT_NAME .. ":|r " .. tostring(message))
end

-- input: any value
-- output: an independent copy of it, or the value itself when not a table
-- Copies a table and every table inside it.
function L.Util.DeepCopy(value)
    if type(value) ~= "table" then
        return value
    end

    local copy = {}
    for key, inner in pairs(value) do
        copy[key] = L.Util.DeepCopy(inner)
    end

    return copy
end

-- input: a string and a byte limit
-- output: the string cut to the limit without splitting a character
-- Shortens UTF-8 text, dropping a character the cut would leave half written.
function L.Util.Cut(text, limit)
    if #text <= limit then
        return text
    end

    local cut = text:sub(1, limit)
    local lead = cut:find("[\192-\255][\128-\191]*$")
    if lead then
        local first = cut:byte(lead)
        local size = first >= 240 and 4 or first >= 224 and 3 or 2
        if #cut - lead + 1 < size then
            cut = cut:sub(1, lead - 1)
        end
    end

    return cut
end

-- input: user text
-- output: the text with every lone | doubled
-- Shows text as typed, since a lone | starts an escape code. Edit boxes already
-- hand typed pipes back as ||, so a pair is left as it is rather than doubled again.
function L.Util.Escape(text)
    return (tostring(text or ""):gsub("||", "\1"):gsub("|", "||"):gsub("\1", "||"))
end

local lastErrors = {}

-- input: an error
-- output: the error as a string
-- Prints an error to chat, once per ERROR_REPEAT seconds for the same text.
local function Report(err)
    local message = tostring(err)
    local now = GetTime()

    if not lastErrors[message] or now - lastErrors[message] >= ERROR_REPEAT then
        lastErrors[message] = now
        L.Util.Print(L.Text.MSG_ERROR .. " " .. message, "error")
    end

    return message
end

-- input: a function
-- output: a function that runs it, printing any error to chat instead of raising it
-- Guards a client entry point so an error becomes one chat message.
function L.Util.Safe(fn)
    -- Every entry point the client calls (events, slash commands, clicks, key
    -- bindings, widget callbacks) goes through this, so a bad saved line or a
    -- changed client API costs one chat message rather than a Lua error.
    return function(...)
        local args, count = { ... }, select("#", ...)
        local ok, result = xpcall(function()
            return fn(unpack(args, 1, count))
        end, Report)

        if ok then
            return result
        end
    end
end

-- input: any value
-- output: true when the client hides it from addons
-- Checks whether a value is one the client keeps secret.
function L.Compat.IsSecret(value)
    -- Retail 12 hands addons some combat values (health, for one) as secret
    -- values: they can be shown on screen, but comparing or doing sums with them
    -- raises an error. Anything we calculate with is checked here first.
    return issecretvalue ~= nil and issecretvalue(value) == true
end

-- Trigger variables this client cannot support, when it keeps secret values.
-- Low health is still offered: it uses the game's own warning instead of the
-- hidden health. Feature checked rather than keyed on the game version, so a
-- patch that adds or lifts a restriction needs no new release.
local SECRET_CLIENT_LIMITS = { healthPercent = true }
local NO_LIMITS = {}

-- input: nothing
-- output: a set of event names and variable keys this client cannot support
-- Picks the limits that apply to this client.
function L.Compat.Unavailable()
    if issecretvalue ~= nil then
        return SECRET_CLIENT_LIMITS
    end

    return NO_LIMITS
end

-- input: nothing
-- output: true when the client hides health from addons
-- Any client with secret values is treated as hiding health, even out of
-- combat, because health can turn secret in combat. The editors use the same
-- check, so what they offer matches what the triggers can use.
function L.Compat.HealthHidden()
    return issecretvalue ~= nil
end

-- input: message text and a chat type
-- output: nothing
-- Sends a chat message through whichever API the client has.
function L.Compat.SendChat(text, channel)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    send(text, channel)
end

-- input: nothing
-- output: true when Say, Yell and Emote lines need a key press outdoors
-- Asks the client whether addons may send chat. Retail restricts it; Forever
-- and tournament realms allow it, so their trigger lines go out straight away.
function L.Compat.ChatNeedsKeyPress()
    local api = C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted
    if api then
        local ok, restricted = pcall(api)
        if ok and restricted ~= nil and not L.Compat.IsSecret(restricted) then
            return restricted and true or false
        end
    end

    -- Clients without the API are the ones with the old Say and Yell restriction.
    return true
end

-- input: an emote token such as "WAVE"
-- output: nothing
-- Performs a built in emote.
function L.Compat.DoEmote(token)
    local perform = DoEmote or (C_ChatInfo and C_ChatInfo.PerformEmote)
    perform(token)
end

-- input: typed text, or a shift-clicked spell or item link
-- output: the link's kind ("spell" or "item") and id, or nil for plain text,
--         and the name shown in it, or the trimmed text
-- Splits a link into its kind, id and shown name.
function L.Compat.ParseLink(text)
    text = strtrim(tostring(text or ""))
    local kind, id = text:match("|H(%a+):(%d+)")
    return kind, tonumber(id), text:match("|h%[(.-)%]|h") or text
end

-- input: an item id, link or name
-- output: the item's name, or nil when the client does not know it
function L.Compat.ItemName(item)
    if type(item) == "number" then
        local getName = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
        return getName and (getName(item))
    end

    local _, _, name = L.Compat.ParseLink(item)
    return name ~= "" and name or nil
end

-- input: a function given the name of each item you use
-- output: nothing
-- Watches item use from the action bar (and its macros), the bags and /use,
-- since the cast an item starts only names its spell. The hooks run after
-- the game's own code and change nothing it does.
function L.Compat.WatchItemUse(onUse)
    local function Report(item)
        local name = item and L.Compat.ItemName(item)
        if name then
            onUse(name)
        end
    end

    if UseAction and GetActionInfo then
        hooksecurefunc("UseAction", function(slot)
            local kind, id = GetActionInfo(slot)
            if kind == "item" then
                Report(id)
            elseif kind == "macro" and GetMacroItem then
                Report((GetMacroItem(id)))
            end
        end)
    end

    if C_Container and C_Container.UseContainerItem then
        hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
            Report(C_Container.GetContainerItemLink(bag, slot))
        end)
    elseif UseContainerItem and GetContainerItemLink then
        hooksecurefunc("UseContainerItem", function(bag, slot)
            Report(GetContainerItemLink(bag, slot))
        end)
    end

    if UseItemByName then
        hooksecurefunc("UseItemByName", function(item)
            Report(item)
        end)
    end
end

-- input: text typed or shift-clicked into a spell box: a spell or item link,
--        or a name
-- output: the spell name to watch for, the item's name when it came from an
--         item, and the spell's id when the client gives one
-- Using an item casts a spell (eating casts "Food"), so an item becomes the
-- spell it casts.
function L.Compat.SpellOrItem(text)
    -- A plain name is kept as typed unless it names an item the client knows.
    local kind, id, shown = L.Compat.ParseLink(text)

    local getItemSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if kind == "spell" then
        return L.Compat.SpellName(id) or shown, nil, id
    elseif kind == "item" or not kind then
        local spell, spellID
        if getItemSpell then
            local ok, first, second = pcall(getItemSpell, id or shown)
            if ok then
                spell, spellID = first, second
            end
        end

        if spell then
            return spell, shown, spellID
        end
    end

    return shown, nil
end

-- input: a spell or item name or id, or a shift-clicked spell or item link
-- output: its icon and its name, or nil when the client knows neither
-- Finds the icon for a spell or item.
function L.Compat.IconFor(text)
    -- Retail's icon list has ids but no names, so searching by name goes
    -- through spells and items instead.
    local kind, id, name = L.Compat.ParseLink(text)
    if name == "" then
        return nil
    end

    local spellTexture = (C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture
    local itemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

    -- input: an icon API, or nil when the client lacks it, and its argument
    -- output: the icon, or nil when the API is missing or fails
    -- Calls an icon API without letting it raise an error.
    local function Try(fn, value)
        if not fn then
            return nil
        end

        local ok, icon = pcall(fn, value)

        return ok and icon or nil
    end

    local icon
    if kind == "spell" then
        icon = Try(spellTexture, id)
    elseif kind == "item" then
        icon = Try(itemIcon, id)
    else
        icon = Try(spellTexture, name) or Try(itemIcon, name)
    end

    if icon then
        return icon, name
    end
end

-- Icon names, worked out from spells. The icon list has file ids but no
-- names, while every spell has a name and an icon, so reading the client's
-- spell list gives most icons a readable name to show and search. Built a few
-- milliseconds per frame, the first time the icon picker opens.
-- Icons no spell uses stay nameless; ship a listfile if that matters.
L.Compat.SPELL_SCAN_MAX = (WOW_PROJECT_ID and WOW_PROJECT_MAINLINE and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)
    and 1500000 or 600000
-- Milliseconds of each frame spent reading spell names: a little in the
-- background, more while someone waits on the icon picker.
local SCAN_BUDGET_MS = 4
local SCAN_BUDGET_WAITING_MS = 12
local NAMES_PER_ICON = 4

local iconNames = {}   -- icon -> "Name\nOther name", up to NAMES_PER_ICON

-- The search index, built once every name is read. All the icons' names in
-- lower case, sorted by name and joined into one string, with where each
-- icon's entry starts. A search is then one plain string.find over the string,
-- which runs in C, instead of a Lua loop and a sort on every key press.
local searchText
local searchStarts = {}  -- entry number -> where it starts in searchText
local searchIcons = {}   -- entry number -> its icon
local ENTRY_BREAK = "\1"
-- One letter matches nearly every icon, so searching starts at two.
local MIN_SEARCH = 2
local scanNext, scanFrame
local scanDone = false

-- input: nothing
-- output: nothing
-- Reads the next stretch of spell ids, stopping once its time is used up.
local function ScanStep()
    local stop = debugprofilestop() + (scanFrame.onProgress and SCAN_BUDGET_WAITING_MS or SCAN_BUDGET_MS)
    local getName = C_Spell and C_Spell.GetSpellName
    local getIcon = C_Spell and C_Spell.GetSpellTexture
    local max = L.Compat.SPELL_SCAN_MAX
    local id = scanNext

    while id <= max do
        local name, icon
        if getName then
            name = getName(id)
            if name then
                icon = getIcon(id)
            end
        else
            local _
            name, _, icon = GetSpellInfo(id)
        end

        if name and icon and name ~= "" and not L.Compat.IsSecret(name) then
            local names = iconNames[icon]
            if not names then
                iconNames[icon] = name
            elseif not ("\n" .. names .. "\n"):find("\n" .. name .. "\n", 1, true)
                and select(2, names:gsub("\n", "")) < NAMES_PER_ICON - 1 then
                iconNames[icon] = names .. "\n" .. name
            end
        end

        id = id + 1
        if id % 1000 == 0 and debugprofilestop() > stop then
            break
        end
    end

    scanNext = id
    if id > max then
        scanDone = true
        scanFrame:SetScript("OnUpdate", nil)
        L.Compat.BuildIconSearch()
    end

    if scanFrame.onProgress then
        scanFrame.onProgress(math.min(1, id / max), scanDone)
    end
end

-- input: nothing
-- output: nothing
-- Starts reading spell names in the background, once a session.
function L.Compat.StartReadingIconNames()
    if not scanFrame then
        scanFrame = CreateFrame("Frame")
        scanNext = 1
        scanFrame:SetScript("OnUpdate", L.Util.Safe(ScanStep))
    end
end

-- input: a function given progress from 0 to 1 and whether reading is done,
--        or nil to stop being told
-- output: nothing
-- Reads spell names faster while someone waits on them, reporting as it goes.
function L.Compat.ReadIconNames(onProgress)
    L.Compat.StartReadingIconNames()
    scanFrame.onProgress = onProgress
    -- Report at once, so a search typed straight away knows names are coming.
    if onProgress then
        onProgress(scanDone and 1 or math.min(1, scanNext / L.Compat.SPELL_SCAN_MAX), scanDone)
    end
end

-- input: nothing
-- output: nothing
-- Builds the search index from the names read so far, sorted by name.
function L.Compat.BuildIconSearch()
    -- Sorting once here, O(N log N), saves sorting the results of every search.
    local lower, icons = {}, {}
    for icon, names in pairs(iconNames) do
        lower[icon] = names:lower()
        icons[#icons + 1] = icon
    end
    table.sort(icons, function(a, b)
        return lower[a] < lower[b]
    end)

    local parts, starts, at = {}, {}, 1
    for index, icon in ipairs(icons) do
        starts[index] = at
        parts[index] = lower[icon]
        at = at + #lower[icon] + #ENTRY_BREAK
    end

    searchText = table.concat(parts, ENTRY_BREAK)
    searchStarts, searchIcons = starts, icons
end

-- input: text to look for
-- output: every named icon whose name holds the text, sorted by name
-- Scans the index once in C with a plain find, O(T) for T characters of
-- names. Hits come in order, so the entry they fall in only ever moves
-- forward: the whole search is O(T + N) with no sort, and each hit skips to
-- the next entry so no icon is listed twice.
function L.Compat.SearchIcons(text)
    local query, found = strtrim(text or ""):lower(), {}
    if not searchText or #query < MIN_SEARCH or query:find(ENTRY_BREAK, 1, true) then
        return found
    end

    local from, entry, count = 1, 1, #searchStarts
    while true do
        local at = searchText:find(query, from, true)
        if not at then
            break
        end

        while entry < count and searchStarts[entry + 1] <= at do
            entry = entry + 1
        end

        found[#found + 1] = searchIcons[entry]
        from = searchStarts[entry + 1] or (#searchText + 1)
    end

    return found
end

-- input: an icon, as a file id or a texture path
-- output: its readable name, and any other names it goes by, or a fallback
-- Names an icon for display.
function L.Compat.IconName(icon)
    local names = iconNames[icon]
    if names then
        local first, rest = names:match("^([^\n]*)\n?(.*)$")
        return first, rest ~= "" and rest:gsub("\n", ", ") or nil
    end

    if type(icon) == "string" then
        return (icon:match("([^\\]+)$") or icon)
    end

    return L.Text.ICON_UNNAMED
end

local iconList

-- input: nothing
-- output: every icon the macro editor offers, as file ids or texture paths
-- Read once from the client's own macro icon lists.
function L.Compat.MacroIcons()
    if iconList then
        return iconList
    end

    local found = {}
    if GetMacroIcons then
        GetMacroIcons(found)
    end

    if GetMacroItemIcons then
        GetMacroItemIcons(found)
    end

    iconList = {}
    for _, icon in ipairs(found) do
        if type(icon) == "string" and not icon:find("\\", 1, true) then
            icon = "Interface\\Icons\\" .. icon
        end

        iconList[#iconList + 1] = icon
    end

    return iconList
end

-- input: text
-- output: nothing
-- Opens the chat box holding the text so it can be copied, or prints it.
function L.Compat.OpenChat(text)
    local open = (ChatFrameUtil and ChatFrameUtil.OpenChat) or ChatFrame_OpenChat
    if open then
        open(text)
    else
        L.Util.Print(text)
    end
end

-- input: a spell id
-- output: the spell's name, or nil
-- Reads a spell name through whichever API the client has.
function L.Compat.SpellName(spellID)
    if L.Compat.IsSecret(spellID) then
        return nil
    end

    local name
    if C_Spell and C_Spell.GetSpellName then
        local ok, spell = pcall(C_Spell.GetSpellName, spellID)
        if ok then
            name = spell
        end
    end

    -- Some clients keep C_Spell but answer only through the old function.
    if not name and GetSpellInfo then
        local ok, spell = pcall(GetSpellInfo, spellID)
        if ok then
            name = spell
        end
    end

    if L.Compat.IsSecret(name) then
        return nil
    end

    return name
end

-- Spells that gathering professions cast, by profession. Every rank is listed:
-- some clients, such as WoW Forever, give no name for a spell the character has
-- not learned, so the name fallback only sees the rank you actually use.
local GATHER_SPELLS = {
    Herbalism = { 2366, 2368, 2369, 2371, 3570, 11993, 28695, 50300, 74519, 1272223 },
    Mining = { 2575, 2576, 2577, 2578, 2579, 3564, 10248, 29354, 195122, 423341, 471013,
        50310, 74517, 1264639, 1272073 },
    Skinning = { 8613, 8617, 8618, 10768, 32678, 50305, 74522 },
    Fishing = { 7620, 7731, 7732, 18248, 33095, 51294, 88868, 131476 },
}
local gatherByID, gatherByName = {}, {}
local gatherNamesReady = false
for profession, ids in pairs(GATHER_SPELLS) do
    for _, id in ipairs(ids) do
        gatherByID[id] = profession
    end
end

-- input: nothing
-- output: nothing
-- Fills the name table once the client knows every listed spell's name, and
-- tries again on a later cast if spell data was still loading.
local function FillGatherNames()
    gatherNamesReady = true
    for id, profession in pairs(gatherByID) do
        local spell = L.Compat.SpellName(id)
        if spell then
            gatherByName[spell] = profession
        else
            gatherNamesReady = false
        end
    end
end

-- input: a spell id and its name, when known
-- output: the gathering profession it belongs to, or nil
-- Tells whether a completed cast was a gather.
function L.Compat.GatherProfession(spellID, name)
    if spellID and gatherByID[spellID] then
        return gatherByID[spellID]
    end

    if not gatherNamesReady then
        FillGatherNames()
    end

    return name and gatherByName[name] or nil
end

-- input: nothing
-- output: your health as a whole percentage, or nil when unknown or secret
-- Reads your current health. On clients that keep it secret, {healthPercent}
-- is blank and low health triggers use the game's own warning instead.
function L.Compat.HealthPercent()
    local health, maximum = UnitHealth("player"), UnitHealthMax("player")
    if L.Compat.IsSecret(health) or L.Compat.IsSecret(maximum) then
        return nil
    end

    if not health or not maximum or maximum <= 0 then
        return nil
    end

    return math.floor(health / maximum * 100 + 0.5)
end

-- input: nothing
-- output: true when the game's own low health warning is showing
-- Clients that hide health still show Blizzard's warning at 35%, and addons
-- can read whether its frame is visible. That is the low health signal there.
function L.Compat.LowHealthWarning()
    local frame = _G.LowHealthFrame
    return frame ~= nil and frame.IsShown ~= nil and frame:IsShown() and true or false
end

-- input: nothing
-- output: your speed in yards per second while on your own feet, or nil
-- Reads how fast you are walking or running for step triggers. Riding,
-- flying, swimming, taxis and vehicles are not steps, so they read as nil.
function L.Compat.FootSpeed()
    if not GetUnitSpeed then
        return nil
    end

    local ok, speed = pcall(GetUnitSpeed, "player")
    if not ok or type(speed) ~= "number" or L.Compat.IsSecret(speed) then
        return nil
    end

    for _, check in ipairs({ IsMounted, IsFlying, IsSwimming, UnitOnTaxi, UnitInVehicle }) do
        local checked, result = pcall(check, "player")
        if checked and result and not L.Compat.IsSecret(result) then
            return nil
        end
    end

    return speed
end

-- input: a unit
-- output: its creature id, or nil when the client does not give one
-- Reads a target's creature id for the distance fallbacks.
function L.Compat.UnitCreatureID(unit)
    if not UnitCreatureID then
        return nil
    end

    local ok, id = pcall(UnitCreatureID, unit)
    if ok and id and not L.Compat.IsSecret(id) then
        return id
    end
end

-- input: a unit
-- output: its world position and map, or nil when the client hides it
-- Reads coordinates without letting a secret value raise an error.
function L.Compat.UnitPosition(unit)
    if not UnitPosition then
        return nil
    end

    local ok, x, y, _, map = pcall(UnitPosition, unit)
    if not ok or not x or not y then
        return nil
    end

    if L.Compat.IsSecret(x) or L.Compat.IsSecret(y) or L.Compat.IsSecret(map) then
        return nil
    end

    return x, y, map
end

-- input: a unit
-- output: its distance in yards, or nil when this client cannot measure it
-- Reads the exact distance for target triggers. Forever leaves an NPC
-- target unchecked, so two other clientside readings are tried after it.
function L.Compat.UnitDistance(unit)
    if UnitDistanceSquared then
        local ok, squared, checked = pcall(UnitDistanceSquared, unit)
        if ok and not L.Compat.IsSecret(checked) and checked == true
            and not L.Compat.IsSecret(squared) then
            return squared and math.sqrt(squared) or nil
        end
    end

    -- The closest creature with the target's id, in linear yards.
    local creatureID = L.Compat.UnitCreatureID(unit)
    if creatureID and ClosestUnitPosition then
        local ok, _, _, distance = pcall(ClosestUnitPosition, creatureID)
        if ok and distance and not L.Compat.IsSecret(distance) then
            return distance
        end
    end

    -- Last, subtract world positions when the client gives both.
    local x1, y1, map1 = L.Compat.UnitPosition("player")
    local x2, y2, map2 = L.Compat.UnitPosition(unit)
    if x1 and x2 and (map1 == nil or map2 == nil or map1 == map2) then
        local dx, dy = x2 - x1, y2 - y1
        if not L.Compat.IsSecret(dx) and not L.Compat.IsSecret(dy) then
            return math.sqrt(dx * dx + dy * dy)
        end
    end
end

-- input: a unit
-- output: its name, or nil when the client hides it
-- Reads a unit name without letting a secret value raise an error.
function L.Compat.UnitName(unit)
    if not UnitName then
        return nil
    end

    local ok, name = pcall(UnitName, unit)
    if ok and not L.Compat.IsSecret(name) then
        return name
    end
end

-- input: nothing
-- output: your class, such as "PALADIN", or nil when the client will not say
-- Reads the class whose premade scenes the Scenes tab offers.
function L.Compat.PlayerClass()
    if not UnitClass then
        return nil
    end

    -- The second value is the class token ("PALADIN"), which the packs use;
    -- the first is the name in the player's own language.
    local ok, _, class = pcall(UnitClass, "player")
    if ok and not L.Compat.IsSecret(class) then
        return class
    end
end

-- input: a unit
-- output: its classification, such as "elite" or "worldboss"
-- Reads a unit's rank, treating an unknown one as a normal NPC.
function L.Compat.UnitClassification(unit)
    if not UnitClassification then
        return "normal"
    end

    local ok, classification = pcall(UnitClassification, unit)
    if ok and classification and not L.Compat.IsSecret(classification) then
        return classification
    end

    return "normal"
end

-- input: a unit
-- output: its GUID, or nil when the client does not give one
-- Reads a target's identity so a new target starts a target trigger afresh.
function L.Compat.UnitGUID(unit)
    if not UnitGUID then
        return nil
    end

    local ok, guid = pcall(UnitGUID, unit)
    if ok and not L.Compat.IsSecret(guid) then
        return guid
    end
end

-- input: nothing
-- output: where your hearthstone is set, or nil when the client does not say
-- Reads the bind location for hearthstone triggers.
function L.Compat.BindLocation()
    if not GetBindLocation then
        return nil
    end

    local ok, location = pcall(GetBindLocation)
    if ok and not L.Compat.IsSecret(location) then
        return location
    end
end

local emoteNames, emoteOrder

-- input: nothing
-- output: a table of emote token to display name, and the tokens sorted by name
-- Builds the emote list once from the client's EMOTEn_TOKEN globals.
function L.Compat.Emotes()
    if emoteNames then
        return emoteNames, emoteOrder
    end

    emoteNames, emoteOrder = {}, {}
    for index = 1, MAX_EMOTE_SCAN do
        local token = _G["EMOTE" .. index .. "_TOKEN"]
        if type(token) == "string" and not emoteNames[token] then
            local command = _G["EMOTE" .. index .. "_CMD1"]
            local name = type(command) == "string" and command:gsub("^/", "") or token:lower()
            emoteNames[token] = name:gsub("^%l", string.upper)
            emoteOrder[#emoteOrder + 1] = token
        end
    end

    table.sort(emoteOrder, function(a, b)
        return emoteNames[a] < emoteNames[b]
    end)

    return emoteNames, emoteOrder
end

-- input: an emote token or nil
-- output: the emote's display name, or the "none" text
-- Names an emote, falling back to its token when this client lacks it.
function L.Compat.EmoteName(token)
    if not token then
        return L.Text.NONE
    end

    return L.Compat.Emotes()[token] or token
end

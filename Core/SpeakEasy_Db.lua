-- Saved variables: defaults, the starter pack, clean-up of stored data, and
-- every change to scenes, lines and triggers.
local ADDON, L = ...

L.Db = {}

L.Db.VERSION = 2
L.Db.MAX_LINE = 255
L.Db.MAX_NAME = 32
L.Db.DEFAULT_ICON = 134400
L.Db.WHEEL_SLOTS = 8
L.Db.MAX_WHEEL_PAGES = 10
-- Names of the keys that turn the wheel's pages while it is held.
L.Db.PAGE_KEYS = { "prev", "next", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" }
L.Db.MAX_TRIGGER_SPELLS = 50
-- A wheel slot holding an emote rather than a scene: "emote:DANCE".
L.Db.EMOTE_SLOT = "emote:"

L.Db.CHANNELS = { "SAY", "EMOTE", "YELL", "PARTY", "RAID", "INSTANCE_CHAT", "AUTO" }
L.Db.EVENTS = {
    "ENTER_COMBAT", "LEAVE_COMBAT", "LOW_HEALTH", "DEATH",
    "SPELL_CAST", "EAT_DRINK", "GATHER", "MOUNT",
    "REST_AREA", "TARGET_NPC", "ZONE_ENTER", "HEARTHSTONE_BOUND", "STEPS",
}
-- Bounds of a step trigger's count.
L.Db.MIN_STEPS = 100
L.Db.MAX_STEPS = 100000
-- What a target trigger can ask for: any NPC, elites and bosses, rares, or normals.
L.Db.RANKS = { "any", "elite", "rare", "normal" }
-- What a gathering trigger can ask for.
L.Db.PROFESSIONS = { "any", "Herbalism", "Mining", "Skinning", "Fishing" }

-- Words /speakeasy treats as commands, so no scene id may take them.
local RESERVED_IDS = { mute = true, speak = true, debug = true }

local SETTINGS_DEFAULT = {
    triggersMuted = false,
    speakOnAnyKey = true,
    wheelScale = 1,
    wheelRememberPage = true,
    primeTimeout = 8,
    globalTriggerGap = 10,
    targetFallback = "friend",
    minimapAngle = 225,
    -- Keys that turn the wheel's pages while it is held, by name: "1" to "10", "prev", "next".
    pageKeys = {},
    window = {},
    prompt = {},
}

-- input: a list of values
-- output: a table with each value as a key set to true
-- Turns a list into a set for quick membership checks.
local function SetOf(list)
    local set = {}
    for _, value in ipairs(list) do
        set[value] = true
    end

    return set
end

local VALID_CHANNEL = SetOf(L.Db.CHANNELS)
local VALID_EVENT = SetOf(L.Db.EVENTS)
local VALID_RANK = SetOf(L.Db.RANKS)
local VALID_PROFESSION = SetOf(L.Db.PROFESSIONS)
local VALID_PAGE_KEY = SetOf(L.Db.PAGE_KEYS)

-- input: nothing
-- output: the starter scenes and triggers
-- Builds the set a first install starts with.
local function Starter()
    -- input: a line's text and an optional emote token
    -- output: an enabled line
    -- Builds one starter line.
    local function Line(text, emote)
        return { text = text, emote = emote, enabled = true }
    end

    return {
        scenes = {
            { id = "greeting", name = "Greeting", icon = L.Db.DEFAULT_ICON, channel = "SAY", cooldown = 2, enabled = true, lines = {
                Line("Well met, {targetName}.", "WAVE"),
                Line("Good {timeOfDay}, {targetName}."),
                Line("Light keep you, friend."),
                Line("", "BOW"),
            } },
            { id = "farewell", name = "Farewell", icon = L.Db.DEFAULT_ICON, channel = "SAY", defaultEmote = "WAVE", cooldown = 2, enabled = true, lines = {
                Line("Safe travels, {targetName}."),
                Line("Until next time."),
                Line("May the road be kind to you."),
            } },
            { id = "combat", name = "Combat", icon = 132147, channel = "SAY", cooldown = 2, enabled = true, lines = {
                Line("For {zone}!", "CHARGE"),
                Line("Is that all you've got, {targetName}?"),
                Line("Not today.", "ROAR"),
                Line("Stand and fight!"),
            } },
            { id = "tavern", name = "Tavern", icon = L.Db.DEFAULT_ICON, channel = "SAY", cooldown = 2, enabled = true, lines = {
                Line("Another round for the table!", "CHEER"),
                Line("Any news from beyond {zone}?"),
                Line("Nothing like {subZone} on a quiet {timeOfDay}."),
            } },
        },
        triggers = {
            { event = "ENTER_COMBAT", options = { threshold = 30 }, sceneId = "combat", chance = 30, cooldown = 60, enabled = false },
        },
    }
end

-- input: a value and a byte limit
-- output: the value cut to the limit when it is a string, otherwise nil
-- Reads a stored string safely.
local function Text(value, limit)
    return type(value) == "string" and L.Util.Cut(value, limit) or nil
end

-- input: a value and a byte limit
-- output: the trimmed value, or nil when it is blank
-- Reads a stored name filter, where an empty box means "any".
local function Filter(value, limit)
    local text = Text(value, limit)
    if text then
        text = strtrim(text)
        if text ~= "" then
            return text
        end
    end
end

-- input: a value, bounds and a default
-- output: the value as a number inside the bounds, or the default
-- Reads a stored number safely and clamps it.
local function Number(value, low, high, default)
    value = tonumber(value)
    if not value then
        return default
    end

    return math.min(high, math.max(low, value))
end

-- input: a name or id and a table of ids already taken
-- output: a free id of lower case letters and digits
-- Derives a stable /speakeasy key from a name, adding a number when it is taken.
local function UniqueId(base, taken)
    local id = tostring(base):lower():gsub("[^%w]", "")
    if id == "" then
        id = "scene"
    end

    local candidate, number = id, 1
    while taken[candidate] or RESERVED_IDS[candidate] do
        number = number + 1
        candidate = id .. number
    end

    taken[candidate] = true

    return candidate
end

-- input: a stored line
-- output: a clean copy, or nil when it has neither text nor an emote
-- Rebuilds one line from stored data.
local function CleanLine(line)
    if type(line) ~= "table" then
        return nil
    end

    local text = Text(line.text, L.Db.MAX_LINE) or ""
    local emote = Text(line.emote, 32)
    if emote == "" then
        emote = nil
    end

    if strtrim(text) == "" and not emote then
        return nil
    end

    return { text = text, emote = emote, enabled = line.enabled ~= false }
end

-- input: a stored scene and a table of ids already taken
-- output: a clean copy, or nil when it is not a table
-- Rebuilds one scene and its lines from stored data.
local function CleanScene(scene, taken)
    if type(scene) ~= "table" then
        return nil
    end

    local name = strtrim(Text(scene.name, L.Db.MAX_NAME) or "")
    if name == "" then
        name = Text(scene.id, L.Db.MAX_NAME) or L.Text.NEW_SCENE
    end

    local clean = {
        id = UniqueId(type(scene.id) == "string" and scene.id or name, taken),
        name = name,
        icon = tonumber(scene.icon) or L.Db.DEFAULT_ICON,
        channel = VALID_CHANNEL[scene.channel] and scene.channel or "SAY",
        defaultEmote = Text(scene.defaultEmote, 32),
        cooldown = Number(scene.cooldown, 0, 3600, 2),
        enabled = scene.enabled ~= false,
        macroName = Text(scene.macroName, 16),
        -- A scene copied from a class pack remembers where it came from, so
        -- an untouched copy can be removed again.
        premade = Text(scene.premade, 32),
        premadeKey = Text(scene.premadeKey, 32),
        lines = {},
    }

    if clean.defaultEmote == "" then
        clean.defaultEmote = nil
    end

    for _, line in ipairs(type(scene.lines) == "table" and scene.lines or {}) do
        clean.lines[#clean.lines + 1] = CleanLine(line)
    end

    return clean
end

-- input: a stored trigger
-- output: a clean copy, or nil when its event is unknown
-- Rebuilds one trigger and its options from stored data.
local function CleanTrigger(trigger)
    if type(trigger) ~= "table" or not VALID_EVENT[trigger.event] then
        return nil
    end

    local event = trigger.event
    local options = type(trigger.options) == "table" and trigger.options or {}
    local clean = {
        event = event,
        sceneId = Text(trigger.sceneId, 64) or "",
        chance = Number(trigger.chance, 0, 100, 30),
        cooldown = Number(trigger.cooldown, 0, 3600, 60),
        enabled = trigger.enabled ~= false,
        options = {},
    }

    -- A trigger keeps only the options its own event uses, so ones left from
    -- another event (say an item, after switching to eat or drink) cannot linger.
    if event == "LOW_HEALTH" then
        clean.options.threshold = Number(options.threshold, 1, 99, 30)
    elseif event == "SPELL_CAST" then
        -- Spell triggers watch a list of spells, each perhaps from an item. Ones
        -- saved before the list held a single spell and item directly.
        local stored = type(options.spells) == "table" and options.spells or {}
        if type(options.spell) == "string" and #stored == 0 then
            stored = { { spell = options.spell, item = options.item, id = options.spellID } }
        end

        local spells = {}
        for _, entry in ipairs(stored) do
            local spell = type(entry) == "table" and Text(entry.spell, 64)
            spell = spell and strtrim(spell)
            if spell and spell ~= "" and #spells < L.Db.MAX_TRIGGER_SPELLS then
                local id = tonumber(entry.id)
                if id and (id < 1 or id > 2147483647) then
                    id = nil
                end

                spells[#spells + 1] = { spell = spell, item = Text(entry.item, 64), id = id }
            end
        end

        clean.options.spells = spells
    elseif event == "TARGET_NPC" then
        clean.options.npc = Filter(options.npc, 64)
        clean.options.rank = VALID_RANK[options.rank] and options.rank or "any"
        clean.options.distanceMin = math.floor(Number(options.distanceMin, 0, 100, 0))
        clean.options.distanceMax = math.floor(Number(options.distanceMax, 0, 100, 0))
        if clean.options.distanceMax > 0 and clean.options.distanceMax < clean.options.distanceMin then
            clean.options.distanceMax = clean.options.distanceMin
        end
    elseif event == "ZONE_ENTER" then
        clean.options.zone = Filter(options.zone, 64)
        clean.options.subZone = Filter(options.subZone, 64)
        clean.options.delay = math.floor(Number(options.delay, 0, 60, 0))
    elseif event == "HEARTHSTONE_BOUND" then
        clean.options.location = Filter(options.location, 64)
    elseif event == "GATHER" then
        clean.options.profession = VALID_PROFESSION[options.profession] and options.profession or "any"
    elseif event == "STEPS" then
        clean.options.steps = math.floor(Number(options.steps, L.Db.MIN_STEPS, L.Db.MAX_STEPS, 1000))
        clean.options.repeating = options.repeating ~= false
    end

    return clean
end

-- input: a value
-- output: the value as an icon file id or texture path, or nil
-- Reads a stored icon safely.
local function Icon(value)
    return tonumber(value) or Text(value, 256)
end

-- input: a list of scenes
-- output: a wheel page holding the first 8 of them
-- Builds the first wheel page when none is stored.
local function DefaultPage(scenes)
    local page = { icons = {} }
    for slot = 1, L.Db.WHEEL_SLOTS do
        page[slot] = scenes[slot] and scenes[slot].id or ""
    end

    return page
end

-- input: stored wheel pages and the set's scenes
-- output: between 1 and MAX_WHEEL_PAGES pages of 8 slots, each a scene id,
--         an emote slot or "" for empty, with the icons chosen for any slots
-- Rebuilds the wheel pages from stored data.
local function CleanPages(pages, scenes)
    local clean = {}
    for _, page in ipairs(type(pages) == "table" and pages or {}) do
        if type(page) == "table" and #clean < L.Db.MAX_WHEEL_PAGES then
            local slots = { icons = {} }
            local icons = type(page.icons) == "table" and page.icons or {}
            for slot = 1, L.Db.WHEEL_SLOTS do
                slots[slot] = Text(page[slot], 64) or ""
                if slots[slot] ~= "" then
                    slots.icons[slot] = Icon(icons[slot])
                end
            end

            clean[#clean + 1] = slots
        end
    end

    if #clean == 0 then
        clean[1] = DefaultPage(scenes)
    end

    return clean
end

-- input: a stored set of scenes and triggers
-- output: a clean copy, or nil when it is not a table
-- Rebuilds a set from scratch.
local function CleanSet(set)
    -- Starting from scratch means a hand edited or damaged file cannot leave
    -- a value of the wrong type for the rest of the addon to trip over.
    if type(set) ~= "table" then
        return nil
    end

    local clean, taken = { scenes = {}, triggers = {} }, {}

    for _, scene in ipairs(type(set.scenes) == "table" and set.scenes or {}) do
        clean.scenes[#clean.scenes + 1] = CleanScene(scene, taken)
    end

    for _, trigger in ipairs(type(set.triggers) == "table" and set.triggers or {}) do
        clean.triggers[#clean.triggers + 1] = CleanTrigger(trigger)
    end

    clean.wheelPages = CleanPages(set.wheelPages, clean.scenes)

    -- The class packs installed in this profile, by class name.
    clean.classScenes = {}
    for class, on in pairs(type(set.classScenes) == "table" and set.classScenes or {}) do
        if type(class) == "string" and on == true then
            clean.classScenes[class] = true
        end
    end

    return clean
end

-- input: stored settings
-- output: settings with every key present and of the right type
-- Rebuilds the settings, falling back to the default for any bad value.
local function CleanSettings(stored)
    local settings = {}

    for key, default in pairs(SETTINGS_DEFAULT) do
        local value
        if type(stored) == "table" then
            value = stored[key]
        end

        if type(value) == type(default) then
            settings[key] = value
        else
            settings[key] = L.Util.DeepCopy(default)
        end
    end

    settings.primeTimeout = Number(settings.primeTimeout, 3, 60, 8)
    settings.globalTriggerGap = Number(settings.globalTriggerGap, 0, 300, 10)
    settings.wheelScale = Number(settings.wheelScale, 0.5, 2, 1)

    local pageKeys = {}
    for name, key in pairs(settings.pageKeys) do
        if VALID_PAGE_KEY[name] and type(key) == "string" and key ~= "" then
            pageKeys[name] = Text(key, 32)
        end
    end
    settings.pageKeys = pageKeys

    return settings
end

-- input: a profile name and the key of the profile being renamed, if any
-- output: the trimmed name, or nil and the reason it cannot be used
-- Checks a profile name is present, short enough and not used by another profile.
function L.Db.CheckProfileName(name, exceptKey)
    name = strtrim(tostring(name or ""))
    if name == "" then
        return nil, L.Text.ERR_PROFILE_EMPTY
    end

    if #name > L.Db.MAX_NAME then
        return nil, L.Text.ERR_NAME_LONG
    end

    for key, profile in pairs(SpeakEasyDB.profiles) do
        if key ~= exceptKey and profile.name:lower() == name:lower() then
            return nil, L.Text.ERR_PROFILE_TAKEN
        end
    end

    return name
end

-- input: nothing
-- output: a profile key never used before, "p1", "p2" and so on
-- Picks the key a new profile is stored under. Keys are never reused, so a
-- character still pointing at a deleted profile can't land on a new one.
local function NewKey()
    local key = "p" .. SpeakEasyDB.nextKey
    SpeakEasyDB.nextKey = SpeakEasyDB.nextKey + 1

    return key
end

-- input: a set and its profile name, and the owning character or nil
-- output: the new profile's key
-- Stores a set as a new profile.
local function AddProfile(set, name, owner)
    local key = NewKey()
    set.name, set.owner = name, owner
    SpeakEasyDB.profiles[key] = set

    return key
end

-- input: the character's name and realm
-- output: a free profile name: the name, else "Name - Realm", else with " 2", " 3" added
-- Names a profile made automatically for a character.
local function AutoName(name, realm)
    local candidates = { name, name .. " - " .. realm }
    for _, candidate in ipairs(candidates) do
        local free = L.Db.CheckProfileName(L.Util.Cut(candidate, L.Db.MAX_NAME))
        if free then
            return free
        end
    end

    local number = 2
    while true do
        local suffix = " " .. number
        local free = L.Db.CheckProfileName(L.Util.Cut(candidates[2], L.Db.MAX_NAME - #suffix) .. suffix)
        if free then
            return free
        end
        number = number + 1
    end
end

-- input: the name or owner to look for, and whether it is an owner
-- output: the key of the first profile that matches, or nil
-- Finds a profile by its name (any case) or by the character that owns it.
local function FindKey(value, byOwner)
    for key, profile in pairs(SpeakEasyDB.profiles) do
        if byOwner and profile.owner == value then
            return key
        elseif not byOwner and profile.name:lower() == value:lower() then
            return key
        end
    end
end

-- input: stored profiles
-- output: the profiles that are tables under a valid key, each cleaned
-- Rebuilds every profile from stored data.
local function CleanProfiles(stored)
    local profiles = {}
    for key, profile in pairs(stored) do
        local set = type(key) == "string" and key:match("^p%d+$") and CleanSet(profile)
        if set then
            set.name = strtrim(Text(profile.name, L.Db.MAX_NAME) or "")
            if set.name == "" then
                set.name = key
            end
            set.owner = Text(profile.owner, 128)
            profiles[key] = set
        end
    end

    return profiles
end

-- input: this character's stored data, its owner id, its name and realm
-- output: the key of the profile this character uses
-- Works out the active profile: the one it points at, else its 1.1 choice,
-- else the profile it owns, else a new starter profile named after it.
local function ResolveCharacter(character, owner, name, realm)
    local profiles = SpeakEasyDB.profiles
    if profiles[character.profile] then
        return character.profile
    end

    -- 1.1 wrote useOwn for every character that logged in.
    if character.profile == nil and character.useOwn ~= nil then
        local own = type(character.scenes) == "table" and CleanSet(character)
        local ownKey = own and AddProfile(own, AutoName(name, realm), owner)
        if character.useOwn == true and ownKey then
            return ownKey
        end
        if profiles[SpeakEasyDB.accountKey] then
            return SpeakEasyDB.accountKey
        end
    end

    local key = FindKey(owner, true) or AddProfile(CleanSet(Starter()), AutoName(name, realm), owner)
    if character.profile ~= nil then
        L.Util.Print(L.Text.MSG_PROFILE_MISSING:format(profiles[key].name))
    end

    return key
end

-- input: nothing
-- output: nothing
-- Cleans the saved variables, moves 1.1 data into profiles, and picks this
-- character's profile, seeding the starter pack for a character without one.
function L.Db.Load()
    local stored = type(SpeakEasyDB) == "table" and SpeakEasyDB or {}
    local profiles = type(stored.profiles) == "table" and CleanProfiles(stored.profiles) or {}
    -- The next key is past every key in use, even if the saved counter was lost.
    local nextKey = math.min(1e6, math.max(1, math.floor(tonumber(stored.nextKey) or 1)))
    for key in pairs(profiles) do
        nextKey = math.max(nextKey, tonumber(key:sub(2)) + 1)
    end

    SpeakEasyDB = {
        version = L.Db.VERSION,
        settings = CleanSettings(stored.settings),
        profiles = profiles,
        nextKey = nextKey,
        accountKey = profiles[stored.accountKey] and stored.accountKey or nil,
        -- 1.1 keys stay as they were for one release, so going back to 1.1 still finds them.
        scenes = stored.scenes, triggers = stored.triggers, wheelPages = stored.wheelPages,
    }

    if type(stored.profiles) ~= "table" and stored.scenes ~= nil then
        -- 1.1 data: the account set becomes "Account Wide".
        local scenes = type(stored.scenes) == "table" and stored.scenes or Starter().scenes
        local set = CleanSet({ scenes = scenes, triggers = stored.triggers, wheelPages = stored.wheelPages })
        SpeakEasyDB.accountKey = AddProfile(set, L.Text.PROFILE_ACCOUNT_WIDE, nil)
    end

    local name, realm = UnitName("player") or "?", GetRealmName() or "?"
    local character = type(SpeakEasyCharDB) == "table" and SpeakEasyCharDB or {}
    SpeakEasyCharDB = {
        profile = ResolveCharacter(character, name .. "-" .. realm, name, realm),
        -- Yards walked on foot this session, kept so a /reload does not reset them.
        sessionYards = math.max(0, tonumber(character.sessionYards) or 0),
        -- 1.1 keys, kept for one release like the account ones.
        useOwn = character.useOwn, scenes = character.scenes, triggers = character.triggers, wheelPages = character.wheelPages,
    }
end

-- input: nothing
-- output: the active profile's set of scenes, triggers and wheel pages
-- Returns the profile this character uses.
function L.Db.Set()
    return SpeakEasyDB.profiles[SpeakEasyCharDB.profile]
end

-- input: nothing
-- output: every profile as { key, name }, sorted by name
-- Lists the profiles for the Profiles tab.
function L.Db.Profiles()
    local list = {}
    for key, profile in pairs(SpeakEasyDB.profiles) do
        list[#list + 1] = { key = key, name = profile.name }
    end

    table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)

    return list
end

-- input: nothing
-- output: the active profile's key and the profile
-- Names the profile this character uses.
function L.Db.ActiveProfile()
    local key = SpeakEasyCharDB.profile
    return key, SpeakEasyDB.profiles[key]
end

-- input: a profile name, any case
-- output: its key, or nil
-- Looks up a profile by name.
function L.Db.FindProfile(name)
    return type(name) == "string" and FindKey(name, false) or nil
end

-- input: a profile key
-- output: nothing
-- Makes a profile this character's active one, starting every scene's rotation afresh.
function L.Db.UseProfile(key)
    if not SpeakEasyDB.profiles[key] then
        return
    end

    SpeakEasyCharDB.profile = key
    L.Play.ResetAll()
    L.Prime.Clear()
end

-- input: a name
-- output: the new profile's key, or nil and the reason
-- Copies the active profile under a new name and switches to it.
function L.Db.NewProfile(name)
    local valid, err = L.Db.CheckProfileName(name)
    if not valid then
        return nil, err
    end

    local copy = L.Util.DeepCopy(L.Db.Set())
    local key = AddProfile(copy, valid, nil)
    L.Db.UseProfile(key)

    return key
end

-- input: a profile key and a new name
-- output: the new profile's key, or nil and the reason
-- Copies the chosen profile under a new name and switches to it.
function L.Db.DuplicateProfile(key, name)
    local profile = SpeakEasyDB.profiles[key]
    local valid, err = L.Db.CheckProfileName(name)
    if not profile or not valid then
        return nil, err
    end

    local copy = L.Util.DeepCopy(profile)
    local newKey = AddProfile(copy, valid, nil)
    L.Db.UseProfile(newKey)

    return newKey
end

-- input: a profile key and a new name
-- output: true, or nil and the reason
-- Renames a profile. Its key, and so every character using it, stays the same.
function L.Db.RenameProfile(key, name)
    local profile = SpeakEasyDB.profiles[key]
    local valid, err = L.Db.CheckProfileName(name, key)
    if not profile or not valid then
        return nil, err
    end

    profile.name = valid

    return true
end

-- input: a profile key
-- output: true, or nil and the reason
-- Deletes a profile other than the active one. A character still pointing at
-- it falls back to its own profile at its next login.
function L.Db.DeleteProfile(key)
    if key == SpeakEasyCharDB.profile then
        return nil, L.Text.ERR_PROFILE_ACTIVE
    end

    if not SpeakEasyDB.profiles[key] then
        return nil
    end

    SpeakEasyDB.profiles[key] = nil

    return true
end

-- input: nothing
-- output: the account wide settings
-- Returns the settings table.
function L.Db.Settings()
    return SpeakEasyDB.settings
end

-- input: a scene id or name, any case
-- output: the scene and its index, or nil
-- Looks up a scene in the active set by id or name.
function L.Db.FindScene(key)
    if type(key) ~= "string" then
        return nil
    end

    local lower = key:lower()
    for index, scene in ipairs(L.Db.Set().scenes) do
        if scene.id == lower or scene.name:lower() == lower then
            return scene, index
        end
    end
end

-- input: a proposed name and the scene being renamed, if any
-- output: the trimmed name, or nil and the reason it cannot be used
-- Checks a scene name is present, short enough and not already taken.
function L.Db.CheckName(name, except)
    name = strtrim(tostring(name or ""))
    if name == "" then
        return nil, L.Text.ERR_NAME_EMPTY
    end

    if #name > L.Db.MAX_NAME then
        return nil, L.Text.ERR_NAME_LONG
    end

    for _, scene in ipairs(L.Db.Set().scenes) do
        if scene ~= except and scene.name:lower() == name:lower() then
            return nil, L.Text.ERR_NAME_TAKEN
        end
    end

    return name
end

-- input: nothing
-- output: a table with every scene id in the active set as a key
-- Collects the ids already in use.
local function TakenIds()
    local taken = {}
    for _, scene in ipairs(L.Db.Set().scenes) do
        taken[scene.id] = true
    end

    return taken
end

-- input: a name and optionally a scene to copy
-- output: the new scene, or nil and the reason
-- Adds a scene at the end of the list.
function L.Db.AddScene(name, copyFrom)
    local valid, err = L.Db.CheckName(name)
    if not valid then
        return nil, err
    end

    local scene = copyFrom and L.Util.DeepCopy(copyFrom)
        or { icon = L.Db.DEFAULT_ICON, channel = "SAY", cooldown = 2, enabled = true, lines = {} }
    scene.name = valid
    scene.id = UniqueId(valid, TakenIds())
    scene.macroName = nil

    local scenes = L.Db.Set().scenes
    scenes[#scenes + 1] = scene
    L.Db.PlaceOnWheel(scene.id)

    return scene, #scenes
end

-- input: a scene
-- output: the copy and its index
-- Copies a scene under the first free "<name> copy" name.
function L.Db.DuplicateScene(scene)
    local base = L.Util.Cut(scene.name, L.Db.MAX_NAME - 7) .. " " .. L.Text.COPY_SUFFIX
    local name, number = base, 1
    while not L.Db.CheckName(name) do
        number = number + 1
        name = base .. " " .. number
    end

    return L.Db.AddScene(name, scene)
end

-- input: nothing
-- output: true and how many scenes were added, or nil and the reason
-- Copies one class's premade scenes into the active profile, once each.
function L.Db.InstallClassScenes()
    local class = L.Compat.PlayerClass()
    local pack = class and L.Premades.Classes[class]
    if not pack then
        return nil, L.Text.ERR_NO_CLASS_SCENES
    end

    local set = L.Db.Set()
    local installed, existing = {}, 0
    for _, scene in ipairs(set.scenes) do
        if scene.premade == class and scene.premadeKey then
            installed[scene.premadeKey] = true
            existing = existing + 1
        end
    end

    local added = 0
    for _, template in ipairs(pack) do
        if not installed[template.key] then
            -- A scene already using the name, perhaps one this profile copied
            -- before, is skipped rather than failing the rest of the pack.
            local scene = L.Db.AddScene(template.name)
            if scene then
                scene.icon = template.icon or L.Db.DEFAULT_ICON
                scene.channel = template.channel or "SAY"
                scene.defaultEmote = template.defaultEmote
                scene.cooldown = template.cooldown or 2
                scene.enabled = template.enabled ~= false
                scene.premade, scene.premadeKey = class, template.key
                for _, line in ipairs(template.lines or {}) do
                    L.Db.SaveLine(scene, nil, line)
                end

                added = added + 1
            end
        end
    end

    if added > 0 or existing > 0 then
        set.classScenes[class] = true
    end

    return true, added
end

-- input: nothing
-- output: nothing
-- Removes this class's untouched premade copies; edited ones stay, without
-- their premade mark, as the profile's own scenes.
function L.Db.RemoveClassScenes()
    local class = L.Compat.PlayerClass()
    if not class then
        return
    end

    local set = L.Db.Set()
    local scenes = set.scenes

    -- input: a scene id
    -- output: true when a trigger already points at that scene
    -- Leaves a scene a trigger uses alone, rather than breaking the trigger.
    local function InUse(id)
        for _, trigger in ipairs(set.triggers or {}) do
            if trigger.sceneId == id then
                return true
            end
        end

        return false
    end

    for index = #scenes, 1, -1 do
        local scene = scenes[index]
        if scene.premade == class then
            if L.Premades.Edited(scene, L.Premades.Find(class, scene.premadeKey)) or InUse(scene.id) then
                scene.premade, scene.premadeKey = nil, nil
            else
                for _, page in ipairs(set.wheelPages or {}) do
                    for slot = 1, L.Db.WHEEL_SLOTS do
                        if page[slot] == scene.id then
                            page[slot] = ""
                            page.icons[slot] = nil
                        end
                    end
                end

                L.Db.DeleteScene(index)
            end
        end
    end

    set.classScenes[class] = nil

    return true
end

-- input: a scene and a new name
-- output: the scene, or nil and the reason
-- Renames a scene. Its id, and so every bar button, stays the same.
function L.Db.RenameScene(scene, name)
    local valid, err = L.Db.CheckName(name, scene)
    if not valid then
        return nil, err
    end

    scene.name = valid
    L.Macro.Sync(scene)

    return scene
end

-- input: nothing
-- output: the active set's wheel pages
-- Returns the wheel pages of the active set.
function L.Db.WheelPages()
    return L.Db.Set().wheelPages
end

-- input: a scene id or emote slot
-- output: nothing
-- Puts a new scene in the first empty wheel slot, if there is one.
function L.Db.PlaceOnWheel(value)
    for _, page in ipairs(L.Db.WheelPages()) do
        for slot = 1, L.Db.WHEEL_SLOTS do
            if page[slot] == "" then
                page[slot] = value
                return
            end
        end
    end
end

-- input: a page number, a slot number, and a scene id, emote slot or nil to empty it
-- output: nothing
-- Sets or empties one wheel slot. An icon chosen for what it held goes with it.
function L.Db.SetWheelSlot(pageIndex, slot, value)
    local page = L.Db.WheelPages()[pageIndex]
    if page and slot >= 1 and slot <= L.Db.WHEEL_SLOTS then
        if page[slot] ~= (value or "") then
            page.icons[slot] = nil
        end

        page[slot] = value or ""
    end
end

-- input: a page number, a slot number, and an icon or nil for the usual one
-- output: nothing
-- Chooses the icon one wheel slot shows, in place of its scene's or the emote one.
function L.Db.SetWheelIcon(pageIndex, slot, icon)
    local page = L.Db.WheelPages()[pageIndex]
    if page and slot >= 1 and slot <= L.Db.WHEEL_SLOTS then
        page.icons[slot] = icon
    end
end

-- input: how many pages the wheel should have
-- output: the page count after clamping
-- Adds empty pages at the end, or drops pages from the end.
function L.Db.SetWheelPageCount(count)
    local pages = L.Db.WheelPages()
    count = math.max(1, math.min(L.Db.MAX_WHEEL_PAGES, math.floor(count)))

    while #pages < count do
        local page = { icons = {} }
        for slot = 1, L.Db.WHEEL_SLOTS do
            page[slot] = ""
        end

        pages[#pages + 1] = page
    end

    while #pages > count do
        table.remove(pages)
    end

    return count
end

-- input: a scene index
-- output: nothing
-- Removes a scene and forgets its line rotation.
function L.Db.DeleteScene(index)
    local scene = table.remove(L.Db.Set().scenes, index)
    if scene then
        L.Play.ResetBag(scene.id)
    end
end

-- input: a scene, a line index or nil for a new line, and the line's fields
-- output: the line's index, or nil when the line is empty
-- Cleans and stores a line, replacing the one at the index or adding it.
function L.Db.SaveLine(scene, index, line)
    local clean = CleanLine(line)
    if not clean then
        return nil
    end

    if index and scene.lines[index] then
        scene.lines[index] = clean
    else
        scene.lines[#scene.lines + 1] = clean
        index = #scene.lines
    end

    -- Every change to a scene's lines starts its rotation again.
    L.Play.ResetBag(scene.id)

    return index
end

-- input: a scene and a line index
-- output: nothing
-- Removes a line and restarts the scene's rotation.
function L.Db.DeleteLine(scene, index)
    table.remove(scene.lines, index)
    L.Play.ResetBag(scene.id)
end

-- input: a scene, a line index and whether it is enabled
-- output: nothing
-- Turns a line on or off and restarts the scene's rotation.
function L.Db.SetLineEnabled(scene, index, enabled)
    if scene.lines[index] then
        scene.lines[index].enabled = enabled and true or false
        L.Play.ResetBag(scene.id)
    end
end

-- input: nothing
-- output: a trigger with the default chance and cooldown
-- Builds a new trigger pointing at the first scene.
function L.Db.NewTrigger()
    local first = L.Db.Set().scenes[1]

    return {
        event = "ENTER_COMBAT",
        sceneId = first and first.id or "",
        chance = 30,
        cooldown = 60,
        enabled = true,
        options = { threshold = 30 },
    }
end

-- input: a trigger index or nil for a new one, and the trigger's fields
-- output: the trigger's index, or nil when it is not valid
-- Cleans and stores a trigger, replacing the one at the index or adding it.
function L.Db.SaveTrigger(index, trigger)
    local clean = CleanTrigger(trigger)
    if not clean then
        return nil
    end

    local triggers = L.Db.Set().triggers
    if index and triggers[index] then
        triggers[index] = clean
    else
        triggers[#triggers + 1] = clean
        index = #triggers
    end

    return index
end

-- input: a trigger index
-- output: nothing
-- Removes a trigger.
function L.Db.DeleteTrigger(index)
    table.remove(L.Db.Set().triggers, index)
end

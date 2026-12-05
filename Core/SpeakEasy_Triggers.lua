-- Game events: loading, combat end for queued macro renames, and the triggers
-- that play a scene by themselves.
local ADDON, L = ...

L.Triggers = {}

-- Runtime only: /speakeasy debug prints why each trigger does or does not fire.
L.Triggers.debug = false

-- input: a message format and its values
-- output: nothing
-- Prints a debug message when trigger debugging is on.
local function Debug(message, ...)
    if L.Triggers.debug then
        L.Util.Print(L.Text.DEBUG_PREFIX .. message:format(...))
    end
end

-- input: true to turn trigger debugging on
-- output: nothing
-- Turns trigger debugging on or off and says which.
function L.Triggers.SetDebug(on)
    L.Triggers.debug = on and true or false
    L.Util.Print(on and L.Text.DEBUG_ON or L.Text.DEBUG_OFF)
end

-- Per trigger runtime state, keyed by the trigger table.
local lastFired = setmetatable({}, { __mode = "k" })
local wasBelow = setmetatable({}, { __mode = "k" })
local targetState = setmetatable({}, { __mode = "k" })
local zoneState = setmetatable({}, { __mode = "k" })
local pendingZones = setmetatable({}, { __mode = "k" })
local lastAny = -math.huge

local loaded = false
-- Whether this Lua session has seen a loading screen yet, for clients that do
-- not say whether PLAYER_ENTERING_WORLD is a fresh login.
local sessionStarted = false

-- Steps are estimated from distance walked: roughly one stride per this many yards.
L.Triggers.YARDS_PER_STEP = 1.5
-- A longer gap between polls is a stall, not walking, so it counts as this much.
local MAX_WALK_GAP = 2
local itemsWatched = false
local wasMounted, wasResting

-- input: text and a filter
-- output: true when the filter is blank or the text contains it, ignoring case
-- Matches a name box such as "Innkeeper" against "Innkeeper Farley".
local function Contains(text, filter)
    if not filter then
        return true
    end

    if not text then
        return false
    end

    return text:lower():find(filter:lower(), 1, true) ~= nil
end

-- The classifications each target rank stands for.
local RANK_MATCH = {
    elite = { elite = true, rareelite = true, worldboss = true },
    rare = { rare = true, rareelite = true },
    normal = { normal = true, trivial = true, minus = true },
}

-- input: a rank from L.Db.RANKS and a unit classification
-- output: true when the unit is that rank
-- Treats world bosses and rare elites as both their special rank and their base one.
local function RankMatches(rank, classification)
    if not rank or rank == "any" then
        return true
    end

    local allowed = RANK_MATCH[rank]
    return allowed ~= nil and allowed[classification or "normal"] == true
end

-- input: a target trigger's options and a distance in yards
-- output: true when the distance is inside the trigger's band
-- A farthest value of 0 means no upper limit.
local function DistanceMatches(options, distance)
    local low, high = options.distanceMin or 0, options.distanceMax or 0
    if low == 0 and high == 0 then
        return true
    end

    if distance == nil then
        return false
    end

    if distance < low then
        return false
    end

    return high == 0 or distance <= high
end

-- input: a target trigger and the target context
-- output: true when the target fits the trigger's name, rank and distance
-- Checks the filters on a target NPC trigger.
local function TargetMatches(trigger, context)
    local options = trigger.options
    return Contains(context.name, options.npc)
        and RankMatches(options.rank, context.classification)
        and DistanceMatches(options, context.distance)
end

-- input: a zone trigger and a zone context
-- output: true when the trigger's zone and subzone filters accept the place
-- Checks the place itself, without the entry edge zone triggers fire on.
local function ZoneApplies(trigger, context)
    local options = trigger.options
    return Contains(context.zone, options.zone)
        and Contains(context.subZone, options.subZone)
end

-- input: a trigger and the event context
-- output: true when this occurrence of the event applies to the trigger
-- Checks a trigger's options against the event.
local function Matches(trigger, context)
    -- Low health fires once per drop below the threshold, not on every tick under it.
    if trigger.event == "LOW_HEALTH" then
        local below = context.health < trigger.options.threshold
        local fire = below and not wasBelow[trigger]
        wasBelow[trigger] = below
        return fire
    end

    -- A spell trigger matches any spell on its list, and also gives back the
    -- entry, so the item it came from can fill {itemName}. The id catches a
    -- spell whose name the client will not give us, such as a secret one.
    if trigger.event == "SPELL_CAST" then
        local cast = context.spellName and context.spellName:lower()
        for _, entry in ipairs(trigger.options.spells or {}) do
            if context.spellID and entry.id == context.spellID then
                return true, entry
            end

            if cast and entry.spell and cast == entry.spell:lower() then
                return true, entry
            end
        end

        return false
    end

    -- A target trigger fires when a target starts to fit, not on every poll
    -- while it still fits. Walking out of range and back in fires it again.
    if trigger.event == "TARGET_NPC" then
        local state = targetState[trigger]
        if not state then
            state = {}
            targetState[trigger] = state
        end

        local key = context.exists and (context.guid or context.name) or nil
        if key ~= state.key then
            state.key, state.matched = key, false
        end

        local matched = context.exists and TargetMatches(trigger, context) or false
        local fire = matched and not state.matched
        state.matched = matched
        return fire
    end

    -- A zone trigger fires on entering the place it names, not on every
    -- subzone change while walking around inside it. With no place named, it
    -- fires on every zone change.
    if trigger.event == "ZONE_ENTER" then
        local options = trigger.options
        if not options.zone and not options.subZone then
            return true
        end

        local matched = ZoneApplies(trigger, context)
        local state = zoneState[trigger]
        if not state then
            state = {}
            zoneState[trigger] = state
        end

        local fire = matched and not state.matched
        state.matched = matched
        return fire
    end

    if trigger.event == "HEARTHSTONE_BOUND" then
        return Contains(context.location, trigger.options.location)
    end

    if trigger.event == "GATHER" then
        local wanted = trigger.options.profession
        return not wanted or wanted == "any" or wanted == context.profession
    end

    -- A step trigger fires when the session count crosses its number, or each
    -- multiple of it when it repeats. Comparing with the count before the
    -- step means an edited trigger or a /reload never replays a passed milestone.
    if trigger.event == "STEPS" then
        local every = trigger.options.steps or 1000
        if trigger.options.repeating ~= false then
            return math.floor(context.steps / every) > math.floor(context.previous / every)
        end

        return context.previous < every and context.steps >= every
    end

    return true
end

-- input: a trigger
-- output: true when it is still in the active set
-- Guards a delayed fire against an edit or delete in the meantime.
local function IsActive(trigger)
    for _, current in ipairs(L.Db.Set().triggers) do
        if current == trigger then
            return true
        end
    end
end

-- input: an event name, a context table, and the triggers that matched
-- output: nothing
-- Rolls chance and cooldown, then plays the first scene that can go out.
local function Play(kind, context, candidates, entries)
    local settings = L.Db.Settings()
    local now = GetTime()

    if settings.triggersMuted then
        Debug(L.Text.DEBUG_MUTED)
        return
    end

    if now - lastAny < settings.globalTriggerGap then
        Debug(L.Text.DEBUG_GAP, math.ceil(settings.globalTriggerGap - (now - lastAny)))
        return
    end

    for _, trigger in ipairs(candidates) do
        local name = L.Editors.EventText(trigger)
        local wait = lastFired[trigger] and trigger.cooldown - (now - lastFired[trigger]) or 0
        local roll = math.random(100)
        local scene = L.Db.FindScene(trigger.sceneId)
        if wait > 0 then
            Debug(L.Text.DEBUG_COOLDOWN, name, math.ceil(wait))
        elseif roll > trigger.chance then
            Debug(L.Text.DEBUG_CHANCE, name, roll, trigger.chance)
        elseif not scene then
            Debug(L.Text.DEBUG_NO_SCENE, name)
        else
            -- The cast only names the spell: a spell trigger set from an item
            -- knows its item, and eat or drink brings the item you just used.
            if trigger.event == "SPELL_CAST" then
                context.itemName = entries[trigger] and entries[trigger].item
            end
            local played, why = L.Play.Scene(scene, context, true)
            if played then
                Debug(why == "primed" and L.Text.DEBUG_PRIMED or L.Text.DEBUG_SENT, name)
                lastFired[trigger] = now
                lastAny = now
                return
            end

            Debug(L.Text.DEBUG_SCENE, name, L.Util.Escape(scene.name), L.Text["DEBUG_WHY_" .. why] or why)
        end
    end
end

-- input: nothing
-- output: nothing
-- Plays zone triggers whose delay has passed, if the place still fits.
function L.Triggers.PollPendingZones()
    local now = GetTime()
    for trigger, pending in pairs(pendingZones) do
        if now >= pending.at then
            pendingZones[trigger] = nil
            if trigger.enabled and IsActive(trigger)
                and ZoneApplies(trigger, { zone = GetZoneText(), subZone = GetSubZoneText() }) then
                Play("ZONE_ENTER", pending.context, { trigger }, {})
            end
        end
    end
end

-- input: an event name from L.Db.EVENTS and a context table
-- output: nothing
-- Plays the first matching trigger that passes its cooldown and chance roll,
-- at most one line per globalTriggerGap seconds across every trigger.
function L.Triggers.Fire(kind, context)
    context = context or {}
    local settings = L.Db.Settings()
    local now = GetTime()

    -- Matched for every trigger first, so low health state stays current even
    -- while muted or inside the global gap.
    local candidates = {}
    local entries = {}
    for _, trigger in ipairs(L.Db.Set().triggers) do
        if trigger.event == kind then
            local matched, entry = Matches(trigger, context)
            if matched and trigger.enabled then
                local delay = kind == "ZONE_ENTER" and (trigger.options.delay or 0) or 0
                if delay > 0 then
                    if not settings.triggersMuted then
                        pendingZones[trigger] = { at = now + delay, context = context }
                        Debug(L.Text.DEBUG_DELAY, L.Editors.EventText(trigger), delay)
                    end
                else
                    pendingZones[trigger] = nil
                    candidates[#candidates + 1] = trigger
                    entries[trigger] = entry
                end
            elseif kind == "ZONE_ENTER" and not ZoneApplies(trigger, context) then
                -- Left the place before a delayed line came due.
                pendingZones[trigger] = nil
            end
        end
    end

    -- Spells and gathers are reported even with no trigger, to show they were seen.
    if #candidates > 0 or kind == "SPELL_CAST" or kind == "GATHER" then
        local what = context.spellName or context.profession or context.name
            or context.location or context.zone or (context.steps and tostring(context.steps)) or ""
        Debug(L.Text.DEBUG_EVENT, L.Text["EVENT_" .. kind] or kind, L.Util.Escape(what), #candidates)
    end

    if #candidates == 0 then
        return
    end

    Play(kind, context, candidates, entries)
end

-- input: nothing
-- output: the steps walked on foot since login, an estimate from distance
-- Gives the session step count for step triggers and {steps}.
function L.Triggers.SessionSteps()
    local yards = SpeakEasyCharDB and tonumber(SpeakEasyCharDB.sessionYards) or 0
    return math.floor(yards / L.Triggers.YARDS_PER_STEP)
end

-- input: seconds since the last call
-- output: nothing
-- Adds the distance walked in that time to the session, and fires step
-- triggers when the count moves on.
function L.Triggers.Walk(elapsed)
    if not SpeakEasyCharDB then
        return
    end

    local speed = L.Compat.FootSpeed()
    if not speed or speed <= 0 then
        return
    end

    local before = L.Triggers.SessionSteps()
    local yards = tonumber(SpeakEasyCharDB.sessionYards) or 0
    SpeakEasyCharDB.sessionYards = yards + speed * math.min(elapsed, MAX_WALK_GAP)
    local after = L.Triggers.SessionSteps()
    if after > before then
        L.Triggers.Fire("STEPS", { steps = after, previous = before })
    end
end

-- input: true to mute every trigger
-- output: nothing
-- Mutes or unmutes every trigger and refreshes the window.
function L.Triggers.SetMuted(muted)
    L.Db.Settings().triggersMuted = muted and true or false
    L.Util.Print(muted and L.Text.MSG_MUTED or L.Text.MSG_UNMUTED)
    L.Window.Refresh()
end

-- input: an event name from L.Db.EVENTS
-- output: an event handler that fires it with no context
-- Builds a handler for events that need no checks of their own.
local function Fire(kind)
    return function()
        L.Triggers.Fire(kind)
    end
end

-- input: the unit whose health changed
-- output: nothing
-- Fires low health triggers with your current health, or with the game's low
-- health warning when the client hides health. 0 means the warning is showing
-- and 100 that it is clear, so every threshold fires once per warning.
local function Health(unit)
    if unit ~= "player" then
        return
    end

    if L.Compat.HealthHidden() then
        L.Triggers.Fire("LOW_HEALTH", { health = L.Compat.LowHealthWarning() and 0 or 100 })
        return
    end

    local percent = L.Compat.HealthPercent()
    if percent then
        L.Triggers.Fire("LOW_HEALTH", { health = percent })
    end
end

-- Whether the game's low health warning has been hooked for this session.
local lowHealthHooked = false

-- input: nothing
-- output: nothing
-- Fires low health triggers when the game's own warning appears or clears.
-- On clients that hide health this stands in for the health event, including
-- when the warning comes back after a fullscreen panel closes.
local function WatchLowHealthWarning()
    if lowHealthHooked then
        return
    end

    local frame = _G.LowHealthFrame
    if frame and frame.HookScript then
        frame:HookScript("OnShow", L.Util.Safe(function() Health("player") end))
        frame:HookScript("OnHide", L.Util.Safe(function() Health("player") end))
        lowHealthHooked = true
    end
end

-- input: nothing
-- output: nothing
-- Fires mount triggers when you go from on foot to mounted.
local function Mount()
    local mounted = IsMounted() and true or false
    if mounted and not wasMounted then
        L.Triggers.Fire("MOUNT")
    end

    wasMounted = mounted
end

-- input: the name of the addon that loaded
-- output: nothing
-- Loads the saved variables once this addon has loaded.
local function HandleAddonLoaded(name)
    if name == ADDON then
        L.Db.Load()
        loaded = true
    end
end

-- The last item you used and when, for {itemName} on eat or drink triggers.
local lastItem, lastItemTime
-- An item counts as the cause of a cast this many seconds after its use.
local ITEM_WINDOW = 5

-- input: an item name
-- output: nothing
-- Remembers the item you just used.
local function RememberItem(name)
    lastItem, lastItemTime = name, GetTime()
end

-- input: nothing
-- output: the item you used in the last few seconds, or nil
-- Gives the item behind a cast that just happened.
local function RecentItem()
    if lastItemTime and GetTime() - lastItemTime <= ITEM_WINDOW then
        return lastItem
    end
end

-- The last zone and subzone seen, and when, so the several zone events the
-- client sends for one move only fire a trigger once.
local lastZoneKey, lastZoneAt

-- input: nothing
-- output: the current zone and subzone joined into one key
-- Names the place the player is in, for zone triggers and their debounce.
local function ZoneKey()
    return (GetZoneText() or "") .. "\1" .. (GetSubZoneText() or "")
end

-- Whether a living non player character is targeted.
local hadTarget = false

-- input: nothing
-- output: nothing
-- Fires target triggers for the current target. Called on every target change
-- and by a slow poller, so walking into or out of range counts as a change too.
function L.Triggers.PollTarget()
    local exists = UnitExists("target") and not UnitIsPlayer("target") and not UnitIsDead("target")
    if not exists then
        if hadTarget then
            hadTarget = false
            L.Triggers.Fire("TARGET_NPC", { exists = false })
        end

        return
    end

    hadTarget = true
    L.Triggers.Fire("TARGET_NPC", {
        exists = true,
        name = L.Compat.UnitName("target"),
        guid = L.Compat.UnitGUID("target"),
        classification = L.Compat.UnitClassification("target"),
        distance = L.Compat.UnitDistance("target"),
    })
end

-- input: nothing
-- output: nothing
-- Records the starting mount, rest and zone state, then sets up the minimap
-- button, key listener and scene buttons.
local function HandlePlayerLogin()
    wasMounted = IsMounted() and true or false
    wasResting = IsResting() and true or false
    lastZoneKey, lastZoneAt = ZoneKey(), GetTime()
    L.Window.CreateMinimapButton()
    L.Prime.ListenForKeys()
    WatchLowHealthWarning()
    -- The warning may already be showing if you log in at low health.
    if L.Compat.HealthHidden() then
        Health("player")
    end
    L.Macro.UpdateAll()
    L.Wheel.ApplyPageKeys()
    L.Wheel.MoveOldKey()
    if not itemsWatched then
        itemsWatched = true
        L.Compat.WatchItemUse(L.Util.Safe(RememberItem))
    end
end

-- input: nothing
-- output: nothing
-- Makes the queued macro renames and fires leave combat triggers.
local function HandleRegenEnabled()
    L.Macro.Flush()
    L.Wheel.ReturnPageKeys()
    L.Wheel.ApplyPageKeys()
    L.Wheel.MoveOldKey()
    -- After a /reload in combat, the key listener waits until now.
    L.Prime.ListenForKeys()
    L.Triggers.Fire("LEAVE_COMBAT")
end

-- Spells that eating and drinking cast: Food, Drink, Food & Drink, and
-- Refreshment for conjured food. Their names are read from the client, so they
-- match in every language.
-- A fixed list of ids; add one here if some food casts another spell.
local EAT_DRINK_SPELLS = { 433, 430, 22734, 192002, 167152 }
local eatDrinkNames

-- input: a spell name
-- output: true when casting it means you are eating or drinking
-- Checks the name against the food and drink spells, read once from the client.
local function IsEatOrDrink(name)
    if not eatDrinkNames then
        eatDrinkNames = {}
        for _, id in ipairs(EAT_DRINK_SPELLS) do
            local spell = L.Compat.SpellName(id)
            if spell then
                eatDrinkNames[spell] = true
            end
        end
    end

    return name ~= nil and eatDrinkNames[name] == true
end

-- input: a cast id
-- output: true when it can tell one cast from another
-- Some clients may hide the cast id; those casts skip the duplicate check.
local function UsableCastID(castID)
    return castID ~= nil and not L.Compat.IsSecret(castID)
end

-- Gather casts already fired from UNIT_SPELLCAST_SENT, by cast id.
local gatherCasts = {}
local GATHER_CAST_LIFETIME = 30

-- input: a cast id and a spell id
-- output: true when this cast's gather already fired
-- Checks whether the sent event already played this cast's gathering line.
local function GatherAlreadyFired(castID, spellID)
    if not UsableCastID(castID) then
        return false
    end

    local cast = gatherCasts[castID]
    return cast ~= nil and cast.spellID == spellID
end

-- input: a cast id and a spell id
-- output: nothing
-- Remembers a gather fired from the sent event, and forgets old casts.
local function RememberGatherCast(castID, spellID)
    if not UsableCastID(castID) then
        return
    end

    local now = GetTime()
    for id, cast in pairs(gatherCasts) do
        if now - cast.at > GATHER_CAST_LIFETIME then
            gatherCasts[id] = nil
        end
    end

    gatherCasts[castID] = { spellID = spellID, at = now }
end

-- input: the casting unit, the target name, the cast id and the spell id
-- output: nothing
-- Fires gathering triggers when a gather cast is sent. Some clients report
-- object casts only here, and others only when the cast succeeds.
local function HandleSpellcastSent(unit, target, castID, spellID)
    if unit ~= "player" or not spellID or L.Compat.IsSecret(spellID) then
        return
    end

    local name = L.Compat.SpellName(spellID)
    if L.Triggers.debug then
        local shownTarget = L.Compat.IsSecret(target) and "?" or (target or "-")
        Debug(L.Text.DEBUG_CAST_SENT, L.Util.Escape(name or "?"), tostring(spellID),
            L.Util.Escape(shownTarget))
    end

    local profession = L.Compat.GatherProfession(spellID, name)
    if not profession then
        return
    end

    RememberGatherCast(castID, spellID)
    L.Triggers.Fire("GATHER", { profession = profession, spellName = name, spellID = spellID })
end

-- input: the casting unit, the cast id and the spell id
-- output: nothing
-- Fires gathering, spell cast and eat or drink triggers for your own casts.
local function HandleSpellcastSucceeded(unit, castID, spellID)
    if unit ~= "player" or not spellID or L.Compat.IsSecret(spellID) then
        return
    end

    local name = L.Compat.SpellName(spellID)
    local profession = L.Compat.GatherProfession(spellID, name)

    -- Gathering first: a herb or ore trigger is more specific than a spell one.
    if profession then
        if GatherAlreadyFired(castID, spellID) then
            gatherCasts[castID] = nil
        else
            L.Triggers.Fire("GATHER", { profession = profession, spellName = name, spellID = spellID })
        end
    end

    L.Triggers.Fire("SPELL_CAST", { spellName = name, spellID = spellID })
    if IsEatOrDrink(name) then
        L.Triggers.Fire("EAT_DRINK", { spellName = name, itemName = RecentItem() })
    end
end

-- input: the unit whose auras changed
-- output: nothing
-- Checks for a mount when your own auras change.
local function HandleUnitAura(unit)
    if unit == "player" then
        Mount()
    end
end

-- input: nothing
-- output: nothing
-- Fires rest area triggers when you enter a rest area.
local function HandleUpdateResting()
    local resting = IsResting() and true or false
    if resting and not wasResting then
        L.Triggers.Fire("REST_AREA")
    end

    wasResting = resting
end

-- input: nothing
-- output: nothing
-- Fires target triggers when you target a living non player character.
local function HandleTargetChanged()
    L.Triggers.PollTarget()
end

-- input: nothing
-- output: nothing
-- Fires zone triggers when the zone or subzone changes, once per move.
local function HandleZoneChanged()
    local key, now = ZoneKey(), GetTime()
    if key == lastZoneKey and now - (lastZoneAt or 0) < 2 then
        return
    end

    lastZoneKey, lastZoneAt = key, now
    L.Triggers.Fire("ZONE_ENTER", { zone = GetZoneText(), subZone = GetSubZoneText() })
end

-- input: whether this is a fresh login, and whether it is a /reload
-- output: nothing
-- Starts the step count from 0 on a fresh login. A /reload or a loading
-- screen keeps it. A client that does not say counts its first one as a login.
local function HandleEnteringWorld(isInitialLogin, isReloadingUi)
    local fresh = isInitialLogin
    if isInitialLogin == nil and isReloadingUi == nil then
        fresh = not sessionStarted
    end

    sessionStarted = true
    if fresh and SpeakEasyCharDB then
        SpeakEasyCharDB.sessionYards = 0
    end
end

-- input: nothing
-- output: nothing
-- Fires hearthstone triggers when you bind at an innkeeper.
local function HandleHearthstoneBound()
    L.Triggers.Fire("HEARTHSTONE_BOUND", { location = L.Compat.BindLocation() })
end

local handlers = {
    ADDON_LOADED = HandleAddonLoaded,
    PLAYER_LOGIN = HandlePlayerLogin,
    PLAYER_REGEN_DISABLED = Fire("ENTER_COMBAT"),
    PLAYER_REGEN_ENABLED = HandleRegenEnabled,
    UNIT_HEALTH = Health,
    UNIT_HEALTH_FREQUENT = Health,
    PLAYER_DEAD = Fire("DEATH"),
    UNIT_SPELLCAST_SENT = HandleSpellcastSent,
    UNIT_SPELLCAST_SUCCEEDED = HandleSpellcastSucceeded,
    PLAYER_MOUNT_DISPLAY_CHANGED = Mount,
    UNIT_AURA = HandleUnitAura,
    PLAYER_UPDATE_RESTING = HandleUpdateResting,
    PLAYER_TARGET_CHANGED = HandleTargetChanged,
    ZONE_CHANGED = HandleZoneChanged,
    ZONE_CHANGED_NEW_AREA = HandleZoneChanged,
    ZONE_CHANGED_INDOORS = HandleZoneChanged,
    HEARTHSTONE_BOUND = HandleHearthstoneBound,
    PLAYER_ENTERING_WORLD = HandleEnteringWorld,
    -- A new wheel key from the game's Key Bindings may clash with a page key.
    UPDATE_BINDINGS = function() L.Wheel.ApplyPageKeys() end,
}

-- Health and auras arrive for many units, so ask the client to filter those.
-- Spell events are cheap to receive unfiltered, and the handlers check the
-- unit themselves.
local PLAYER_EVENTS = { UNIT_HEALTH = true, UNIT_HEALTH_FREQUENT = true, UNIT_AURA = true }

local frame = CreateFrame("Frame")
for event in pairs(handlers) do
    -- Not every event exists on every client; registering a missing one errors.
    -- A client that cannot filter a unit event still gets it unfiltered; the
    -- handlers ignore other units themselves.
    local ok = false
    if PLAYER_EVENTS[event] and frame.RegisterUnitEvent then
        ok = pcall(frame.RegisterUnitEvent, frame, event, "player")
    end

    if not ok then
        pcall(frame.RegisterEvent, frame, event)
    end
end

frame:SetScript("OnEvent", L.Util.Safe(function(_, event, ...)
    if loaded or event == "ADDON_LOADED" then
        handlers[event](...)
    end
end))

-- A target only changes when you pick one, so a slow poll watches the
-- distance to the one you have. The same poll releases delayed zone triggers
-- and counts steps.
local TARGET_POLL = 0.5
local pollElapsed = 0
local poll = CreateFrame("Frame")
poll:SetScript("OnUpdate", L.Util.Safe(function(_, elapsed)
    if not loaded then
        return
    end

    pollElapsed = pollElapsed + (elapsed or 0)
    if pollElapsed < TARGET_POLL then
        return
    end

    local walked = pollElapsed
    pollElapsed = 0
    L.Triggers.PollPendingZones()
    L.Triggers.Walk(walked)

    -- Only poll the target while a target trigger exists, so an empty trigger
    -- list costs nothing.
    for _, trigger in ipairs(L.Db.Set().triggers) do
        if trigger.event == "TARGET_NPC" then
            L.Triggers.PollTarget()
            return
        end
    end
end))

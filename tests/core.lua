-- Saved data, rotation, variables, sending, triggers, priming, scene buttons
-- and the error guard, against the mock client.
-- Run from the addon folder: node tests/run.js tests/core.lua .
local M, F, L = dofile("tests/real.lua")
local check = M.check

local function Press(key)
    M.now = M.now + 5
    SlashCmdList.SPEAKEASY(key)
end
local function LastSent() return M.sent[#M.sent] or {} end
local function ChatHas(text, from)
    for index = from or 1, #M.chat do
        if M.chat[index]:find(text, 1, true) then return true end
    end
    return false
end
local function NewScene(name, lines, fields)
    local scene = assert(L.Db.AddScene(name))
    for _, line in ipairs(lines) do
        L.Db.SaveLine(scene, nil, type(line) == "table" and line or { text = line })
    end
    for key, value in pairs(fields or {}) do scene[key] = value end
    return scene
end

print("Text")
local files = {}
for line in TOC:gmatch("[^\r\n]+") do
    if line:match("%.lua$") and not line:match("^Libs") then files[#files + 1] = line end
end
local missing = {}
for _, file in ipairs(files) do
    local source = READ_FILE(ADDON_DIR .. "/" .. file:gsub("\\", "/"))
    for key in source:gmatch("L%.Text%.([%w_]+)") do
        if L.Text[key] == nil then missing[#missing + 1] = key end
    end
end
for _, channel in ipairs(L.Db.CHANNELS) do if not L.Text["CHANNEL_" .. channel] then missing[#missing + 1] = channel end end
for _, event in ipairs(L.Db.EVENTS) do if not L.Text["EVENT_" .. event] then missing[#missing + 1] = event end end
for _, variable in ipairs(L.Play.VARIABLES) do if not L.Text["VAR_" .. variable.key] then missing[#missing + 1] = variable.key end end
check(#missing == 0, "every text key used exists " .. table.concat(missing, ", "))

print("Saved data")
check(#L.Db.Set().scenes == 4 and L.Db.Set().scenes[3].id == "combat", "first install gets the 4 starter scenes")
check(#L.Db.Set().triggers == 1 and not L.Db.Set().triggers[1].enabled, "starter trigger is off")

-- input: nothing
-- output: the "Account Wide" profile made from 1.1 data
local function AccountWide() return SpeakEasyDB.profiles[L.Db.FindProfile("Account Wide")] end

SpeakEasyDB = {
    scenes = {
        "junk",
        { name = "Dup", id = "dup", lines = { 5, { text = "ok" }, { text = string.rep("a", 300) }, { text = "  " } } },
        { name = "Dup2", id = "dup", channel = "SHOUT", cooldown = "soon" },
        { id = "mute" },
    },
    triggers = { { event = "NOPE" }, { event = "DEATH", sceneId = "dup", chance = 500 } },
    settings = { primeTimeout = "soon", triggersMuted = true, window = 5 },
}
SpeakEasyCharDB = "bad"
local ok, err = pcall(L.Db.Load)
check(ok, "damaged saved data loads " .. tostring(err or ""))
local scenes = AccountWide().scenes
check(#scenes == 3, "non table scenes dropped")
check(scenes[1].id == "dup" and scenes[2].id == "dup2", "duplicate ids made unique")
check(scenes[3].id == "mute2", "reserved id avoided: " .. tostring(scenes[3].id))
check(#scenes[1].lines == 2 and #scenes[1].lines[2].text == 255, "bad lines dropped and long text cut to 255")
check(scenes[2].channel == "SAY" and scenes[2].cooldown == 2, "bad channel and cooldown reset")
check(#AccountWide().triggers == 1 and AccountWide().triggers[1].chance == 100, "unknown trigger dropped, chance clamped")
local settings = SpeakEasyDB.settings
check(settings.primeTimeout == 8 and settings.triggersMuted == true and type(settings.window) == "table", "settings repaired, valid ones kept")
check(type(SpeakEasyCharDB) == "table" and L.Db.Set() ~= nil, "bad character data replaced")

SpeakEasyDB, SpeakEasyCharDB = { scenes = {}, triggers = {} }, nil
L.Db.Load()
check(#AccountWide().scenes == 0, "an emptied list stays empty, no starter pack")
SpeakEasyDB = nil
L.Db.Load()
check(#L.Db.Set().scenes == 4, "starter pack only on a fresh install")
check(SpeakEasyDB.settings.speakOnAnyKey == true, "settings that default on start on")
local starterPage = L.Db.Set().wheelPages[1]
check(#L.Db.Set().wheelPages == 1 and starterPage[1] == "greeting" and starterPage[4] == "tavern" and starterPage[5] == "", "starter wheel holds the starter scenes")
local manyPages = {}
for index = 1, 12 do manyPages[index] = { "greeting" } end
manyPages[2] = "junk"
L.Db.Set().wheelPages = manyPages
L.Db.Load()
check(#L.Db.Set().wheelPages == 10 and #L.Db.Set().wheelPages[1] == 8 and L.Db.Set().wheelPages[1][2] == "", "wheel pages repaired and capped at 10")
check(L.Db.SetWheelPageCount(12) == 10, "the page count stops at 10")
L.Db.SetWheelPageCount(1)

print("Wheel keys")
M.bindings = { F = "SPEAKEASY_WHEEL" }
M.combat = true
L.Wheel.MoveOldKey()
check(M.bindings.F == "SPEAKEASY_WHEEL", "the old wheel key waits for combat to end")
M.combat = false
M.Fire("PLAYER_REGEN_ENABLED")
check(M.bindings.F == L.Wheel.BINDING and M.bindingsSaved == 1, "the old wheel key moves to the new binding and is saved")
L.Db.Settings().pageKeys = { next = "E", ["3"] = "3", bogus = "X", prev = 5 }
L.Db.Load()
check(L.Db.Settings().pageKeys.next == "E" and L.Db.Settings().pageKeys["3"] == "3" and L.Db.Settings().pageKeys.bogus == nil and L.Db.Settings().pageKeys.prev == nil, "page keys cleaned on load")
L.Db.Settings().pageKeys = {}

print("Scene names")
check(L.Db.AddScene("") == nil and select(2, L.Db.AddScene("combat")) == L.Text.ERR_NAME_TAKEN, "empty and taken names refused")
local copy = L.Db.DuplicateScene(L.Db.FindScene("combat"))
check(copy.name == "Combat copy" and copy.id == "combatcopy" and #copy.lines == 4, "duplicate gets a free name and the lines")
check(L.Db.FindScene("COMBAT").id == "combat", "scenes found by name in any case")

print("Rotation")
NewScene("Rota", { "one", "two", "three" })
local counts, previous, repeats = {}, nil, 0
for _ = 1, 30 do
    Press("rota")
    local text = LastSent().text
    counts[text] = (counts[text] or 0) + 1
    if text == previous then repeats = repeats + 1 end
    previous = text
end
check(repeats == 0, "no line repeats back to back over 30 presses")
check(counts.one == 10 and counts.two == 10 and counts.three == 10, "every line used once per cycle")

NewScene("Pair", { "a", "b" })
local alternates = true
Press("pair")
for _ = 1, 10 do
    local before = LastSent().text
    Press("pair")
    if LastSent().text == before then alternates = false end
end
check(alternates, "two lines strictly alternate")

NewScene("Solo", { "only" })
local sentBefore = #M.sent
Press("solo"); Press("solo"); Press("solo")
check(#M.sent == sentBefore + 3 and LastSent().text == "only", "one line is said every press")

NewScene("Empty", {})
sentBefore = #M.sent
local chatBefore = #M.chat
Press("empty"); Press("empty")
local notices = 0
for index = chatBefore + 1, #M.chat do if M.chat[index]:find("has no lines yet", 1, true) then notices = notices + 1 end end
check(#M.sent == sentBefore and notices == 1, "no lines: nothing sent, one notice per 10 seconds")

local parked = NewScene("Parked", { "x" })
L.Db.SetLineEnabled(parked, 1, false)
sentBefore = #M.sent
Press("parked")
check(#M.sent == sentBefore, "all lines disabled counts as no lines")

NewScene("Bow", { { text = "", emote = "BOW" } })
sentBefore = #M.sent
Press("bow")
check(#M.sent == sentBefore and M.emotes[#M.emotes] == "BOW", "an emote only line plays just the emote")

M.guild = nil
NewScene("Guild", { "{guild}", "hello" })
local onlyHello = true
for _ = 1, 4 do Press("guild"); if LastSent().text ~= "hello" then onlyHello = false end end
check(onlyHello, "a line that resolves empty is skipped")

NewScene("Blank", { "{guild}" })
sentBefore = #M.sent
Press("blank")
check(#M.sent == sentBefore, "every line empty counts as no lines")

local grow = NewScene("Grow", { "a", "b", "c" })
Press("grow")
L.Db.SaveLine(grow, nil, { text = "d" })
local seen = {}
for _ = 1, 4 do Press("grow"); seen[LastSent().text] = true end
check(seen.a and seen.b and seen.c and seen.d, "adding a line starts a fresh cycle")

NewScene("Cool", { "x", "y" }, { cooldown = 2 })
sentBefore = #M.sent
M.now = M.now + 5
SlashCmdList.SPEAKEASY("cool")
SlashCmdList.SPEAKEASY("cool")
check(#M.sent == sentBefore + 1, "presses inside the cooldown are ignored")

NewScene("Off", { "x" }, { enabled = false })
sentBefore, chatBefore = #M.sent, #M.chat
Press("off")
check(#M.sent == sentBefore and ChatHas("is turned off", chatBefore + 1), "disabled scene says nothing and prints a notice")

print("Variables")
local R = L.Play.Resolve
check(R("Hi {targetName}") == "Hi friend", "no target falls back to friend")
M.units.target = { name = "Bob", class = "Mage", race = "Gnome" }
check(R("{targetName} the {targetRace} {targetClass}") == "Bob the Gnome Mage", "target variables")
M.units.target = nil
check(R("{wat} {zone}") == "{wat} Elwynn Forest", "unknown variables stay as typed")
M.subZone = ""
check(R("{subZone}") == "Elwynn Forest", "subzone falls back to zone")
M.subZone = "Goldshire"
check(R("{spellName}", { spellName = "Fireball" }) == "Fireball", "spell name from the trigger")
M.units.player.health = 27
check(R("{healthPercent}") == "27%", "health percent")
M.units.player.health = 100
M.hour = 8
check(R("{timeOfDay}") == "morning", "time of day")
local realClass = UnitClass
UnitClass = function() error("secret value") end
check(R("{playerClass} ok") == "ok", "a failing API blanks only its variable")
UnitClass = realClass
check(L.Play.UnknownVariables("{a} {zone} {b}")[2] == "{b}", "unknown variables listed")
check(R("Mmm, {itemName}.", { itemName = "Haunch of Meat" }) == "Mmm, Haunch of Meat.", "item name from the trigger")

print("Sending")
NewScene("Long", { "{zone}" .. string.rep("x", 245) })
chatBefore = #M.chat
Press("long")
check(#LastSent().text == 255 and ChatHas("cut short", chatBefore + 1), "a line over 255 once filled in is cut with a warning")
NewScene("Pipe", { "a|b" })
Press("pipe")
check(LastSent().text == "a||b", "a lone | goes out escaped as ||")
NewScene("Pet", { "|| Shael'dorin stretches." }, { channel = "EMOTE" })
Press("pet")
check(LastSent().text == "|| Shael'dorin stretches." and LastSent().channel == "EMOTE", "a pipe typed in the editor (||) is sent as it is, not doubled")
NewScene("Edge", { string.rep("x", 254) .. "||" })
Press("edge")
check(#LastSent().text == 254 and not LastSent().text:find("|", 1, true), "a cut never leaves half of a ||")
check(L.Util.Escape("a|b||c") == "a||b||c", "showing text doubles lone pipes only")

local auto = NewScene("Auto", { "x" }, { channel = "AUTO" })
M.raid = true; Press("auto")
check(LastSent().channel == "RAID", "auto uses raid in a raid")
M.raid, M.group = nil, true; Press("auto")
check(LastSent().channel == "PARTY", "auto uses party in a party")
M.group = nil; Press("auto")
check(LastSent().channel == "SAY", "auto uses say alone")
auto.channel = "YELL"; Press("auto")
check(LastSent().channel == "YELL", "a key press sends yell directly")

NewScene("Emotes", { { text = "hi", emote = "BOW" }, "yo" }, { defaultEmote = "WAVE" })
local emoteFor = {}
for _ = 1, 2 do Press("emotes"); emoteFor[LastSent().text] = M.emotes[#M.emotes] end
check(emoteFor.hi == "BOW" and emoteFor.yo == "WAVE", "line emote beats the scene default")

chatBefore = #M.chat
Press("nosuchscene")
check(ChatHas("No scene called nosuchscene", chatBefore + 1), "unknown scene reported")
Press("ROTA")
check(#M.sent > 0, "scene played by name in any case")

print("Triggers")
local function Triggers(list)
    wipe(L.Db.Set().triggers)
    for _, trigger in ipairs(list) do
        trigger.chance, trigger.cooldown = trigger.chance or 100, trigger.cooldown or 0
        trigger.options = trigger.options or {}
        L.Db.SaveTrigger(nil, trigger)
    end
    M.now = M.now + 100
end
NewScene("Growl", { "grr" }, { channel = "PARTY", cooldown = 0 })
NewScene("Shout", { "hey" }, { channel = "SAY", cooldown = 0 })
SpeakEasyDB.settings.triggersMuted = false

Triggers({ { event = "ENTER_COMBAT", sceneId = "growl" } })
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore + 1 and LastSent().channel == "PARTY", "party channel sent straight from a trigger")
M.now = M.now + 5
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore + 1, "global gap holds back a second trigger line")
NewScene("Purr", { "purrs" }, { channel = "EMOTE", cooldown = 0 })
Triggers({ { event = "ENTER_COMBAT", sceneId = "purr" } })
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore and L.Prime.Pending() == "purrs", "outside instances an emote line from a trigger waits for a key press")
L.Prime.Clear()
M.instance = true
M.now = M.now + 100
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore + 1 and LastSent().channel == "EMOTE", "inside an instance it goes straight out")
M.instance = nil
Triggers({ { event = "ENTER_COMBAT", sceneId = "growl" } })
M.now = M.now + 6
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore + 2, "plays again after the gap")

Triggers({ { event = "ENTER_COMBAT", sceneId = "growl", cooldown = 60 } })
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED"); M.now = M.now + 30
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore + 1, "trigger cooldown holds")

Triggers({ { event = "ENTER_COMBAT", sceneId = "growl", chance = 0 } })
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore, "0% chance never fires")

Triggers({ { event = "DEATH", sceneId = "shout" } })
sentBefore = #M.sent
M.Fire("PLAYER_DEAD")
check(#M.sent == sentBefore and L.Prime.Pending() == "hey", "say outside an instance is primed, not sent")
SpeakEasyDB.settings.speakOnAnyKey = false
SpeakEasy_Speak()
check(#M.sent == sentBefore + 1 and LastSent().text == "hey" and LastSent().channel == "SAY", "Speak key sends the primed line")
SpeakEasyDB.settings.speakOnAnyKey = true

local keyListener = SpeakEasyKeyListener
check(keyListener and keyListener.scripts.OnKeyDown and keyListener.scripts.OnKeyUp,
    "key presses and releases are watched at login")
check(WorldFrame.scripts.OnMouseDown and WorldFrame.scripts.OnMouseUp,
    "world clicks are watched at login")
M.now = M.now + 100
M.Fire("PLAYER_DEAD")
sentBefore = #M.sent
keyListener.scripts.OnKeyDown(keyListener, "ESCAPE")
keyListener.scripts.OnKeyDown(keyListener, "LSHIFT")
keyListener.scripts.OnKeyUp(keyListener, "ESCAPE")
check(#M.sent == sentBefore, "Escape and modifiers don't send")
check(not (SpeakEasyPrompt and SpeakEasyPrompt.shown), "no prompt shown when lines go with the next key")
keyListener.scripts.OnKeyDown(keyListener, "2")
check(#M.sent == sentBefore + 1 and LastSent().text == "hey", "the next key press sends the primed line")
keyListener.scripts.OnKeyDown(keyListener, "2")
check(#M.sent == sentBefore + 1, "only one line per primed line")
SpeakEasyDB.settings.speakOnAnyKey = false
M.now = M.now + 100
M.Fire("PLAYER_DEAD")
keyListener.scripts.OnKeyDown(keyListener, "2")
check(#M.sent == sentBefore + 1 and L.Prime.Pending() == "hey", "with the setting off, only the Speak key sends")
check(SpeakEasyPrompt and SpeakEasyPrompt.shown, "with the setting off, the prompt shows")
local sentAtClick = #M.sent
SpeakEasyPrompt.scripts.OnClick(SpeakEasyPrompt, "RightButton")
check(L.Prime.Pending() == nil and #M.sent == sentAtClick, "right clicking the prompt dismisses it without sending")
SpeakEasyDB.settings.speakOnAnyKey = true
M.now = M.now + 100
M.Fire("PLAYER_DEAD")
SpeakEasy_Speak()
check(L.Prime.Pending() ~= nil, "with the next key press chosen, the Speak key does nothing")
L.Prime.Clear()
check(L.Prime.Pending() == nil, "prompt cleared after speaking")

M.now = M.now + 100
M.Fire("PLAYER_DEAD")
M.now = M.now + 9
sentBefore = #M.sent
SpeakEasyDB.settings.speakOnAnyKey = false
SpeakEasy_Speak()
SpeakEasyDB.settings.speakOnAnyKey = true
check(#M.sent == sentBefore and L.Prime.Pending() == nil, "a primed line expires after 8 seconds")

-- A gather starts on the press, so its line is primed before the release of
-- that same key or click. The release is a hardware event and sends it.
M.now = M.now + 100
M.Fire("PLAYER_DEAD")
sentBefore = #M.sent
keyListener.scripts.OnKeyUp(keyListener, "2")
check(#M.sent == sentBefore + 1 and LastSent().text == "hey", "a key release sends the primed line")

M.now = M.now + 100
M.Fire("PLAYER_DEAD")
sentBefore = #M.sent
WorldFrame.scripts.OnMouseUp(WorldFrame, "RightButton")
check(#M.sent == sentBefore + 1 and LastSent().text == "hey", "a mouse click sends the primed line")

SpeakEasyDB.settings.speakOnAnyKey = false
M.now = M.now + 100
M.Fire("PLAYER_DEAD")
sentBefore = #M.sent
WorldFrame.scripts.OnMouseUp(WorldFrame, "RightButton")
check(#M.sent == sentBefore and L.Prime.Pending() == "hey", "with the setting off, a mouse click does not send")
L.Prime.Clear()
SpeakEasyDB.settings.speakOnAnyKey = true

M.instance = true
M.now = M.now + 100
M.Fire("PLAYER_DEAD")
check(#M.sent == sentBefore + 1, "say inside an instance is sent straight away")
M.instance = nil

SpeakEasyDB.settings.triggersMuted = true
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("PLAYER_DEAD")
check(#M.sent == sentBefore and L.Prime.Pending() == nil, "muted triggers do nothing")
SlashCmdList.SPEAKEASY("mute")
check(SpeakEasyDB.settings.triggersMuted == false, "/speakeasy mute toggles")

Triggers({ { event = "LOW_HEALTH", sceneId = "growl", options = { threshold = 30 } } })
local function Health(value) M.units.player.health = value; M.now = M.now + 20; M.Fire("UNIT_HEALTH", "player") end
sentBefore = #M.sent
Health(50)
check(#M.sent == sentBefore, "health above threshold does nothing")
Health(20)
check(#M.sent == sentBefore + 1, "dropping below threshold fires")
Health(15)
check(#M.sent == sentBefore + 1, "staying below does not fire again")
Health(60); Health(25)
check(#M.sent == sentBefore + 2, "fires again after recovering and dropping")
M.units.player.health = 100

M.units.player.health = M.Secret()
chatBefore, sentBefore = #M.chat, #M.sent
M.Fire("UNIT_HEALTH", "player")
check(#M.chat == chatBefore and #M.sent == sentBefore, "secret health skipped quietly, no error")
check(L.Play.Resolve("hp {healthPercent}") == "hp", "secret health leaves {healthPercent} blank")

-- Where health is secret, the game's own warning is the low health signal.
LowHealthFrame:Hide()
Triggers({ { event = "LOW_HEALTH", sceneId = "growl", options = { threshold = 30 } } })
sentBefore = #M.sent
LowHealthFrame:Show()
check(#M.sent == sentBefore + 1, "the game's low health warning fires the trigger")
LowHealthFrame:Show()
check(#M.sent == sentBefore + 1, "staying warned does not fire again")
M.now = M.now + 100
LowHealthFrame:Hide()
LowHealthFrame:Show()
check(#M.sent == sentBefore + 2, "the warning after clearing fires again")
LowHealthFrame:Hide()
M.units.player.health = 100

Triggers({ { event = "SPELL_CAST", sceneId = "growl", options = { spells = { { spell = "fireball" } } } } })
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 999)
check(#M.sent == sentBefore, "other spells ignored")
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(#M.sent == sentBefore + 1, "named spell fires, any case")

Triggers({ { event = "SPELL_CAST", sceneId = "growl", options = { spells = { { spell = "Flash of Light" }, { spell = "Fireball" } } } } })
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(#M.sent == sentBefore + 1, "any spell on the trigger's list fires it")

L.Db.Set().triggers = { { event = "SPELL_CAST", sceneId = "growl", options = { spell = "Fireball", item = "Wand" } } }
L.Db.Load()
local converted = L.Db.Set().triggers[1].options
check(#converted.spells == 1 and converted.spells[1].spell == "Fireball" and converted.spells[1].item == "Wand" and converted.spell == nil,
    "an old single spell trigger becomes a list of one")
chatBefore = #M.chat
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", M.Secret())
check(#M.chat == chatBefore, "secret spell id skipped quietly")

check(select(1, L.Compat.SpellOrItem("|cffffffff|Hitem:2287:0|h[Haunch of Meat]|h|r")) == "Food"
    and select(2, L.Compat.SpellOrItem("|Hitem:2287|h[Haunch of Meat]|h")) == "Haunch of Meat", "an item becomes the spell it casts")
check(L.Compat.SpellOrItem("|Hspell:133:0|h[Fireball]|h") == "Fireball", "a spell link becomes its name")
check(L.Compat.SpellOrItem("Flash of Light") == "Flash of Light", "a typed spell name is kept")

NewScene("Snack", { "Mmm, {itemName}." }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "SPELL_CAST", sceneId = "snack", options = { spells = { { spell = "Food", item = "Haunch of Meat" } } } } })
M.spells[433] = "Food"
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 433)
check(LastSent().text == "Mmm, Haunch of Meat.", "eating the item fires its trigger and fills {itemName}")

Triggers({ { event = "SPELL_CAST", sceneId = "growl", options = { spells = { { spell = "Fireball", id = 133 } } } } })
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(#M.sent == sentBefore + 1, "a spell trigger also matches by spell id")

NewScene("Legacy", { "old" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "SPELL_CAST", sceneId = "legacy", options = { spells = { { spell = "Old Spell" } } } } })
GetSpellInfo = function(id) if id == 999 then return "Old Spell" end end
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 999)
check(#M.sent == sentBefore + 1, "a spell whose name only the old API knows still fires")
GetSpellInfo = nil

print("Scenario triggers")
NewScene("Boss", { "A boss!" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "TARGET_NPC", sceneId = "boss", options = { rank = "elite", distanceMin = 30, distanceMax = 45 } } })
M.units.target = { name = "Oggleflint", classification = "elite", guid = "npc-boss", distance = 20 }
M.now = M.now + 100
sentBefore = #M.sent
L.Triggers.PollTarget()
check(#M.sent == sentBefore, "a boss inside pull range does not fire")
M.units.target.distance = 35
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 1, "a boss just outside pull range fires")
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 1, "staying at the same range does not fire again")
M.units.target.distance = 20
L.Triggers.PollTarget()
M.now = M.now + 100
M.units.target.distance = 35
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 2, "walking out of range and back in fires again")
M.units.target = nil
L.Triggers.PollTarget()

M.units.target = { name = "Oggleflint", classification = "elite", guid = "npc-boss", creatureID = 1234 }
M.closestPositions = { [1234] = 35 }
M.now = M.now + 100
sentBefore = #M.sent
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 1, "an unchecked squared distance falls back to the closest creature")
M.closestPositions = nil
M.units.target = nil
L.Triggers.PollTarget()

M.units.target = { name = "Oggleflint", classification = "elite", guid = "npc-boss", creatureID = 5678 }
M.positions = { player = { 0, 0, 1 }, target = { 0, 35, 1 } }
M.now = M.now + 100
sentBefore = #M.sent
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 1, "world positions measure the target when nothing else does")
M.positions = nil
M.units.target = nil
L.Triggers.PollTarget()

NewScene("Thrall", { "Thrall!" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "TARGET_NPC", sceneId = "thrall", options = { npc = "thrall", distanceMax = 10 } } })
M.units.target = { name = "Thrall", classification = "normal", guid = "npc-thrall", distance = 20 }
M.now = M.now + 100
sentBefore = #M.sent
L.Triggers.PollTarget()
check(#M.sent == sentBefore, "an important NPC out of reach does not fire")
M.units.target.distance = 8
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 1, "the important NPC in reach fires")

NewScene("Inn", { "An inn!" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "TARGET_NPC", sceneId = "inn", options = { npc = "Innkeeper", distanceMax = 10 } } })
M.units.target = { name = "Innkeeper Farley", classification = "normal", guid = "npc-inn", distance = 6 }
M.now = M.now + 100
sentBefore = #M.sent
L.Triggers.PollTarget()
check(#M.sent == sentBefore + 1, "an innkeeper in reach fires by part of a name")
M.units.target = nil
L.Triggers.PollTarget()

NewScene("City", { "The city!" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "ZONE_ENTER", sceneId = "city", options = { zone = "Stormwind" } } })
M.zone, M.subZone = "Elwynn Forest", "Goldshire"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
sentBefore = #M.sent
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
check(#M.sent == sentBefore + 1, "walking into the city fires")
M.Fire("ZONE_CHANGED")
check(#M.sent == sentBefore + 1, "the same zone change does not fire twice")
M.now = M.now + 100
M.subZone = "Cathedral Square"
M.Fire("ZONE_CHANGED")
check(#M.sent == sentBefore + 1, "moving between city districts does not fire again")
M.zone, M.subZone = "Elwynn Forest", "Goldshire"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
check(#M.sent == sentBefore + 2, "leaving and coming back to the city fires again")

Triggers({ { event = "ZONE_ENTER", sceneId = "city", options = { subZone = "Trade" } } })
M.zone, M.subZone = "Stormwind City", "Cathedral Square"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
sentBefore = #M.sent
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
check(#M.sent == sentBefore + 1, "a subzone filter matches part of the subzone")
M.zone, M.subZone = "Elwynn Forest", "Goldshire"

Triggers({ { event = "ZONE_ENTER", sceneId = "city", options = { zone = "Stormwind", delay = 5 } } })
M.zone, M.subZone = "Elwynn Forest", "Goldshire"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
sentBefore = #M.sent
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
check(#M.sent == sentBefore, "a delayed city trigger waits on entry")
M.now = M.now + 4
L.Triggers.PollPendingZones()
check(#M.sent == sentBefore, "a delayed city trigger is not early")
M.now = M.now + 2
L.Triggers.PollPendingZones()
check(#M.sent == sentBefore + 1, "a delayed city trigger fires after its delay")

Triggers({ { event = "ZONE_ENTER", sceneId = "city", options = { zone = "Stormwind", delay = 5 } } })
M.zone, M.subZone = "Elwynn Forest", "Goldshire"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
sentBefore = #M.sent
M.now = M.now + 2
M.zone, M.subZone = "Elwynn Forest", "Goldshire"
M.Fire("ZONE_CHANGED")
M.now = M.now + 10
L.Triggers.PollPendingZones()
check(#M.sent == sentBefore, "leaving before the delay cancels the line")

Triggers({ { event = "ZONE_ENTER", sceneId = "city", options = { zone = "Stormwind", delay = 5 } } })
M.zone, M.subZone = "Elwynn Forest", "Goldshire"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
sentBefore = #M.sent
M.now = M.now + 2
M.subZone = "Cathedral Square"
M.Fire("ZONE_CHANGED")
M.now = M.now + 4
L.Triggers.PollPendingZones()
check(#M.sent == sentBefore + 1, "a district change keeps a delayed zone trigger waiting")

Triggers({ { event = "ZONE_ENTER", sceneId = "city", options = { subZone = "Trade", delay = 5 } } })
M.zone, M.subZone = "Stormwind City", "Cathedral Square"
M.Fire("ZONE_CHANGED")
M.now = M.now + 100
M.zone, M.subZone = "Stormwind City", "Trade District"
M.Fire("ZONE_CHANGED")
sentBefore = #M.sent
M.now = M.now + 2
M.subZone = "Cathedral Square"
M.Fire("ZONE_CHANGED")
M.now = M.now + 10
L.Triggers.PollPendingZones()
check(#M.sent == sentBefore, "leaving the district before the delay cancels the line")

NewScene("Home", { "Home!" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "HEARTHSTONE_BOUND", sceneId = "home", options = { location = "Goldshire" } } })
M.bindLocation = "Stormwind City"
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("HEARTHSTONE_BOUND")
check(#M.sent == sentBefore, "binding elsewhere does not fire")
M.bindLocation = "Goldshire"
M.Fire("HEARTHSTONE_BOUND")
check(#M.sent == sentBefore + 1, "binding at the chosen inn fires")

NewScene("Pick", { "Herbs!" }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "GATHER", sceneId = "pick", options = { profession = "Herbalism" } } })
M.spells[2366] = "Herbalism"
M.spells[2575] = "Mining"
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2575)
check(#M.sent == sentBefore, "mining does not fire a herbalism trigger")
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2366)
check(#M.sent == sentBefore + 1, "herbalism fires a gathering trigger")

Triggers({ { event = "GATHER", sceneId = "pick", options = {} } })
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2575)
check(#M.sent == sentBefore + 1, "a gathering trigger with no profession catches any gather")

M.spells[99999] = "Herbalism"
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 99999)
check(#M.sent == sentBefore + 1, "a gathering rank the list does not name still gathers by name")

-- Some clients report an object cast when it is sent, before any success
-- event, and return no spell name for a rank the character has not learned.
M.spells[2578] = nil
Triggers({ { event = "GATHER", sceneId = "pick", options = { profession = "Mining" } } })
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "gather-sent", 2578)
check(#M.sent == sentBefore + 1, "an artisan mining cast fires when it is sent")
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "gather-sent", 2578)
check(#M.sent == sentBefore + 1, "the same mining cast does not fire again on success")

-- A Say or Emote gathering line is primed when the cast is sent, then the
-- release of the same click sends it, so mining needs no extra press.
Triggers({ { event = "GATHER", sceneId = "shout", options = { profession = "Mining" } } })
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SENT", "player", "Copper Vein", "gather-click", 2578)
check(#M.sent == sentBefore and L.Prime.Pending() == "hey", "a Say gathering line waits for the click release")
WorldFrame.scripts.OnMouseUp(WorldFrame, "RightButton")
check(#M.sent == sentBefore + 1 and LastSent().text == "hey", "the click release plays the gathering line")

M.now = M.now + 100
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SENT", "player", "Training Dummy", "cast-sent", 133)
check(#M.sent == sentBefore, "an ordinary cast sent does not gather")
M.Fire("UNIT_SPELLCAST_SENT", "target", "Copper Vein", "gather-other", 2578)
check(#M.sent == sentBefore, "another unit's gather does not fire")

-- Steps are estimated from your speed on foot, counted from a fresh login.
local function Walk(seconds)
    for _ = 1, seconds do
        M.now = M.now + 1
        L.Triggers.Walk(1)
    end
end
M.Fire("PLAYER_ENTERING_WORLD", true, false)
check(L.Triggers.SessionSteps() == 0, "a fresh login starts the step count at 0")
Triggers({ { event = "STEPS", sceneId = "home", options = { steps = 100, repeating = false } } })
sentBefore = #M.sent
M.speed = 7.5
Walk(19)
check(L.Triggers.SessionSteps() == 95 and #M.sent == sentBefore, "a step trigger waits for its count")
Walk(1)
check(#M.sent == sentBefore + 1, "a step trigger fires when the count is reached")
Walk(40)
check(#M.sent == sentBefore + 1, "a once per session step trigger does not fire again")

M.mounted = true
local stepsBefore = L.Triggers.SessionSteps()
Walk(30)
check(L.Triggers.SessionSteps() == stepsBefore, "riding does not count as steps")
M.mounted, M.swimming = nil, true
Walk(30)
check(L.Triggers.SessionSteps() == stepsBefore, "swimming does not count as steps")
M.swimming = nil
M.speed = 0
Walk(30)
check(L.Triggers.SessionSteps() == stepsBefore, "standing still does not count as steps")
M.speed = 7.5

Triggers({ { event = "STEPS", sceneId = "home", options = { steps = 100 } } })
check(L.Db.Set().triggers[1].options.repeating == true, "a step trigger repeats by default")
sentBefore = #M.sent
-- 300 steps so far; the next multiple of 100 fires, not the ones already passed.
check(L.Triggers.SessionSteps() == 300, "the count so far is 300 steps")
Walk(1)
check(#M.sent == sentBefore, "a new step trigger does not replay passed milestones")
Walk(19)
check(#M.sent == sentBefore + 1, "a repeating step trigger fires at the next multiple")
Walk(20)
check(#M.sent == sentBefore + 2, "a repeating step trigger fires at each multiple")

check(L.Play.Resolve("{steps} steps", {}) == "500 steps", "{steps} gives the session count")
L.Db.Load()
M.Fire("PLAYER_ENTERING_WORLD", false, true)
check(L.Triggers.SessionSteps() == 500, "a /reload keeps the step count")
M.Fire("PLAYER_ENTERING_WORLD", false, false)
check(L.Triggers.SessionSteps() == 500, "a loading screen keeps the step count")
M.Fire("PLAYER_ENTERING_WORLD", true, false)
check(L.Triggers.SessionSteps() == 0, "a fresh login resets the step count")
M.speed = nil

L.Db.Set().triggers = { { event = "STEPS", sceneId = "home", chance = 100, cooldown = 0, enabled = true,
    options = { steps = 5, repeating = false } } }
L.Db.Load()
cleaned = L.Db.Set().triggers[1].options
check(cleaned.steps == L.Db.MIN_STEPS and cleaned.repeating == false, "step options are clamped and kept")
check(L.Editors.EventText({ event = "STEPS", options = { steps = 1000 } }):find("every 1000 steps", 1, true),
    "step event text names the count")
check(L.Editors.EventText({ event = "STEPS", options = { steps = 1000, repeating = false } }):find("(1000 steps)", 1, true),
    "once per session step event text names the count")

check(L.Editors.EventText({ event = "TARGET_NPC", options = { npc = "Thrall", distanceMax = 10 } }):find("Thrall", 1, true),
    "target event text names the NPC")
check(L.Editors.EventText({ event = "GATHER", options = { profession = "Mining" } }):find("Mining", 1, true),
    "gather event text names the profession")
check(L.Editors.EventText({ event = "ZONE_ENTER", options = { zone = "Stormwind", subZone = "Trade" } }):find("Stormwind", 1, true),
    "zone event text names the zone")
check(L.Editors.EventText({ event = "ZONE_ENTER", options = { zone = "Stormwind", delay = 5 } }):find("after 5s", 1, true),
    "zone event text mentions the delay")
check(L.Editors.EventText({ event = "HEARTHSTONE_BOUND", options = { location = "Goldshire" } }):find("Goldshire", 1, true),
    "hearthstone event text names the location")

L.Db.Set().triggers = { { event = "TARGET_NPC", sceneId = "boss", chance = 100, cooldown = 0, enabled = true,
    options = { npc = "  Thrall  ", rank = "nope", distanceMin = 10, distanceMax = 5 } } }
L.Db.Load()
local cleaned = L.Db.Set().triggers[1].options
check(cleaned.npc == "Thrall" and cleaned.rank == "any" and cleaned.distanceMax == 10,
    "target options are trimmed, clamped and defaulted")

L.Db.Set().triggers = { { event = "ZONE_ENTER", sceneId = "city", chance = 100, cooldown = 0, enabled = true,
    options = { zone = "  Stormwind  ", subZone = " Trade ", delay = 500 } } }
L.Db.Load()
local zoneCleaned = L.Db.Set().triggers[1].options
check(zoneCleaned.zone == "Stormwind" and zoneCleaned.subZone == "Trade" and zoneCleaned.delay == 60,
    "zone options are trimmed and the delay is clamped")

NewScene("Open", { "open" }, { channel = "SAY", cooldown = 0 })
Triggers({ { event = "ENTER_COMBAT", sceneId = "open" } })
C_ChatInfo = { AreOutgoingAddonChatMessagesRestricted = function() return false end }
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore + 1 and LastSent().channel == "SAY" and L.Prime.Pending() == nil,
    "a client that allows addon chat sends Say trigger lines at once")

C_ChatInfo = { AreOutgoingAddonChatMessagesRestricted = function() return true end }
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore and L.Prime.Pending() == "open",
    "a client that restricts addon chat still primes Say trigger lines")
C_ChatInfo = nil
L.Prime.Clear()

Triggers({ { event = "ENTER_COMBAT", sceneId = "shout" } })
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore and L.Prime.Pending() == "hey",
    "without the API, Say trigger lines still wait for a key press")
L.Prime.Clear()

print("Trigger debugging")
SlashCmdList.SPEAKEASY("debug")
check(L.Triggers.debug, "/speakeasy debug turns debugging on")
Triggers({ { event = "SPELL_CAST", sceneId = "growl", options = { spells = { { spell = "Fireball" } } }, chance = 0 } })
chatBefore = #M.chat
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(ChatHas("1 trigger(s) match", chatBefore + 1) and ChatHas("chance roll", chatBefore + 1), "debug shows a missed chance roll")
Triggers({ { event = "SPELL_CAST", sceneId = "shout", options = { spells = { { spell = "Fireball" } } } } })
chatBefore = #M.chat
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(ChatHas("wait for your next key press", chatBefore + 1), "debug explains a Say line is waiting for a key")
L.Prime.Clear()
M.now = M.now + 100
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(#M.sent == sentBefore and L.Prime.Pending() == "hey", "the debug run primes the Say line")
chatBefore = #M.chat
keyListener.scripts.OnKeyUp(keyListener, "2")
check(#M.sent == sentBefore + 1 and ChatHas("waiting SAY line went out", chatBefore + 1),
    "debug confirms the key release sent the primed line")
M.now = M.now + 5
chatBefore = #M.chat
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(ChatHas("gap between trigger lines", chatBefore + 1), "debug explains the gap between trigger lines")
SpeakEasyDB.settings.triggersMuted = true
M.now = M.now + 100
chatBefore = #M.chat
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(ChatHas("triggers are muted", chatBefore + 1), "debug explains muted triggers")
SpeakEasyDB.settings.triggersMuted = false
SlashCmdList.SPEAKEASY("debug")
check(not L.Triggers.debug, "/speakeasy debug again turns it off")

Triggers({ { event = "EAT_DRINK", sceneId = "growl" } })
sentBefore = #M.sent
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 133)
check(#M.sent == sentBefore, "eat or drink ignores other spells")
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 430)
check(#M.sent == sentBefore + 1, "drinking fires the eat or drink trigger")
M.now = M.now + 100
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 433)
check(#M.sent == sentBefore + 2, "eating fires it too")

NewScene("Meal", { "Mmm, {itemName}." }, { channel = "PARTY", cooldown = 0 })
Triggers({ { event = "EAT_DRINK", sceneId = "meal" } })
UseAction(5)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 433)
check(LastSent().text == "Mmm, Haunch of Meat.", "{itemName} is the food used from the action bar")
M.now = M.now + 100
C_Container.UseContainerItem(0, 1)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 430)
check(LastSent().text == "Mmm, Conjured Water.", "{itemName} is the drink clicked in the bags")
M.now = M.now + 100
UseItemByName("Haunch of Meat")
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 433)
check(LastSent().text == "Mmm, Haunch of Meat.", "{itemName} is the item used with /use")
M.now = M.now + 100
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 433)
check(LastSent().text == "Mmm, .", "{itemName} is blank when no item use was seen recently")

-- A trigger switched from an item to eat or drink, with its item still saved.
L.Db.Set().triggers = { { event = "EAT_DRINK", sceneId = "meal", chance = 100, cooldown = 0, enabled = true,
    options = { spell = "Food", item = "Leg Meat" } } }
L.Db.Load()
check(L.Db.Set().triggers[1].options.item == nil and L.Db.Set().triggers[1].options.spell == nil,
    "a leftover item is dropped from a non spell trigger when loading")
M.now = M.now + 100
C_Container.UseContainerItem(0, 1)
M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 430)
check(LastSent().text == "Mmm, Conjured Water.", "eat or drink names what you drank, not an old item")

Triggers({ { event = "MOUNT", sceneId = "growl" } })
sentBefore = #M.sent
M.mounted = true
M.Fire("UNIT_AURA", "player")
M.now = M.now + 100
M.Fire("UNIT_AURA", "player")
check(#M.sent == sentBefore + 1, "mounting fires once")
M.mounted = nil

Triggers({ { event = "ENTER_COMBAT", sceneId = "empty" } })
chatBefore, sentBefore = #M.chat, #M.sent
M.Fire("PLAYER_REGEN_DISABLED")
check(#M.sent == sentBefore and #M.chat == chatBefore, "a trigger on an empty scene is skipped silently")

print("Scene buttons")
local rota = L.Db.FindScene("rota")
check(L.Macro.Pickup(rota) and M.macros[1].body == "/speakeasy rota" and M.macros[1].name == "Rota" and M.picked == 1, "drag creates the macro")
L.Macro.Pickup(rota)
check(#M.macros == 1, "dragging again reuses the macro")
L.Db.RenameScene(rota, "Rotation")
check(M.macros[1].name == "Rotation" and M.macros[1].body == "/speakeasy rota", "rename updates the macro name, body unchanged")
M.combat = true
L.Db.RenameScene(rota, "Rot3")
check(M.macros[1].name == "Rotation", "rename waits in combat")
M.combat = nil
M.Fire("PLAYER_REGEN_ENABLED")
check(M.macros[1].name == "Rot3", "rename made once combat ends")

CreateMacro("Clash", 1, "/cast Fireball")
local clash = NewScene("Clash", { "x" })
L.Macro.Pickup(clash)
check(M.macros[2].body == "/cast Fireball" and M.macros[3].body == "/speakeasy clash", "a macro of yours with the same name is left alone")

M.combat = true
check(not L.Macro.Pickup(clash), "no macro made in combat")
M.combat = nil

while #M.macros < 120 do CreateMacro("x", 1, "x") end
check(L.Macro.Pickup(NewScene("Side", { "x" })) and M.macros[121].perCharacter, "character slot used when account slots are full")
while #M.macros < 138 do CreateMacro("y", 1, "y", true) end
chatBefore = #M.chat
check(not L.Macro.Pickup(NewScene("Full", { "x" })) and ChatHas("/speakeasy full", chatBefore + 1), "full slots print the /speakeasy text")

local oldButton = NewScene("Old", { "x" })
CreateMacro("Old", 1, "/sl old")
oldButton.macroName = "Old"
M.Fire("PLAYER_LOGIN")
check(M.macros[#M.macros].body == "/speakeasy old", "an old /sl button is rewritten to /speakeasy at login")

print("Error handling")
M.sendError = "chat broke"
chatBefore = #M.chat
local okPress = pcall(Press, "solo")
check(okPress and ChatHas("chat broke", chatBefore + 1), "an error while sending is printed, not raised")
M.sendError = nil

IsMounted = function() error("api gone") end
local okEvent = pcall(M.Fire, "UNIT_AURA", "player")
check(okEvent, "an error in an event handler is contained")
IsMounted = function() return M.mounted end

local broken = NewScene("Broken", { "x" })
broken.lines = "junk"
check(pcall(Press, "broken"), "a damaged scene in memory does not raise")

check(pcall(SlashCmdList.SPEAKEASY, nil), "/speakeasy with no text does not raise")

print("Profiles")
-- input: a character name, a realm, and that character's saved data
-- output: nothing
-- Loads the saved variables as that character logging in.
local function LogIn(name, realm, characterData)
    M.units.player.name, M.realm = name, realm
    SpeakEasyCharDB = characterData
    L.Db.Load()
end
local function Named(name) return SpeakEasyDB.profiles[L.Db.FindProfile(name)] end
local function Count() local n = 0; for _ in pairs(SpeakEasyDB.profiles) do n = n + 1 end; return n end

SpeakEasyDB, SpeakEasyCharDB = nil, nil
LogIn("Aria", "Silvermoon", nil)
local ariaKey, aria = L.Db.ActiveProfile()
check(Count() == 1 and aria.name == "Aria" and aria.owner == "Aria-Silvermoon" and #aria.scenes == 4, "fresh install: a starter profile named after the character")
check(ariaKey:match("^p%d+$") and SpeakEasyCharDB.profile == ariaKey and L.Db.Set() == aria, "the character points at the profile's key")
LogIn("Bryn", "Silvermoon", nil)
check(Count() == 2 and L.Db.ActiveProfile() ~= ariaKey and Named("Bryn").owner == "Bryn-Silvermoon", "a new character gets its own starter profile")
LogIn("Aria", "Argent Dawn", nil)
check(Named("Aria - Argent Dawn") ~= nil, "a name taken on another realm adds the realm")
L.Db.NewProfile("Fern")
L.Db.NewProfile("Fern - Silvermoon")
LogIn("Fern", "Silvermoon", nil)
check(L.Db.Set().name == "Fern - Silvermoon 2", "with the name and realm name taken by your profiles, a number is added")
LogIn("Aria", string.rep("R", 30), nil)
check(#L.Db.Set().name <= 32 and L.Db.Set().owner == "Aria-" .. string.rep("R", 30), "a long realm is cut to fit 32 characters: " .. L.Db.Set().name)
local countBefore = Count()
LogIn("Aria", "Silvermoon", { profile = ariaKey })
check(L.Db.ActiveProfile() == ariaKey and Count() == countBefore, "logging in again keeps the same profile")

-- 1.1 data
local old = { { name = "Hail", id = "hail", lines = { { text = "Hail!" } } } }
SpeakEasyDB = { scenes = old, triggers = { { event = "DEATH", sceneId = "hail" } },
    wheelPages = { { "hail", icons = { 132147 } } }, settings = { wheelScale = 1.5 } }
LogIn("Aria", "Silvermoon", { useOwn = false })
local account = Named("Account Wide")
check(account and account.owner == nil and account.scenes[1].id == "hail" and #account.triggers == 1 and account.wheelPages[1].icons[1] == 132147,
    "1.1 account set becomes Account Wide with its scenes, triggers, pages and icons")
check(L.Db.Set() == account and Count() == 1, "a 1.1 character on the shared set stays on it")
check(SpeakEasyDB.scenes == old and SpeakEasyDB.settings.wheelScale == 1.5, "1.1 keys left for going back, settings kept")
L.Db.RenameProfile(SpeakEasyDB.accountKey, "Shared")
LogIn("Eli", "Silvermoon", { useOwn = false })
check(L.Db.Set().name == "Shared", "a 1.1 character finds the shared set after it was renamed")
L.Db.RenameProfile(SpeakEasyDB.accountKey, "Account Wide")
LogIn("Bryn", "Silvermoon", { useOwn = true, scenes = { { name = "Grr", id = "grr" } }, triggers = {} })
check(L.Db.Set().name == "Bryn" and L.Db.Set().owner == "Bryn-Silvermoon" and L.Db.Set().scenes[1].id == "grr", "a 1.1 character's own set becomes a profile named after it")
LogIn("Cato", "Silvermoon", { useOwn = false, scenes = { { name = "Old", id = "old" } } })
check(L.Db.Set() == Named("Account Wide") and Named("Cato").scenes[1].id == "old", "an unused 1.1 character set is kept as a profile")
LogIn("Dara", "Silvermoon", {})
check(L.Db.Set().name == "Dara" and #L.Db.Set().scenes == 4, "a character that never ran 1.1 gets a starter profile")
L.Db.Load()
check(Named("Account Wide").scenes[1].id == "hail", "a second load doesn't migrate again")
SpeakEasyDB = { scenes = "junk", triggers = { { event = "DEATH", sceneId = "x" } } }
LogIn("Aria", "Silvermoon", { useOwn = false })
check(#Named("Account Wide").scenes == 4 and #Named("Account Wide").triggers == 1, "damaged 1.1 scenes give the starter scenes, triggers kept")
check(Named("Account Wide").wheelPages[1][1] == "greeting", "and the starter wheel")

-- Names, new, rename, delete
SpeakEasyDB, SpeakEasyCharDB = nil, nil
LogIn("Aria", "Silvermoon", nil)
local startKey = L.Db.ActiveProfile()
check(L.Db.NewProfile("  ") == nil and select(2, L.Db.NewProfile("aria")) == L.Text.ERR_PROFILE_TAKEN
    and select(2, L.Db.NewProfile(string.rep("x", 33))) == L.Text.ERR_NAME_LONG, "empty, taken (any case) and long names refused")
local tavernKey = L.Db.NewProfile("Tavern Night")
check(L.Db.ActiveProfile() == tavernKey and #L.Db.Set().scenes == 4 and L.Db.Set().owner == nil, "New copies the active profile and switches to it")
L.Db.AddScene("Only Tavern")
check(#SpeakEasyDB.profiles[startKey].scenes == 4, "changes stay off the profile it was copied from")
local duplicateKey = L.Db.DuplicateProfile(startKey, "Healer Copy")
check(duplicateKey ~= startKey and L.Db.ActiveProfile() == duplicateKey and L.Db.Set().name == "Healer Copy",
    "Duplicate copies the chosen profile and switches to it")
check(#L.Db.Set().scenes == #SpeakEasyDB.profiles[startKey].scenes, "the copy starts with the same scenes")
L.Db.AddScene("Only Copy")
check(#SpeakEasyDB.profiles[startKey].scenes == #L.Db.Set().scenes - 1, "changes stay off the duplicated profile")
check(select(2, L.Db.DuplicateProfile(startKey, "Tavern Night")) == L.Text.ERR_PROFILE_TAKEN,
    "duplicate refuses a taken name")
L.Db.UseProfile(tavernKey)
check(L.Db.DeleteProfile(duplicateKey), "the duplicated profile can be deleted")
check(L.Db.RenameProfile(startKey, "aria") and SpeakEasyDB.profiles[startKey].name == "aria", "a profile can take its own name in another case")
check(L.Db.RenameProfile(startKey, "Healer") and select(2, L.Db.RenameProfile(startKey, "Tavern Night")) == L.Text.ERR_PROFILE_TAKEN, "rename refuses another profile's name")
check(select(2, L.Db.DeleteProfile(tavernKey)) == L.Text.ERR_PROFILE_ACTIVE, "the active profile can't be deleted")
L.Db.UseProfile(startKey)
check(L.Db.Set().name == "Healer", "switching profile")
LogIn("Bryn", "Silvermoon", { profile = startKey })
check(L.Db.Set().name == "Healer", "a renamed profile keeps its key, so another character on it still uses it")
LogIn("Aria", "Silvermoon", { profile = startKey })
check(L.Db.DeleteProfile(tavernKey) and SpeakEasyDB.profiles[tavernKey] == nil, "another profile can be deleted")
check(L.Db.NewProfile("Later") ~= tavernKey, "a deleted profile's key is never handed out again")
L.Db.UseProfile(startKey)
L.Db.Load()
local laterKey = L.Db.NewProfile("Later 2")
L.Db.UseProfile(startKey)
L.Db.DeleteProfile(laterKey)
L.Db.Load()
check(L.Db.NewProfile("Later 3") ~= laterKey, "not even the highest key, after a reload")
L.Db.UseProfile(startKey)
local chatAt = #M.chat
LogIn("Aria", "Silvermoon", { profile = tavernKey })
check(L.Db.ActiveProfile() == startKey and ChatHas("Healer", chatAt + 1), "a deleted profile falls back to the character's own, by owner, and says so")
L.Db.NewProfile("Spare")
SpeakEasyDB.profiles[startKey] = nil
LogIn("Aria", "Silvermoon", { profile = startKey })
check(L.Db.Set().owner == "Aria-Silvermoon" and #L.Db.Set().scenes == 4, "with no profile of its own left, a new starter one is made")

-- Scene buttons
local combatKey = L.Db.ActiveProfile()
L.Db.NewProfile("Other")
L.Db.UseProfile(combatKey)
local sentAt = #M.sent
Press("combat")
check(#M.sent == sentAt + 1, "a scene button plays from the active profile")
local otherScene = SpeakEasyDB.profiles[L.Db.FindProfile("Other")].scenes[1]
otherScene.macroName = "Greeting"
M.macros[#M.macros + 1] = { name = "Greeting", icon = 1, body = "/sl greeting" }
L.Macro.UpdateAll()
check(M.macros[#M.macros].body == "/speakeasy greeting", "scene buttons of every profile are brought up to date")

print("Wheel icons")
L.Db.SetWheelSlot(1, 2, "emote:DANCE")
L.Db.SetWheelIcon(1, 2, 136243)
check(L.Db.WheelPages()[1].icons[2] == 136243, "a slot keeps the icon chosen for it")
L.Db.SetWheelSlot(1, 2, "emote:DANCE")
check(L.Db.WheelPages()[1].icons[2] == 136243, "setting the same slot value keeps its icon")
L.Db.SetWheelSlot(1, 2, "emote:WAVE")
check(L.Db.WheelPages()[1].icons[2] == nil, "changing what a slot holds drops its icon")
L.Db.SetWheelIcon(1, 2, 136243)
L.Db.SetWheelIcon(1, 2, nil)
check(L.Db.WheelPages()[1].icons[2] == nil, "the usual icon can be put back")
L.Db.SetWheelIcon(1, 99, 136243)
L.Db.SetWheelIcon(99, 1, 136243)
check(L.Db.WheelPages()[1].icons[99] == nil, "a slot or page that doesn't exist is ignored")
L.Db.SetWheelPageCount(2)
L.Db.SetWheelIcon(2, 1, 136243)
check(L.Db.WheelPages()[2].icons[1] == 136243, "a page added later takes icons too")
L.Db.SetWheelPageCount(1)

L.Db.Set().wheelPages = {
    { "greeting", "", "emote:DANCE", "tavern", icons = { 132147, 136243, "Interface\\Icons\\Spell_Fire", {} } },
    { "greeting", icons = "junk" },
    { "greeting" },
}
L.Db.Load()
local cleanedPages = L.Db.Set().wheelPages
check(cleanedPages[1].icons[1] == 132147 and cleanedPages[1].icons[3] == "Interface\\Icons\\Spell_Fire", "saved icons kept, by id or path")
check(cleanedPages[1].icons[2] == nil and cleanedPages[1].icons[4] == nil, "icons on empty slots and of the wrong type dropped")
check(type(cleanedPages[2].icons) == "table" and type(cleanedPages[3].icons) == "table", "pages with bad or no icons repaired, as from an older version")

print("Class scenes")
local home = L.Db.ActiveProfile()
L.Db.NewProfile("Class Scenes")
local classSet = L.Db.Set()
check(classSet.classScenes.PALADIN == nil and #classSet.scenes == 4, "class scenes start off")
check(L.Db.InstallClassScenes() and #classSet.scenes == 7, "three scenes copied for the class")
local classSpells = L.Db.FindScene("Paladin Spells")
check(classSpells and classSpells.premade == "PALADIN" and #classSpells.lines == 3, "the spell scene arrives with its lines")
check(L.Db.InstallClassScenes() and #classSet.scenes == 7, "installing again adds nothing")
L.Db.SaveLine(classSpells, 1, { text = "Mine now" })
local classQuests = L.Db.FindScene("Paladin Class Quests")
L.Db.SaveTrigger(nil, { event = "ENTER_COMBAT", sceneId = classQuests.id })
L.Db.RemoveClassScenes()
check(L.Db.FindScene("Paladin Spells") and L.Db.FindScene("Paladin Class Quests")
    and not L.Db.FindScene("Paladin Encounters"),
    "edited and trigger-used copies stay, untouched copies go")
check(not classSet.classScenes.PALADIN, "the class scenes are off")
check(L.Db.InstallClassScenes() and #classSet.scenes == 7, "turning them back on restores only the missing scenes")
check(L.Db.RemoveClassScenes() and #classSet.scenes == 6, "the restored copies can be removed again")
L.Db.UseProfile(home)
check(L.Db.DeleteProfile(L.Db.FindProfile("Class Scenes")), "the class scenes test profile is deleted")

print(M.failures == 0 and "ALL PASSED" or (M.failures .. " FAILED"))

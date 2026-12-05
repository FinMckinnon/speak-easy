-- Main window, line editor, trigger editor, the scene button and the wheel,
-- driven through the real AceGUI widgets on the mock client.
-- Run from the addon folder: node tests/run.js tests/ui.lua .
local M, F, L = dofile("tests/real.lua")

-- A clock that moves a millisecond per look, so reading spell names takes
-- many frames here, as it does in the game, and the loading cover can be seen.
local clock = 0
debugprofilestop = function()
    clock = clock + 1
    return clock
end
local check, Find, OfType, Shows, TextOf = M.check, M.Find, M.OfType, M.Shows, M.TextOf

local function Labelled(text)
    return function(w) return type(w.label) == "table" and w.label.text == text end
end
local function Entries(dropdown) return #dropdown.pullout.items end

-- The searchable picker: open it, type, read the visible rows, click one.
local function OpenPicker(picker) picker.field.scripts.OnClick(picker.field) end
local function Search(text) SpeakEasyPickerList.search:SetText(text); SpeakEasyPickerList.search.scripts.OnTextChanged(SpeakEasyPickerList.search) end
local function Rows()
    local shown = {}
    for _, row in ipairs(SpeakEasyPickerList.rows) do
        if row.shown then shown[#shown + 1] = row end
    end
    return shown
end

print("Window")
SlashCmdList.SPEAKEASY("")
F.Settle()
check(L.Window.IsOpen(), "/speakeasy opens the window")
local window = SpeakEasyWindow.obj
check(window.type == "SpeakEasyWindow" and UISpecialFrames[1] == "SpeakEasyWindow", "our window, closed by Escape")
check(SpeakEasyMinimapButton ~= nil, "minimap button made at login")

local tabs = window.children[1]
check(tabs.type == "SpeakEasyTabs" and #tabs.tabList == 5 and tabs.tabList[1].value == "wheel" and tabs.tabList[2].value == "scenes",
    "Emote Wheel first, then Scenes, Triggers and Settings")
check(tabs.selected == "wheel" and window.title.text == "SpeakEasy", "opens on the Emote Wheel under the new name")
check(not SpeakEasyDragButton.shown and #Find(window, Shows(L.Text.BUTTON_TEST_LINE)) == 0, "no drag button or footer away from Scenes")
tabs:SelectTab("scenes")
F.Settle()
check(SpeakEasyDragButton.shown and #Find(tabs, Shows(L.Text.BUTTON_TEST_LINE)) == 1, "the Scenes tab shows the footer and drag button")
local function Detail() return tabs.children[3] end
local rows = Find(tabs, OfType("SpeakEasyRow"))
check(#rows == 4 + 4, "4 scenes and the first scene's 4 lines listed")
check(rows[1].selected and rows[1].secondary.text == "4 lines", "first scene selected, with its line count")

rows[3]:Fire("OnClick")
check(L.Window.SelectedScene().id == "combat", "clicking a scene selects it")
check(#Find(window, Shows("Drag Combat to a bar")) == 1, "footer names the selected scene")
check(#Find(Detail(), Shows("Combat")) == 1, "the scene's name heads the detail")

local lineRows = Find(Detail(), OfType("SpeakEasyRow"))
lineRows[2]:Fire("OnClick")
check(lineRows[2].selected and not lineRows[1].selected, "clicking a line selects it in place")
check(Find(Detail(), OfType("SpeakEasyRow"))[2] == lineRows[2], "selecting a line rebuilds nothing")
lineRows[2]:Fire("OnDoubleClick")
check(_G.SpeakEasyLineEditor ~= nil, "double clicking a line opens the editor")
L.Editors.CloseAll()

lineRows = Find(Detail(), OfType("SpeakEasyRow"))
lineRows[1]:Fire("OnToggle", false)
check(L.Db.FindScene("combat").lines[1].enabled == false, "a line's box turns it off")
lineRows = Find(Detail(), OfType("SpeakEasyRow"))
check(lineRows[1].muted and lineRows[1].toggleValue == false, "an off line shows greyed")
lineRows[1]:Fire("OnToggle", true)

check(#Find(tabs, Shows("Up")) == 0 and #Find(tabs, Shows("Down")) == 0, "no Up or Down buttons")
local lineTotal = #L.Db.FindScene("combat").lines
lineRows = Find(Detail(), OfType("SpeakEasyRow"))
lineRows[2].actionButtons[1].scripts.OnClick(lineRows[2].actionButtons[1])
check(_G.SpeakEasyLineEditor ~= nil, "a line's Edit opens it")
L.Editors.CloseAll()
lineRows[4].actionButtons[2].scripts.OnClick(lineRows[4].actionButtons[2])
check(#L.Db.FindScene("combat").lines == lineTotal - 1, "a line's Delete removes it")
L.Db.SaveLine(L.Db.FindScene("combat"), nil, { text = "Stand and fight!" })
tabs:SelectTab("scenes")

print("Icon")
local icon = Find(Detail(), OfType("Icon"))[1]
icon:Fire("OnClick")
local cells = SpeakEasyIconGrid and SpeakEasyIconGrid.buttons or {}
check(#cells == 54 and cells[1].shown and cells[1].icon.texture == L.Compat.MacroIcons()[1], "clicking the scene's icon opens the icon picker with icons")
check(cells[#L.Compat.MacroIcons() + 1].shown == false, "cells past the last icon are hidden")
local widgetsBefore = #F.regions
SpeakEasyIconGrid.scripts.OnMouseWheel(SpeakEasyIconGrid, -1)
check(#F.regions == widgetsBefore, "turning the page makes no new frames")
local iconSearch = Find(SpeakEasyIconPicker.obj, Labelled(L.Text.LABEL_ICON_SEARCH))[1]
iconSearch:Fire("OnTextChanged", "hammer")
check(SpeakEasyIconGrid.loading.shown and SpeakEasyIconGrid.loading.text.text:find("Reading spell names", 1, true),
    "searching before the names are read shows the loading cover")
check(#SpeakEasyIconGrid.preload == #SpeakEasyIconGrid.buttons, "a hidden texture per icon preloads the next page")
debugprofilestop = function() return 0 end
F.Tick()
check(not SpeakEasyIconGrid.loading.shown and SpeakEasyIconGrid.buttons[1].value == 135963,
    "once read, the cover goes and the results show")
iconSearch:Fire("OnTextChanged", "Fireball")
check(cells[1].value == 135812 and cells[1].name == "Fireball" and not cells[2].shown, "searching a spell's name finds its icon")
cells[1].scripts.OnEnter(cells[1])
check(GameTooltip.text == "Fireball", "hovering an icon shows its name")
iconSearch:Fire("OnTextChanged", "|cff71d5ff|Hspell:133:0|h[Fireball]|h|r")
check(cells[1].value == 135812, "a shift-clicked spell finds its icon")
F.Settle()
check(#L.Compat.SearchIcons("of") == 1, "an icon whose two names both match is listed once")
check(#L.Compat.SearchIcons("hammer\1") == 0 and #L.Compat.SearchIcons("") == 0, "odd or empty searches find nothing")
check(L.Compat.SearchIcons("ce")[1] == 135903 and L.Compat.SearchIcons("ce")[2] == 135963, "results come sorted by name: Denounce before Hammer")
check(#L.Compat.SearchIcons("e") == 0, "one letter does not search")
iconSearch:Fire("OnTextChanged", "hammer")
check(cells[1].value == 135963 and not cells[2].shown, "searching part of a name finds icons spells with that name use")
cells[1].scripts.OnEnter(cells[1])
check(GameTooltip.text == "Hammer of Justice", "hovering shows the icon's readable name")
local name, also = L.Compat.IconName(135963)
check(name == "Hammer of Justice" and also == "Hammer of Wrath", "other spells with the same icon are listed too")
check(L.Compat.IconName(136243) == L.Text.ICON_UNNAMED, "an icon no spell uses says it has no name")
iconSearch:Fire("OnTextChanged", "zzz")
check(not cells[1].shown and #Find(SpeakEasyIconPicker.obj, Shows(L.Text.ICON_NONE)) == 1, "no match says so instead of a blank grid")
iconSearch:Fire("OnTextChanged", "")
check(cells[1].value == L.Compat.MacroIcons()[1], "clearing the search shows every icon again")
L.Macro.Pickup(L.Db.FindScene("combat"))
local macro = M.macros[#M.macros]
cells[2].scripts.OnClick(cells[2])
check(L.Db.FindScene("combat").icon == L.Compat.MacroIcons()[2] and macro.icon == L.Compat.MacroIcons()[2], "choosing an icon sets the scene's and its macro's icon")
check(_G.SpeakEasyIconPicker == nil, "the picker closes after choosing")
icon = Find(Detail(), OfType("Icon"))[1]
icon:Fire("OnClick")
Find(SpeakEasyIconPicker.obj, Labelled(L.Text.LABEL_ICON_SEARCH))[1]:Fire("OnEnterPressed", "132147")
check(L.Db.FindScene("combat").icon == 132147, "an icon id typed in is used")

tabs:SelectTab("scenes")
check(#Find(tabs, Shows(L.Text.LABEL_ENABLED)) == 1, "the Scenes tab still builds on the shared set")
Find(tabs, OfType("SpeakEasyRow"))[3]:Fire("OnClick")

for _, tab in ipairs({ "wheel", "triggers", "hotkeys", "profiles", "scenes" }) do
    local ok, err = pcall(tabs.SelectTab, tabs, tab)
    check(ok, "tab " .. tab .. " builds " .. tostring(err or ""))
end
check(#F.errors == 0, "AceGUI raised no errors " .. table.concat(F.errors, "; "))

print("Profiles tab")
local function ProfileButton(text) return Find(tabs, Shows(text))[1] end
local function ProfileRow(name) for _, row in ipairs(Find(tabs, OfType("SpeakEasyRow"))) do if TextOf(row) == name then return row end end end
local startKey, startProfile = L.Db.ActiveProfile()
L.Window.Open("scenes")
Find(Detail(), OfType("Icon"))[1]:Fire("OnClick")
L.Editors.Line(L.Db.Set().scenes[1], 1)
tabs:SelectTab("profiles")
check(ProfileRow("Aria") and ProfileRow("Aria").secondary.text == L.Text.PROFILE_ACTIVE, "the active profile is listed and marked")
check(ProfileButton(L.Text.BUTTON_DELETE_PROFILE).disabled, "the active profile can't be deleted")
ProfileButton(L.Text.BUTTON_NEW_PROFILE):Fire("OnClick")
local dialog = { editBox = M.Region("EditBox") }
dialog.editBox:SetText("Tavern Night")
StaticPopupDialogs.SPEAKEASY_PROMPT.OnAccept(dialog)
local tavernKey, tavern = L.Db.ActiveProfile()
check(tavern.name == "Tavern Night" and #tavern.scenes == #startProfile.scenes and tavern ~= startProfile, "New copies the active profile and switches to it")
check(_G.SpeakEasyLineEditor == nil and _G.SpeakEasyIconPicker == nil, "editors holding the old profile's scenes close")
check(tabs.selected == "profiles" and ProfileRow("Tavern Night").secondary.text == L.Text.PROFILE_ACTIVE, "the tab stays open and marks the new profile")
L.Db.AddScene("Only Tavern")
check(L.Db.FindScene("Only Tavern") ~= nil and #startProfile.scenes == #tavern.scenes - 1, "changes stay off the profile copied from")
ProfileButton(L.Text.BUTTON_DUPLICATE_PROFILE):Fire("OnClick")
dialog.editBox:SetText("Tavern Copy")
StaticPopupDialogs.SPEAKEASY_PROMPT.OnAccept(dialog)
local copyKey, copyProfile = L.Db.ActiveProfile()
check(copyProfile.name == "Tavern Copy" and copyProfile.scenes ~= tavern.scenes, "Duplicate copies the selected profile")
check(#copyProfile.scenes == #tavern.scenes and copyKey ~= tavernKey, "Duplicate starts with the same scenes")
ProfileRow("Tavern Night"):Fire("OnClick")
ProfileButton(L.Text.BUTTON_USE_PROFILE):Fire("OnClick")
check(L.Db.ActiveProfile() == tavernKey, "the duplicated profile can be left again")
ProfileButton(L.Text.BUTTON_NEW_PROFILE):Fire("OnClick")
local chatAt = #M.chat
dialog.editBox:SetText("aria")
StaticPopupDialogs.SPEAKEASY_PROMPT.OnAccept(dialog)
check(M.chat[chatAt + 1] and M.chat[chatAt + 1]:find(L.Text.ERR_PROFILE_TAKEN, 1, true) and L.Db.ActiveProfile() == tavernKey, "a taken name is refused in chat")
ProfileRow("Aria"):Fire("OnClick")
check(not ProfileButton(L.Text.BUTTON_DELETE_PROFILE).disabled, "another profile can be deleted")
ProfileButton(L.Text.BUTTON_RENAME_PROFILE):Fire("OnClick")
dialog.editBox:SetText("Healer")
StaticPopupDialogs.SPEAKEASY_PROMPT.OnAccept(dialog)
check(startProfile.name == "Healer" and ProfileRow("Healer") ~= nil, "Rename renames the selected profile")
L.Window.Open("scenes")
Find(tabs, OfType("SpeakEasyRow"))[3]:Fire("OnClick")
L.Editors.Line(L.Db.Set().scenes[1], 1)
tabs:SelectTab("profiles")
check(ProfileRow("Tavern Night").selected and not ProfileRow("Healer").selected, "coming back to the tab selects the active profile")
check(ProfileButton(L.Text.BUTTON_USE_PROFILE).disabled, "Use is off for the profile already in use")
ProfileRow("Healer"):Fire("OnClick")
check(not ProfileButton(L.Text.BUTTON_USE_PROFILE).disabled, "Use is on for another profile")
ProfileButton(L.Text.BUTTON_USE_PROFILE):Fire("OnClick")
check(L.Db.ActiveProfile() == startKey and not L.Db.FindScene("Only Tavern"), "Use switches to the selected profile")
check(_G.SpeakEasyLineEditor == nil and L.Window.SelectedScene() == L.Db.Set().scenes[1], "Use closes editors and starts on the new profile's first scene")
ProfileRow("Tavern Night"):Fire("OnClick")
ProfileButton(L.Text.BUTTON_RENAME_PROFILE):Fire("OnClick")
ProfileRow("Healer"):Fire("OnClick")
dialog.editBox:SetText("Tank")
StaticPopupDialogs.SPEAKEASY_PROMPT.OnAccept(dialog)
check(ProfileRow("Tank") and ProfileRow("Healer"), "Rename renames the profile it was opened on, whatever is selected since")
L.Db.RenameProfile(tavernKey, "Tavern Night")
tabs:SelectTab("scenes")
tabs:SelectTab("profiles")
ProfileRow("Tavern Night"):Fire("OnClick")
ProfileButton(L.Text.BUTTON_DELETE_PROFILE):Fire("OnClick")
check(M.popups[#M.popups].id == "SPEAKEASY_CONFIRM" and M.popups[#M.popups].arg == "Tavern Night", "Delete asks first")
StaticPopupDialogs.SPEAKEASY_CONFIRM.OnAccept()
check(SpeakEasyDB.profiles[tavernKey] == nil and not ProfileRow("Tavern Night"), "confirmed delete removes it")
L.Db.RenameProfile(startKey, "Aria")
tabs:SelectTab("scenes")
Find(tabs, OfType("SpeakEasyRow"))[3]:Fire("OnClick")

print("Line editor")
local combat = L.Db.FindScene("combat")
local editor = L.Editors.Line(combat, nil)
local box = Find(editor, OfType("MultiLineEditBox"))[1]
local labels = Find(editor, OfType("Label"))
local counter, warning, preview = labels[1], labels[2], labels[3]
local save = Find(editor, Shows("Save"))[1]
local function Type(text) box:SetText(text); box:Fire("OnTextChanged", text) end

Type("Hello {zone}")
check(counter.label.text == "12 / 255" and counter.label.textColor[1] < 0.9, "live counter, quiet colour")
check(preview.label.text:find("Hello Elwynn Forest", 1, true) ~= nil, "preview fills in variables")
check(save.disabled == false and save.look == "primary", "save is the primary action and enabled")
Type(string.rep("a", 256))
check(counter.label.textColor[1] > 0.9 and save.disabled == true, "counter red and save blocked over 255")
Type("{bogus} hi")
check(warning.label.text:find("{bogus}", 1, true) and preview.label.text:find("ff4040", 1, true), "unknown variable highlighted")
Type("")
check(save.disabled == true, "empty line with no emote can't be saved")

local insert = Find(editor, Labelled(L.Text.LABEL_INSERT))[1]
check(Entries(insert) == #L.Play.VARIABLES and insert.list.zone:find("Elwynn Forest", 1, true), "variable menu shows live examples")
insert:Fire("OnValueChanged", "targetName")
check(box:GetText() == "{targetName}" and insert.value == nil, "variable inserted at the cursor")

local emote = Find(editor, Labelled(L.Text.LABEL_EMOTE))[1]
check(emote.type == "SpeakEasyPicker" and emote.text.text == L.Text.NONE, "the emote is a searchable picker showing none")
OpenPicker(emote)
check(SpeakEasyPickerList.shown and #Rows() == 7, "clicking it opens the list of none and every emote")
Search("da")
check(#Rows() == 1 and Rows()[1].text.text == "Dance", "typing filters the list as you go")
Search("zzz")
check(#Rows() == 0 and SpeakEasyPickerList.empty.shown, "no match says so")
Search("dan")
SpeakEasyPickerList.search.scripts.OnEnterPressed(SpeakEasyPickerList.search)
check(not SpeakEasyPickerList.shown and emote.value == "DANCE" and emote.text.text == "Dance", "Enter picks the top match and closes the list")

local lineCount = #combat.lines
Type("Have at you\n")
check(#combat.lines == lineCount + 1 and combat.lines[lineCount + 1].text == "Have at you", "Enter saves the line")
check(combat.lines[lineCount + 1].emote == "DANCE", "chosen emote saved")
check(_G.SpeakEasyLineEditor == nil, "editor closed after saving")

editor = L.Editors.Line(combat, 1)
Find(editor, Shows("Cancel"))[1]:Fire("OnClick")
check(_G.SpeakEasyLineEditor == nil and combat.lines[1].text == "For {zone}!", "Cancel leaves the line alone")

print("Trigger editor")
local triggerCount = #L.Db.Set().triggers
local triggerEditor = L.Editors.Trigger(nil)
Find(triggerEditor, Labelled(L.Text.LABEL_EVENT))[1]:Fire("OnValueChanged", "SPELL_CAST")
local function SpellBox() return Find(triggerEditor, Labelled(L.Text.LABEL_SPELL))[1] end
local function SpellRows() return Find(triggerEditor, OfType("SpeakEasyRow")) end
check(SpellBox() ~= nil and #SpellRows() == 0, "spell box shown for the spell event, list empty")
Find(triggerEditor, Shows("Save"))[1]:Fire("OnClick")
check(#L.Db.Set().triggers == triggerCount, "spell trigger without a spell not saved")
SpellBox():Fire("OnTextChanged", "|cffffffff|Hitem:2287:0|h[Haunch of Meat]|h|r")
F.Tick()
check(#SpellRows() == 1 and M.TextOf(SpellRows()[1]) == "Haunch of Meat" and SpellRows()[1].secondary.text == "casts Food",
    "a shift-clicked item joins the list, showing the spell it casts")
SpellBox():Fire("OnTextChanged", "|cff71d5ff|Hspell:133:0|h[Fireball]|h|r")
F.Tick()
SpellBox():Fire("OnEnterPressed", "Flash of Light")
F.Tick()
check(#SpellRows() == 3, "shift-clicked spells and typed names add up in the list")
SpellBox():Fire("OnTextChanged", "|cff71d5ff|Hspell:133:0|h[Fireball]|h|r")
F.Tick()
check(#SpellRows() == 3, "the same spell is not added twice")
SpellRows()[1].actionButtons[1].scripts.OnClick(SpellRows()[1].actionButtons[1])
F.Tick()
check(#SpellRows() == 2, "Remove takes an entry off the list")
Find(triggerEditor, Shows("Save"))[1]:Fire("OnClick")
local saved = L.Db.Set().triggers[#L.Db.Set().triggers]
check(#L.Db.Set().triggers == triggerCount + 1 and #saved.options.spells == 2 and saved.options.spells[1].spell == "Fireball" and saved.chance == 30,
    "trigger saved with its list and defaults")
check(L.Editors.EventText(saved):find("and 1 more", 1, true) ~= nil, "the trigger row says how many more spells it watches")

print("Scenario trigger editor")
local scenarioCount = #L.Db.Set().triggers
local targetEditor = L.Editors.Trigger(nil)
Find(targetEditor, Labelled(L.Text.LABEL_EVENT))[1]:Fire("OnValueChanged", "TARGET_NPC")
local npcBox = Find(targetEditor, Labelled(L.Text.LABEL_NPC))[1]
check(npcBox ~= nil and Find(targetEditor, Labelled(L.Text.LABEL_NPC_RANK))[1] ~= nil
    and Find(targetEditor, Labelled(L.Text.LABEL_DISTANCE_MIN))[1] ~= nil
    and Find(targetEditor, Labelled(L.Text.LABEL_DISTANCE_MAX))[1] ~= nil,
    "the target event offers a name, a rank and a distance band")
npcBox:Fire("OnTextChanged", "Thrall")
Find(targetEditor, Labelled(L.Text.LABEL_NPC_RANK))[1]:Fire("OnValueChanged", "elite")
Find(targetEditor, Labelled(L.Text.LABEL_DISTANCE_MAX))[1]:Fire("OnValueChanged", 10)
Find(targetEditor, Shows("Save"))[1]:Fire("OnClick")
local targetSaved = L.Db.Set().triggers[#L.Db.Set().triggers]
check(#L.Db.Set().triggers == scenarioCount + 1 and targetSaved.options.npc == "Thrall"
    and targetSaved.options.rank == "elite" and targetSaved.options.distanceMax == 10,
    "the target trigger saves its name, rank and range")

local zoneEditor = L.Editors.Trigger(nil)
Find(zoneEditor, Labelled(L.Text.LABEL_EVENT))[1]:Fire("OnValueChanged", "ZONE_ENTER")
Find(zoneEditor, Labelled(L.Text.LABEL_ZONE))[1]:Fire("OnTextChanged", "Stormwind")
Find(zoneEditor, Labelled(L.Text.LABEL_SUBZONE))[1]:Fire("OnTextChanged", "Trade")
local delaySlider = Find(zoneEditor, Labelled(L.Text.LABEL_ZONE_DELAY))[1]
check(delaySlider ~= nil, "the zone event offers a delay")
delaySlider:Fire("OnValueChanged", 6)
Find(zoneEditor, Shows("Save"))[1]:Fire("OnClick")
local zoneSaved = L.Db.Set().triggers[#L.Db.Set().triggers]
check(zoneSaved.options.zone == "Stormwind" and zoneSaved.options.subZone == "Trade"
    and zoneSaved.options.delay == 6, "the zone trigger saves its zone, subzone and delay")

local gatherEditor = L.Editors.Trigger(nil)
Find(gatherEditor, Labelled(L.Text.LABEL_EVENT))[1]:Fire("OnValueChanged", "GATHER")
Find(gatherEditor, Labelled(L.Text.LABEL_PROFESSION))[1]:Fire("OnValueChanged", "Mining")
Find(gatherEditor, Shows("Save"))[1]:Fire("OnClick")
local gatherSaved = L.Db.Set().triggers[#L.Db.Set().triggers]
check(gatherSaved.options.profession == "Mining", "the gather trigger saves its profession")

local stepsEditor = L.Editors.Trigger(nil)
Find(stepsEditor, Labelled(L.Text.LABEL_EVENT))[1]:Fire("OnValueChanged", "STEPS")
local stepsSlider = Find(stepsEditor, Labelled(L.Text.LABEL_STEPS))[1]
check(stepsSlider ~= nil, "the steps event offers a step count")
stepsSlider:Fire("OnValueChanged", 5000)
local repeatToggle = Find(stepsEditor, function(w)
    return w.type == "CheckBox" and w.text and w.text.text == L.Text.LABEL_STEPS_REPEAT
end)[1]
check(repeatToggle ~= nil and repeatToggle.checked, "the steps event repeats by default")
repeatToggle:SetValue(false)
repeatToggle:Fire("OnValueChanged", false)
Find(stepsEditor, Shows("Save"))[1]:Fire("OnClick")
local stepsSaved = L.Db.Set().triggers[#L.Db.Set().triggers]
check(stepsSaved.event == "STEPS" and stepsSaved.options.steps == 5000 and stepsSaved.options.repeating == false,
    "the steps trigger saves its count and whether it repeats")

local bindEditor = L.Editors.Trigger(nil)
Find(bindEditor, Labelled(L.Text.LABEL_EVENT))[1]:Fire("OnValueChanged", "HEARTHSTONE_BOUND")
check(Find(bindEditor, Labelled(L.Text.LABEL_BIND_LOCATION))[1] ~= nil,
    "the hearthstone event offers a location")
Find(bindEditor, Shows("Cancel"))[1]:Fire("OnClick")

print("Triggers tab")
tabs:SelectTab("triggers")
local triggerRows = Find(tabs, OfType("SpeakEasyRow"))
check(#triggerRows == #L.Db.Set().triggers and triggerRows[1].secondary.text:find("30%", 1, true), "one row per trigger, detail on the right")
check(#Find(tabs, Shows("Delete")) == 0, "no toolbar Delete; each row has its own")
local function Act(row, index) local b = row.actionButtons[index]; b.scripts.OnClick(b) end
check(triggerRows[2].actionButtons[1].label.text == "Edit" and triggerRows[2].actionButtons[2].label.text == "Delete", "each trigger row offers Edit and Delete")
Act(triggerRows[2], 1)
check(_G.SpeakEasyTriggerEditor ~= nil, "a row's Edit opens that trigger")
L.Editors.CloseAll()
local triggersBeforeDelete = #L.Db.Set().triggers
Act(Find(tabs, OfType("SpeakEasyRow"))[2], 2)
check(#L.Db.Set().triggers == triggersBeforeDelete - 1, "a row's Delete removes that trigger")
tabs:SelectTab("scenes")

print("Scenes")
local sceneCount = #L.Db.Set().scenes
Find(Detail(), Shows("Delete"))[1]:Fire("OnClick")
check(M.popups[#M.popups].id == "SPEAKEASY_CONFIRM" and M.popups[#M.popups].arg == "Combat", "delete asks first")
StaticPopupDialogs.SPEAKEASY_CONFIRM.OnAccept()
check(#L.Db.Set().scenes == sceneCount - 1 and not L.Db.FindScene("combat"), "confirmed delete removes the scene")

Find(tabs, Shows("New scene"))[1]:Fire("OnClick")
local dialogBox = M.Region("EditBox")
local dialog = M.Region("Frame")
dialogBox.parent = dialog
dialog.editBox = dialogBox
dialogBox.text = "Market"
StaticPopupDialogs.SPEAKEASY_PROMPT.OnAccept(dialog)
check(L.Window.SelectedScene().name == "Market", "new scene added and selected")
check(#Find(tabs, function(w) return w.caption and w.caption.text == L.Text.HINT_NO_LINES end) == 1, "an empty scene says how to add a line")

print("Scene button")
local drag = SpeakEasyDragButton
check(drag.shown and drag.parent == window.frame, "drag button sits on the window")
drag.scripts.OnDragStart(drag)
check(M.macros[#M.macros].body == "/speakeasy market", "dragging makes the macro")
drag.scripts.OnClick(drag, "RightButton")
check(M.opened == "/speakeasy market", "right click opens the /speakeasy text to copy")

print("Errors in callbacks")
local realDelete = L.Db.DeleteScene
L.Db.DeleteScene = function() error("delete broke") end
Find(Detail(), Shows("Delete"))[1]:Fire("OnClick")
check(pcall(StaticPopupDialogs.SPEAKEASY_CONFIRM.OnAccept), "an error in a popup callback is contained")
L.Db.DeleteScene = realDelete

print("Scene wheel")
local Pick = L.Wheel.Pick
check(Pick(0, 100) == 1 and Pick(100, 0) == 3 and Pick(0, -100) == 5 and Pick(-100, 0) == 7, "eight slots clockwise from the top")
check(Pick(70, 70) == 2 and Pick(-70, 70) == 8, "diagonals pick the in between slots")
check(Pick(10, 10) == nil and Pick(400, 0) == nil, "the ring's hole and far outside cancel")

local hail = assert(L.Db.AddScene("Hail"))
L.Db.SaveLine(hail, nil, { text = "Hail!" })
local pages = L.Db.WheelPages()
local placed = false
for _, value in ipairs(pages[1]) do if value == "hail" then placed = true end end
check(placed, "a new scene goes in the first empty wheel slot")

check(L.Db.SetWheelPageCount(2) == 2 and #pages == 2 and pages[2][1] == "", "page count adds an empty page")
for slot = 1, 8 do L.Db.SetWheelSlot(1, slot, nil) end
L.Db.SetWheelSlot(1, 1, "hail")
L.Db.SetWheelSlot(1, 3, "emote:DANCE")
L.Db.SetWheelSlot(2, 5, "hail")

local function Hold(x, y) M.cursor = { x, y }; SpeakEasy_Wheel("down") end
local function Point(x, y) M.cursor = { x, y }; SpeakEasyWheel.scripts.OnUpdate(SpeakEasyWheel) end
local function LetGo(x, y) M.now = M.now + 10; M.cursor = { x, y }; SpeakEasy_Wheel("up") end

Hold(500, 500)
check(L.Wheel.IsOpen() and SpeakEasyWheel.points[1].x == 500, "holding the key opens the wheel at the cursor")
Point(500, 600)
check(SpeakEasyWheel.centre.text == "Hail" and SpeakEasyWheel.glow.shown, "pointing at a slot names it and lights it")
local sentAt = #M.sent
LetGo(500, 600)
check(not L.Wheel.IsOpen() and #M.sent == sentAt + 1 and M.sent[#M.sent].text == "Hail!", "letting go plays the scene pointed at")

local emotesAt = #M.emotes
Hold(500, 500); LetGo(600, 500)
check(#M.emotes == emotesAt + 1 and M.emotes[#M.emotes] == "DANCE" and #M.sent == sentAt + 1, "an emote slot plays just the emote")

Hold(500, 500); LetGo(505, 500)
check(#M.sent == sentAt + 1 and #M.emotes == emotesAt + 1, "letting go in the middle cancels")

Hold(500, 500)
SpeakEasyWheel.scripts.OnMouseWheel(SpeakEasyWheel, -1)
check(SpeakEasyWheel.page.text == "Page 2 of 2", "scrolling turns the page")
LetGo(500, 400)
check(#M.sent == sentAt + 2, "a slot on page 2 plays")
Hold(500, 500)
check(SpeakEasyWheel.previous.shown and not SpeakEasyWheel.next.shown, "on the last page only the previous arrow shows")
SpeakEasyWheel.scripts.OnMouseWheel(SpeakEasyWheel, -1)
check(SpeakEasyWheel.page.text == "Page 2 of 2", "scrolling past the last page stays there")
SpeakEasyWheel.previous.scripts.OnClick(SpeakEasyWheel.previous)
check(SpeakEasyWheel.page.text == "Page 1 of 2" and SpeakEasyWheel.next.shown and not SpeakEasyWheel.previous.shown, "previous arrow turns back, arrows follow")
local realOver = SpeakEasyWheel.previous.IsMouseOver
SpeakEasyWheel.previous.IsMouseOver = function() return true end
LetGo(400, 500)
SpeakEasyWheel.previous.IsMouseOver = realOver
check(#M.sent == sentAt + 2 and #M.emotes == emotesAt + 1, "letting go over an arrow cancels")

hail.enabled = false
Hold(500, 500); LetGo(500, 600)
check(#M.sent == sentAt + 2, "a disabled scene on the wheel does nothing")
hail.enabled = true

SpeakEasyDB.settings.wheelScale = 2
Hold(500, 500)
check(SpeakEasyWheel.points[1].x == 250, "wheel size scales the frame, kept under the cursor")
LetGo(500, 700)
check(#M.sent == sentAt + 3, "picking still follows the cursor at size 2")
SpeakEasyDB.settings.wheelScale = 1

SpeakEasyDB.settings.wheelRememberPage = false
Hold(500, 500)
SpeakEasyWheel.scripts.OnMouseWheel(SpeakEasyWheel, -1)
LetGo(505, 500)
Hold(500, 500)
check(SpeakEasyWheel.page.text == "Page 1 of 2", "with remembering off, the wheel opens on page 1")
LetGo(505, 500)
SpeakEasyDB.settings.wheelRememberPage = true
Hold(500, 500)
SpeakEasyWheel.scripts.OnMouseWheel(SpeakEasyWheel, -1)
LetGo(505, 500)
Hold(500, 500)
check(SpeakEasyWheel.page.text == "Page 2 of 2", "with remembering on, it opens on the last page used")
SpeakEasyWheel.cog.scripts.OnClick(SpeakEasyWheel.cog)
check(not L.Wheel.IsOpen() and L.Window.IsOpen(), "the cog closes the wheel and opens the settings")
check(SpeakEasyWindow.obj.children[1].selected == "wheel", "on the Wheel tab")
SpeakEasy_Wheel("up")

L.Wheel.Preview()
F.Tick()
check(not L.Wheel.IsOpen(), "preview closes itself")
check(pcall(SpeakEasy_Wheel, "up"), "letting go with the wheel closed is harmless")

for slot = 1, 8 do L.Db.SetWheelSlot(1, slot, nil); L.Db.SetWheelSlot(2, slot, nil) end
local chatAt = #M.chat
SpeakEasy_Wheel("down")
check(not L.Wheel.IsOpen() and M.chat[chatAt + 1]:find("The wheel is empty", 1, true), "empty wheel explains itself")

print("Wheel page keys")
L.Db.SetWheelPageCount(3)
for page = 1, 3 do L.Db.SetWheelSlot(page, 1, "hail") end
L.Db.Settings().pageKeys = { next = "E", prev = "Q", ["2"] = "2", ["7"] = "7" }
M.combat = true
check(not L.Wheel.ApplyPageKeys(), "page keys can't be applied in combat")
M.combat = false
check(L.Wheel.ApplyPageKeys(), "page keys applied out of combat")
local wheelButton = SpeakEasyWheelButton
M.combat = true
wheelButton.scripts.OnClick(wheelButton, "LeftButton", true)
check(L.Wheel.IsOpen() and M.overrides.E == "SpeakEasyPageNext" and M.overrides.Q == "SpeakEasyPagePrev" and M.overrides["2"] == "SpeakEasyPage2", "holding the wheel key lends it the page keys, in combat too")
local wasOn = SpeakEasyWheel.page.text
M.PressOverride("E")
check(SpeakEasyWheel.page.text ~= wasOn, "next page key turns the page")
M.PressOverride("2")
check(SpeakEasyWheel.page.text == "Page 2 of 3", "page 2 key jumps to page 2")
M.PressOverride("Q")
check(SpeakEasyWheel.page.text == "Page 1 of 3", "previous page key turns back")
M.PressOverride("Q")
check(SpeakEasyWheel.page.text == "Page 1 of 3", "and stops at the first page")
chatAt = #M.chat
M.PressOverride("7")
check(SpeakEasyWheel.page.text == "Page 1 of 3" and M.chat[chatAt + 1]:find("Page 7 doesn't exist yet.", 1, true), "a page that doesn't exist says so and stays put")
M.now = M.now + 10
wheelButton.scripts.OnClick(wheelButton, "LeftButton", false)
check(not L.Wheel.IsOpen() and next(M.overrides) == nil, "letting go plays and hands the keys back")
M.combat = false
chatAt = #M.chat
SpeakEasyPageNext.scripts.OnClick(SpeakEasyPageNext, "LeftButton", true)
SpeakEasyPage2.scripts.OnClick(SpeakEasyPage2, "LeftButton", true)
check(not L.Wheel.IsOpen() and #M.chat == chatAt, "page keys do nothing with the wheel shut")
wheelButton.scripts.OnClick(wheelButton, "LeftButton", true)
SpeakEasyWheel:Hide()
check(next(M.overrides) == nil, "if the key up goes missing, closing the wheel out of combat hands the keys back")
M.bindings = { E = L.Wheel.BINDING }
M.Fire("UPDATE_BINDINGS")
wheelButton.scripts.OnClick(wheelButton, "LeftButton", true)
check(M.overrides.E == nil and M.overrides.Q == "SpeakEasyPagePrev", "a page key that is also the wheel key is left alone")
wheelButton.scripts.OnClick(wheelButton, "LeftButton", false)
M.bindings = {}
L.Db.Settings().pageKeys = {}
L.Wheel.ApplyPageKeys()
L.Db.SetWheelPageCount(2)

print("Wheel tab")
tabs:SelectTab("wheel")
local pageSlider = Find(tabs, function(w) return w.type == "Slider" and w.label.text == L.Text.LABEL_WHEEL_PAGES end)[1]
pageSlider:Fire("OnValueChanged", 3)
check(#L.Db.WheelPages() == 2, "dragging the page slider rebuilds nothing")
pageSlider:Fire("OnMouseUp", 3)
check(#L.Db.WheelPages() == 3, "page slider sets the page count")
local pageTabs = Find(tabs, function(w) return w.type == "SpeakEasyTabs" and w ~= tabs end)[1]
check(#pageTabs.tabList == 3, "one segment per page")
local top = Find(pageTabs, Labelled("Top"))[1]
check(#Find(pageTabs, OfType("SpeakEasyPicker")) == 8 and #Find(pageTabs, OfType("Dropdown")) == 0, "the 8 slots are searchable pickers")
OpenPicker(top)
check(top.list["emote:WAVE"] ~= nil and top.list.hail ~= nil and top.list[""] == L.Text.EMPTY_SLOT, "slot choices: empty, scenes and emotes")
Search("wave")
check(#Rows() == 1, "searching narrows the slot choices")
Rows()[1].scripts.OnClick(Rows()[1])
check(L.Db.WheelPages()[1][1] == "emote:WAVE" and not SpeakEasyPickerList.shown, "clicking a row saves the slot and closes the list")
OpenPicker(top)
check(SpeakEasyPickerList.shown, "clicking the field opens it again")
M.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check(not SpeakEasyPickerList.shown and L.Db.WheelPages()[1][1] == "emote:WAVE", "clicking anywhere else closes it, choice unchanged")
OpenPicker(top)
SpeakEasyPickerList.search.scripts.OnEscapePressed(SpeakEasyPickerList.search)
check(not SpeakEasyPickerList.shown, "Escape closes it")
pageTabs:SelectTab(3)
local bottomLeft = Find(pageTabs, Labelled("Bottom left"))[1]
OpenPicker(bottomLeft)
Search("hail")
SpeakEasyPickerList.search.scripts.OnEnterPressed(SpeakEasyPickerList.search)
check(L.Db.WheelPages()[3][6] == "hail", "slots on later pages save to that page")
local sizeSlider = Find(tabs, function(w) return w.type == "Slider" and w.label.text == L.Text.LABEL_WHEEL_SIZE end)[1]
sizeSlider:Fire("OnValueChanged", 1.5)
check(SpeakEasyDB.settings.wheelScale == 1.5, "size slider saves the wheel size")
SpeakEasyDB.settings.wheelScale = 1
pageSlider = Find(tabs, function(w) return w.type == "Slider" and w.label.text == L.Text.LABEL_WHEEL_PAGES end)[1]
pageSlider:Fire("OnMouseUp", 1)
check(#L.Db.WheelPages() == 1, "lowering the page count drops pages from the end")
tabs:SelectTab("scenes")

print("Wheel slot icons")
tabs:SelectTab("wheel")
local function SlotIcons() return Find(tabs, OfType("SpeakEasySlotIcon")) end
L.Db.SetWheelSlot(1, 1, "hail")
L.Db.SetWheelSlot(1, 3, "emote:DANCE")
L.Db.SetWheelSlot(1, 2, nil)
tabs:SelectTab("wheel")
-- Compass order: top left, top, top right, left, right, bottom left, bottom, bottom right.
local slotIcons = SlotIcons()
local topIcon, topRightIcon, rightIcon = slotIcons[2], slotIcons[3], slotIcons[5]
check(#slotIcons == 8, "each of the 8 slots has an icon box")
check(topIcon.image.texture == hail.icon and rightIcon.image.texture == "Interface\\Icons\\Ability_Warrior_BattleShout",
    "a box shows the slot's usual icon: its scene's, or the emote one")
check(topRightIcon.image.texture == nil and topRightIcon.button.disabled, "an empty slot's box is disabled")
topRightIcon:Fire("OnClick", "LeftButton")
topRightIcon:Fire("OnEnter")
check(_G.SpeakEasyIconPicker == nil, "an empty slot has no icon to change")

rightIcon:Fire("OnClick", "LeftButton")
check(SpeakEasyIconPicker ~= nil and SpeakEasyIconPicker.obj.title.text == "Icon: Dance", "clicking a box opens the picker for that slot")
SpeakEasyIconGrid.buttons[2].scripts.OnClick(SpeakEasyIconGrid.buttons[2])
local slotChoice = L.Compat.MacroIcons()[2]
check(_G.SpeakEasyIconPicker == nil and L.Db.WheelPages()[1].icons[3] == slotChoice, "choosing an icon saves it for the slot")
rightIcon = SlotIcons()[5]
check(rightIcon.image.texture == slotChoice, "the box shows the chosen icon")

topIcon = SlotIcons()[2]
topIcon:Fire("OnClick", "LeftButton")
SpeakEasyIconGrid.buttons[3].scripts.OnClick(SpeakEasyIconGrid.buttons[3])
local hailIcon = hail.icon
check(L.Db.WheelPages()[1].icons[1] == L.Compat.MacroIcons()[3] and hail.icon == hailIcon, "a scene's slot gets its own icon, the scene's stays")

Hold(500, 500)
local drawnIcons = {}
for _, slice in ipairs({ SpeakEasyWheel:GetChildren() }) do
    if slice.icon and slice.shown then drawnIcons[slice.icon.texture] = true end
end
check(drawnIcons[slotChoice] and drawnIcons[L.Compat.MacroIcons()[3]], "the wheel draws the slots' chosen icons")
LetGo(505, 500)

rightIcon = SlotIcons()[5]
rightIcon:Fire("OnEnter")
check(GameTooltip.text == L.Text.TOOLTIP_ICON, "hovering a box says what clicking does")
rightIcon:Fire("OnLeave")
rightIcon:Fire("OnClick", "RightButton")
check(L.Db.WheelPages()[1].icons[3] == nil and rightIcon.image.texture == "Interface\\Icons\\Ability_Warrior_BattleShout",
    "right click goes back to the usual icon")

topIcon = SlotIcons()[2]
OpenPicker(Find(tabs, Labelled("Top"))[1])
Search("wave")
Rows()[1].scripts.OnClick(Rows()[1])
check(L.Db.WheelPages()[1].icons[1] == nil and topIcon.image.texture == "Interface\\Icons\\Ability_Warrior_BattleShout",
    "choosing something else for a slot drops its icon and updates the box")
OpenPicker(Find(tabs, Labelled("Top"))[1])
Search("(empty)")
Rows()[1].scripts.OnClick(Rows()[1])
check(topIcon.image.texture == nil and topIcon.button.disabled, "emptying a slot empties its box")
tabs:SelectTab("scenes")

print("Hotkeys tab")
tabs:SelectTab("hotkeys")
local function Picker(label) return Find(tabs, function(w) return w.type == "Keybinding" and w.label.text == label end)[1] end
check(#Find(tabs, OfType("Keybinding")) == 14 and #Find(tabs, OfType("CheckBox")) == 0, "14 key pickers, no tickboxes")
local captions = Find(tabs, function(w) return w.type == "SpeakEasySection" and (w.caption.text or "") ~= "" end)
check(#captions == 2 and captions[1].caption.text == L.Text.CAPTION_PAGE_KEYS and captions[2].caption.text == L.Text.CAPTION_PRIMED, "captions only for page keys and primed lines")
local pageThree = Picker("Page 3")
pageThree:Fire("OnKeyChanged", "3")
check(L.Db.Settings().pageKeys["3"] == "3", "a page key is saved")
Picker("Page 4"):Fire("OnKeyChanged", "3")
check(L.Db.Settings().pageKeys["4"] == nil and Picker("Page 4"):GetKey() == nil and M.chat[#M.chat]:find(L.Text.ERR_KEY_TAKEN, 1, true), "another page's key is refused and the picker goes back")
M.bindings = { F = L.Wheel.BINDING }
local chatAt = #M.chat
Picker("Next page"):Fire("OnKeyChanged", "F")
check(L.Db.Settings().pageKeys.next == nil and M.chat[chatAt + 1]:find(L.Text.ERR_KEY_TAKEN, 1, true), "the wheel key is refused as a page key")
M.bindings = {}
M.combat = true
Picker("Page 5"):Fire("OnKeyChanged", "5")
check(L.Db.Settings().pageKeys["5"] == nil, "page keys not changed in combat")
M.combat = nil
pageThree:Fire("OnKeyChanged", "")
check(L.Db.Settings().pageKeys["3"] == nil, "a page key can be cleared")
local mode = Find(tabs, function(w) return w.type == "Dropdown" and w.label:GetText() == L.Text.LABEL_PRIMED_MODE end)[1]
check(mode and mode.value == "any" and Picker(L.Text.BINDING_SPEAK).disabled, "next key press by default, so the Speak key is greyed")
mode:Fire("OnValueChanged", "key")
check(not L.Db.Settings().speakOnAnyKey and not Picker(L.Text.BINDING_SPEAK).disabled, "choosing the Speak key turns off the next key press and enables its picker")
mode:Fire("OnValueChanged", "any")
check(L.Db.Settings().speakOnAnyKey and Picker(L.Text.BINDING_SPEAK).disabled, "and back")
L.Window.Open("settings")
check(tabs.selected == "profiles", "the old Settings tab opens Profiles")
tabs:SelectTab("triggers")
check(Find(tabs, function(w) return TextOf(w) == L.Text.LABEL_MUTE end)[1] and #Find(tabs, function(w) return w.type == "Slider" end) == 2, "Triggers tab holds the gap, wait and mute")
check(#Find(tabs, function(w) return w.type == "Dropdown" and w.label:GetText() == L.Text.LABEL_PRIMED_MODE end) == 0, "primed line option lives on Hotkeys only")
tabs:SelectTab("scenes")
check(Find(tabs, function(w) return w.type == "EditBox" and TextOf(w) == L.Text.LABEL_TARGET_FALLBACK end)[1] ~= nil, "Scenes tab holds the name for no target")
tabs:SelectTab("wheel")
check(Picker(L.Text.BINDING_WHEEL) == nil, "the wheel key is only on Hotkeys")
tabs:SelectTab("hotkeys")
local keyPicker = Find(tabs, function(w) return w.type == "Keybinding" and w.label.text == L.Text.BINDING_WHEEL end)[1]
keyPicker:Fire("OnKeyChanged", "F")
check(M.bindings.F == L.Wheel.BINDING and M.bindingsSaved == 1, "wheel key set and saved")
keyPicker:Fire("OnKeyChanged", "G")
check(M.bindings.G == L.Wheel.BINDING and M.bindings.F == nil, "new key replaces the old one")
M.combat = true
keyPicker:Fire("OnKeyChanged", "H")
check(M.bindings.H == nil, "keys not changed in combat")
M.combat = nil
tabs:SelectTab("scenes")

print("Game version limits")
issecretvalue = nil
local fullEditor = L.Editors.Trigger(nil)
local fullEvents = Find(fullEditor, Labelled(L.Text.LABEL_EVENT))[1]
check(fullEvents.list.LOW_HEALTH ~= nil, "low health offered where health is readable")
fullEditor:Hide()

M.Secret()
local limited = L.Editors.Trigger(nil)
local limitedEvents = Find(limited, Labelled(L.Text.LABEL_EVENT))[1]
check(limitedEvents.list.LOW_HEALTH ~= nil and Entries(limitedEvents) == #L.Db.EVENTS,
    "low health offered where the game's warning stands in")
limitedEvents:Fire("OnValueChanged", "LOW_HEALTH")
check(#Find(limited, Labelled(L.Text.LABEL_THRESHOLD)) == 0, "no threshold slider where the game sets the point")
check(#Find(limited, Shows(L.Text.HINT_LOW_HEALTH_WARNING:format(L.Compat.LOW_HEALTH_WARNING_PERCENT))) == 1,
    "the trigger editor says where the game warns")
limited:Hide()
local limitedLine = L.Editors.Line(L.Db.Set().scenes[1], nil)
local limitedVars = Find(limitedLine, Labelled(L.Text.LABEL_INSERT))[1]
check(limitedVars.list.healthPercent == nil and limitedVars.list.zone ~= nil, "{healthPercent} left out of the variable menu")
limitedLine:Hide()
check(L.Editors.EventText({ event = "LOW_HEALTH", options = { threshold = 30 } }):find(
    L.Text.EVENT_LOW_HEALTH_WARNING:format(L.Compat.LOW_HEALTH_WARNING_PERCENT), 1, true),
    "an existing low health trigger shows the game's own point")
issecretvalue = nil

print("Class scenes")
tabs:SelectTab("scenes")
local function ClassToggle()
    return Find(tabs, function(w)
        return w.type == "CheckBox" and w.text and w.text.text == L.Text.LABEL_CLASS_SCENES
    end)[1]
end
local classToggle = ClassToggle()
check(classToggle ~= nil and not classToggle.checked, "the Scenes tab offers the class scenes, off")
classToggle:SetValue(true)
classToggle:Fire("OnValueChanged", true)
check(#Find(tabs, Shows("Paladin Spells")) == 1 and #Find(tabs, Shows("Paladin Class Quests")) == 1
    and #Find(tabs, Shows("Paladin Encounters")) == 1, "the class's three scenes join the list")
classToggle = ClassToggle()
check(classToggle.checked, "the checkbox stays on")
classToggle:SetValue(false)
classToggle:Fire("OnValueChanged", false)
check(#Find(tabs, Shows("Paladin Spells")) == 0, "turning it off removes the untouched copies")

print("Closing")
Find(Detail(), OfType("Icon"))[1]:Fire("OnClick")
check(_G.SpeakEasyIconPicker ~= nil, "icon picker open before closing")
window.closeButton.scripts.OnClick(window.closeButton)
check(not L.Window.IsOpen() and _G.SpeakEasyWindow == nil, "window closed and name cleared")
check(_G.SpeakEasyIconPicker == nil, "closing the window closes the icon picker too")
check(drag.parent == UIParent and not drag.shown, "drag button handed back to UIParent")
check(#F.errors == 0, "AceGUI raised no errors " .. table.concat(F.errors, "; "))

print(M.failures == 0 and "ALL PASSED" or (M.failures .. " FAILED"))

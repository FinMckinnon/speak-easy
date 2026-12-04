-- The class scene packs: three premade scenes for each class, copied into a
-- profile when its checkbox is turned on. Nothing here is ever changed; the
-- copies are ordinary scenes and can be edited like any other.
local ADDON, L = ...

L.Premades = {}

-- input: a class name, and the lines for its spells, quests and encounters
-- output: the class's three premade scenes
-- Names the scenes after the class, so one profile can hold more than one pack.
local function Pack(label, spells, quests, encounters)
    return {
        { key = "spells", name = label .. " Spells", lines = spells },
        { key = "quests", name = label .. " Class Quests", lines = quests },
        { key = "encounters", name = label .. " Encounters", lines = encounters },
    }
end

L.Premades.Classes = {
    WARRIOR = Pack("Warrior", {
        { text = "Charge in, {targetName}!", emote = "CHARGE" },
        { text = "Shield Slam. Try again." },
        { text = "Execute." },
    }, {
        { text = "A warrior's training never ends." },
        { text = "The arena calls. I answer." },
    }, {
        { text = "Hold the line!", emote = "ROAR" },
        { text = "No retreat. No surrender." },
    }),

    PALADIN = Pack("Paladin", {
        { text = "Hammer of Justice. Hold still!", emote = "CHARGE" },
        { text = "Lay on hands, {targetName}!", emote = "BOW" },
        { text = "By the Light, I judge you." },
    }, {
        { text = "The Light's path leads through {zone}." },
        { text = "Another relic, another lesson." },
    }, {
        { text = "For the Light! For {targetName}!", emote = "CHARGE" },
        { text = "You will not pass, foul thing!" },
    }),

    HUNTER = Pack("Hunter", {
        { text = "Arcane Shot, on the way." },
        { text = "Freezing Trap. Stay there." },
        { text = "Mend Pet." },
    }, {
        { text = "The hunter's path starts with a single track." },
        { text = "Tame the beast, earn its trust." },
    }, {
        { text = "Keep your distance!" },
        { text = "The wild is on our side." },
    }),

    ROGUE = Pack("Rogue", {
        { text = "Ambush from the shadows." },
        { text = "Evasion. Can't touch this." },
        { text = "Sap. Sleep it off." },
    }, {
        { text = "The rogue's letter is waiting." },
        { text = "Lighter pockets, heavier purse." },
    }, {
        { text = "Nothing personal, {targetName}." },
        { text = "You never saw me." },
    }),

    PRIEST = Pack("Priest", {
        { text = "Power Word: Shield." },
        { text = "Flash Heal, hold on." },
        { text = "Mind Blast." },
    }, {
        { text = "The Light's teaching is patience." },
        { text = "A humble offering, freely given." },
    }, {
        { text = "The Light be with us.", emote = "BOW" },
        { text = "We will endure." },
    }),

    DEATHKNIGHT = Pack("Death Knight", {
        { text = "Death Grip. Come here." },
        { text = "Death Strike." },
        { text = "Army of the Dead, rise." },
    }, {
        { text = "The Ebon Hold remembers." },
        { text = "A rune forged in frost." },
    }, {
        { text = "Suffer well." },
        { text = "The dead do not tire." },
    }),

    SHAMAN = Pack("Shaman", {
        { text = "Chain Lightning!" },
        { text = "Earth Shock. Stay down." },
        { text = "Bloodlust. Now!", emote = "ROAR" },
    }, {
        { text = "The elements' call is answered." },
        { text = "A totem's test of patience." },
    }, {
        { text = "The elements will decide." },
        { text = "Storm and stone, with me." },
    }),

    MAGE = Pack("Mage", {
        { text = "Polymorph. Have a nice nap." },
        { text = "Frost Nova. Stay put." },
        { text = "Fireball incoming!" },
    }, {
        { text = "The mage's tower keeps its secrets." },
        { text = "A test of wit, not strength." },
    }, {
        { text = "Hold them still!" },
        { text = "Arcane power, at the ready." },
    }),

    WARLOCK = Pack("Warlock", {
        { text = "Fear. Run along." },
        { text = "Drain Life." },
        { text = "Summon Imp. Say hello." },
    }, {
        { text = "The dark path is patient." },
        { text = "A grim bargain, fairly struck." },
    }, {
        { text = "Your soul is mine." },
        { text = "Darkness answers." },
    }),

    MONK = Pack("Monk", {
        { text = "Rising Sun Kick!" },
        { text = "Provoke. Over here." },
        { text = "Detox." },
    }, {
        { text = "The way of the monk is balance." },
        { text = "A quiet lesson, learned slowly." },
    }, {
        { text = "Balance in all things.", emote = "BOW" },
        { text = "Calm the storm within." },
    }),

    DRUID = Pack("Druid", {
        { text = "Entangling Roots. Stay." },
        { text = "Wrath." },
        { text = "Bear Form.", emote = "ROAR" },
    }, {
        { text = "The druid's path circles back." },
        { text = "A seed of life, planted." },
    }, {
        { text = "Nature's wrath." },
        { text = "The forest fights with us." },
    }),

    DEMONHUNTER = Pack("Demon Hunter", {
        { text = "Chaos Strike." },
        { text = "Immolation Aura." },
        { text = "Eye Beam!" },
    }, {
        { text = "The Illidari remember." },
        { text = "A demon's bane, claimed." },
    }, {
        { text = "I've sacrificed everything. What have you?" },
        { text = "The hunt never ends." },
    }),

    EVOKER = Pack("Evoker", {
        { text = "Living Flame." },
        { text = "Deep Breath, brace yourselves." },
        { text = "Time Spiral." },
    }, {
        { text = "The Bronze Oath holds." },
        { text = "A moment's warning, heeded." },
    }, {
        { text = "Time is on our side." },
        { text = "Wings ready." },
    }),
}

-- input: a class name and a premade scene key
-- output: the premade scene, or nil
-- Finds the original a copied scene came from.
function L.Premades.Find(class, key)
    local pack = class and L.Premades.Classes[class]
    if not pack or not key then
        return nil
    end

    for _, template in ipairs(pack) do
        if template.key == key then
            return template
        end
    end
end

-- input: a copied scene and its premade scene, when one was found
-- output: true when the copy has been changed since it was installed
-- Compares a copy with its original, so an untouched copy can be removed.
function L.Premades.Edited(scene, template)
    if not template or scene.name ~= template.name then
        return true
    end

    if (scene.icon or L.Db.DEFAULT_ICON) ~= (template.icon or L.Db.DEFAULT_ICON)
        or (scene.channel or "SAY") ~= (template.channel or "SAY")
        or (scene.defaultEmote or nil) ~= (template.defaultEmote or nil)
        or (scene.cooldown or 2) ~= (template.cooldown or 2)
        or (scene.enabled ~= false) ~= (template.enabled ~= false)
        or #scene.lines ~= #(template.lines or {}) then
        return true
    end

    for index, line in ipairs(template.lines or {}) do
        local copy = scene.lines[index]
        if copy.text ~= (line.text or "")
            or (copy.emote or nil) ~= (line.emote or nil)
            or (copy.enabled ~= false) ~= (line.enabled ~= false) then
            return true
        end
    end

    return false
end

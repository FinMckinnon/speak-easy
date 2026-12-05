# SpeakEasy: Emote Wheel, Quick Chat & Roleplay Lines

SpeakEasy is a World of Warcraft addon that brings your character to life. Hold a key to open a wheel of emotes and messages around your cursor, point at one and let go. Or drag a scene onto your action bar, and each press says a different line you've written for it.

### [📺 See SpeakEasy in action](https://youtu.be/NxyYw5-dVJM)

![The emote wheel open on a page of emotes](https://media.forgecdn.net/attachments/2038/496/wheel-emotes-png.png)

![The emote wheel open on a page of scenes](https://media.forgecdn.net/attachments/2038/527/wheel-scenes-1-png.png)

## Who it's for

- **Roleplayers**: give your character a voice of their own, with lines for every situation that never come out the same twice in a row, and reactions when you enter combat, cast a spell or sit down to eat.
- **Groups and guilds**: put your callouts on one wheel instead of five macros. "Pulling in 3", "Interrupt next", "Need mana" are a flick of the mouse away, sent to party, raid or instance chat.
- **Everyone else**: wave at a passing player, cheer a friend or start a train without typing a thing. A few lines in a dungeon go a long way to making a run feel alive.

## What it does

- **Emote wheel**: hold a key, point at a slot and let go. Each slot holds a scene or a single emote with any icon you like, and you can have up to 10 pages of 8. While you hold the wheel, page keys flip pages or jump straight to one, and go back to normal when you let go.
- **Profiles**: every character starts with its own profile of scenes, wheel and triggers. Copy one into a new profile, give it a name and switch between them on the Profiles tab, so nobody says something out of character.
- **Scenes**: write a pool of lines for a situation, like Greeting, Combat, Tavern or your group's callouts, and choose the channel: Say, Yell, Emote, Party, Raid, Instance, or Auto.
- **Lines that don't repeat**: every line in a scene gets said once before any comes round again, and never the same one twice in a row.
- **Bar buttons**: drag a scene onto your action bar and pick any icon for it. Each press says the next line.
- **Variables**: drop in your target's name, the zone, the time of day and more from a menu while you write.
- **Triggers**: play a scene when you enter combat, cast a spell, gather herbs or ore, eat or drink, mount up, die, reach an inn or city, set your hearthstone, or target an NPC such as a boss or an innkeeper.
- **Emotes with lines**: give a line its own emote, or a scene a default one, so your character waves as they say hello.

## Getting started

1. Type `/speakeasy` or click the minimap button.
2. Look through the four starter scenes, then edit them or write your own.
3. On the Hotkeys tab, set a key for the wheel, then fill its slots on the Emote Wheel tab.
4. On the Scenes tab, drag a scene's icon from the bottom right onto your action bar.

## Questions

### Which versions of WoW does it work on?

It's built for Retail, Classic Era, Mists of Pandaria Classic, Anniversary and WoW Forever, but so far it has only been tested on Retail. If you play on one of the others, I'd really appreciate hearing whether it works for you.

### Can I use it for quick callouts in dungeons and raids?

Yes. Make a scene with one line, set its channel to Party, Raid, Instance or Auto, and put it on the wheel. Auto picks your group's chat for you.

### Can my character speak automatically in combat?

Yes, with triggers. Party, raid and instance lines go out straight away. Outside instances, a client that restricts addon chat only lets Say, Yell and Emote go out from a key press or click, so those lines wait and go out with your next key press or click, usually your next ability or the release of the click that started a gather. A client that allows addon chat, such as a tournament realm, sends them at once. If you'd rather choose when they go out, switch to a Speak key on the Hotkeys tab.

### How do I react to a boss or an innkeeper?

Make a trigger with the **Target an NPC** event. Type part of the NPC's name, such as "Innkeeper" or "Thrall", choose a rank if you only want elites or rares, and set a distance band in yards. The scene plays when you target an NPC that fits, or when you walk into range while keeping it targeted. Leave the farthest distance at 0 for no upper limit, and the closest at 0 to allow any distance.

### How do I react to a city or a gathering profession?

Use **Enter a zone** with part of a zone, city or district (subzone) name, so a line plays when you walk into Stormwind or into its Trade District. Set **Delay after entering** to wait a few seconds before the line plays; leaving the place before then cancels it. Use **Gather** to pick herbalism, mining, skinning or fishing, or leave it on any gathering. **Set your hearthstone** can match part of the inn's location, and **Cast a spell** matches by spell id as well as name.

### Can a line play after I've walked a long way?

Yes. Use **Walk a number of steps** and set how many steps. Leave **Repeat every that many steps** on to play the line at every milestone (1000, 2000, 3000...), or turn it off to play it once per session. WoW doesn't count steps, so they're estimated from the distance you walk or run on foot since you logged in, at about 1.5 yards a step. Riding, flying, swimming and taxis don't count, and a /reload keeps the count. Put `{steps}` in a line to say the count, like "That's {steps} steps today!"

### Why didn't my trigger say anything?

Each trigger has a chance and a cooldown, and only one trigger line plays every few seconds. Type `/speakeasy debug` and chat will tell you why each trigger did or didn't play.

### Can I put plain emotes on the wheel, without any lines?

Yes. Any slot can hold a single emote, like /dance or /bow.

### What are class scenes?

The Scenes tab has a checkbox that copies a small set of scenes for your class into the profile: spell casts, class quests and encounters. They are ordinary scenes, so rename, edit or delete them freely. The premade set is never changed, and turning the checkbox off removes copies you did not edit; edited ones, and ones a trigger points at, stay as your own scenes. A premade scene whose name is already taken is skipped rather than failing the rest.

### Why does low health fire at 35% on some game versions?

Retail 12 and Forever keep your health hidden from addons, so a low health trigger follows the game's own low health warning instead of its threshold. That warning appears at 35%, so the trigger fires there, and `{healthPercent}` stays blank. The warning must be turned on in the game's settings, and it can be hidden while dead, in cinematics or behind a fullscreen panel.

## Commands

- **/speakeasy**: open the window
- **/speakeasy &lt;scene&gt;**: say the next line of a scene
- **/speakeasy mute**: pause every trigger, handy for raids
- **/speakeasy debug**: show why triggers do or don't fire

## Install

Install it with the CurseForge app, or download `SpeakEasy.zip` from the Releases page of this repository and put the `SpeakEasy` folder in `World of Warcraft\_retail_\Interface\AddOns`, or the matching folder for your version, such as `_classic_era_`.

Ideas and bug reports are welcome, so let me know what you'd like it to do.

## Licence

MIT. Copyright (c) 2026 Finlay McKinnon. See [LICENSE](https://github.com/FinMckinnon/speak-easy/blob/main/LICENSE).

# RemindMe Forever

A WoW Classic addon that pops up an icon on screen when something needs your attention.
Icons are display-only (not clickable), so they never block clicks and work fine in combat.

Supported clients: Classic (interface 16001, 16000, 11508, 11507). Not for Retail.

## Install
Copy the `RemindMeForever` folder into `World of Warcraft/_classic_era_/Interface/AddOns/`.

## Alerts
| Alert | Shows when | Settings |
|---|---|---|
| Voidwalker Sacrifice (Warlock) | Your summoned Voidwalker (no other pet) has learned Sacrifice and is at 10% HP or less (adjustable). Uses your own Sacrifice button (any action bar addon, or the pet bar) for the icon and keybind | `/rmf sacrifice <1-99>`, `/rmf sacrifice on/off` |
| Health Funnel (Warlock) | Your pet (any pet except the Voidwalker) is alive and at 20% HP or less, and you know Health Funnel. Uses your Health Funnel button's icon and keybind | `/rmf funnel <1-99>`, `/rmf funnel on/off` |
| Missing pet (Warlock) | No pet is summoned (not while mounted, on a taxi or dead). Shows the pet you checked in the options, or the Imp when you have no Soul Shards. Uses your summon button's icon and keybind | Options window: pick one learned pet (saved per character; picks the Imp, then the Voidwalker, automatically once learned until you choose yourself) |
| Soul Link (Warlock) | A pet is out, you've learned Soul Link, and neither you nor your pet has the Soul Link buff. Checked out of combat only (buffs can be hidden in combat). Uses your Soul Link button's icon and keybind | Options window: on/off |
| Demonic Sacrifice (Warlock) | With Demonic Pact and Demonic Sacrifice learned, out of combat. (a) Your chosen sacrifice buff (default Burning Shadow from the Imp) is missing: shows Demonic Sacrifice when that demon is out, otherwise its Summon spell first. It waits until you have a Soul Shard to summon your "pet to keep out" back afterwards (and for the summon itself; the Imp is free). (b) The buff is up and you have Master Demonologist: shows the Summon spell for the pet you want out (default Succubus/Incubus), never the sacrificed demon. `/rmf list` and `/rmf why` say what to do in words | Options window: Keep up (one buff, or any), Pet to keep out (or don't check) |
| Spellstone (Warlock) | You know Create Spellstone, have a main-hand weapon, and its Spellstone enchant is gone (or was never applied). Shows the Spellstone in your bags with its keybind, or Create Spellstone when you have none and a Soul Shard to make one. Not while dead, mounted or on a taxi. Other weapon enchants (oils) count as fine unless you say otherwise | Options window: warn before it ends (0-10 min), also replace other weapon enchants, in combat too |
| Drain Soul (Warlock) | You're in combat with 0 Soul Shards, know Drain Soul, and your target will give a shard (not grey, not tapped by someone else, not a critter/totem/pet; players only if honorable). Uses your Drain Soul button's icon and keybind | Options window: on/off |

## Spell tooltip numbers
Damage spell tooltips (spellbook and action bars) get a few extra rows below the description,
grey labels on the left and white values on the right, so you can compare spells:

    DPS (over 18 sec)                 23.6
    Damage per cast second             246
    Damage per mana                   2.65

Only the rows that apply are shown (Shadow Bolt and Drain Life have no DPS row).

- **DoT DPS**: damage over time ÷ its duration (DoTs only; channels skip it).
- **Per cast sec**: total damage ÷ cast time, at least the 1.5 s global cooldown. For channels, ÷ the channel time.
- **Per mana**: total damage ÷ mana cost (left out for spells that don't cost mana).

Numbers come from the game: the spell description (which already includes your spell power), cast time and mana cost. Spells whose text
doesn't match a known damage pattern get no rows. Turn the rows or each number on/off under
General → Tooltips.

Nothing that costs a Soul Shard is suggested until you have one.

## Options
Click the minimap button (pocket watch) or type `/rmf` to open the options window:
test mode, unlock/move, minimap button, icon size (or match Cooldown Manager),
reset, and each alert's settings. It is also listed under the game's AddOns options.

Minimap button: left-click = options, right-click = test mode on/off, drag = move.

## Commands (`/rmf` or `/remindme`)
- no command: open the options window
- `unlock` / `lock`: move the icon position
- `test [on|off]`: show every alert icon until turned off
- `size match`: same size as your Cooldown Manager icons (default)
- `size <16-200>`: fixed icon size instead
- `minimap on|off`: show or hide the minimap button
- `reset`: reset position and size
- `list`: list alerts and their settings
- `debug`: print what the addon sees on your bars (for keybind problems)
- `why [demonicsacrifice | spellstone]`: print what those reminders check, what they found and what to do now
- `sacrifice <1-99> | on | off`: Voidwalker HP % that shows Sacrifice
- `funnel <1-99> | on | off`: pet HP % that shows Health Funnel (not for the Voidwalker)

## Tests
Run from the repository root (no game needed):

    lua5.1 tests/test_tooltips.lua
    lua5.1 tests/test_sacrifice.lua
    lua5.1 tests/test_spellstone.lua

## Adding alerts
Each alert is one `ns.RegisterAlert({...})` entry in `RemindMeForever/Alerts.lua`, with a
`check(settings)` function that returns `true, "label"` when its icon should show.

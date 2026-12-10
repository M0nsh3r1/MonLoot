# Mon Loot

**A loot window for WoW Legion 7.3.5.** After a Mythic+ key, a boss kill or a dungeon run it shows what dropped and who got it: item level, secondary stats, sockets and the extra procs (Leech, Avoidance, Speed, Indestructible). One click whispers the looter if you want the item.

Why: the default UI only shows your own loot, and the chat line has no item level and no stats and scrolls away. Here the whole group's loot is in one list with a title like `Court of Stars +25 timed (+2)`, and you can see at a glance what is an upgrade for you.

Version 1.0.5 · Interface 70300 · ElvUI optional · by Monsheri

![Mon Loot window](docs/screenshots/window.png)

## Install
Copy the `MonLoot` folder into `World of Warcraft\Interface\AddOns` and restart the game.

## Features

**What it tracks**
- Loot from Mythic+ keys, raids, other dungeons and, optionally, the open world (a separate checkbox for each).
- Equipment only (armor, rings, necks, cloaks, trinkets). Tokens, Accolades, Vantus runes, pets and currencies are skipped.
- Boss and chest loot is read from the loot chat lines and the encounter loot event. Duplicates are merged into one row.
- Group title: dungeon, key level and `timed (+N)` or `depleted` for keys; the boss name in raids and dungeons; the zone in the open world.

**Each row**
- Item icon with a quality-colored border, name in quality color, item level.
- Secondary stats (Crit / Haste / Mastery / Vers) and extras: Leech, Avoidance, Speed, Indestructible, Socket. Trinkets show only item level and link.
- Looter name in class color. Hover the icon for the tooltip, shift-click to link it in chat.
- Green highlight with `+N` when the item level is higher than what you wear in that slot and you can wear that armor type.

**Whisper button (W)**
- Whispers the looter with the item link. Three presets (for example `Hi! Do you need [item]? If not, can I get it?`, `Can you trade me [item] if you don't need it?`) or your own text; `%item` and `%name` are replaced. Can be switched off.

**Legendaries**
- Orange row highlight, no W button.
- Your own legendary: brighter highlight, sound and a flash, Blizzard legendary background and orange icon border (the border can be switched off).
- Other players' legendaries get no sound and no flash.
- A separate checkbox shows legendaries of other classes, independent of the other filters.

**Bonus roll loot (Seal of Broken Fate)**
- Yours: silver border, a short silver flash, a coin icon instead of the W button, `Bonus` next to your name.
- Other players': greyed out, desaturated icon, coin icon and a dim `Not tradeable` note.
- Can be hidden with one checkbox.

**Filters**
- Minimum quality, minimum item level, show or hide your own loot, only the armor type you can wear.

**Window**
- Anchored top left, grows downward, up to 8 rows, then a scroll bar and mouse wheel scrolling with a "more below" arrow.
- Fixed header with buttons: `X` hide, `C` clear, `S` settings, `J` Encounter Journal, `T` test, `+` and `-` scale.
- Ctrl + right mouse drag moves the window. `/monloot anchor` (or the checkbox) unlocks it for plain left drag.
- Position with X and Y sliders that also have number boxes (checked and clamped) and update live while you drag; scale 0.5 to 2.
- Hide Time: checkbox plus slider, 5 to 300 seconds (default 30). The window then fades out (checkbox, 1 to 10 seconds, default 5). Moving the mouse over it brings it back and restarts the timer.
- Hides in combat and comes back after the fight (can be switched off). Shows itself when loot drops (can be switched off).
- Remembers 20 to 300 entries (default 100).

**Encounter Journal button (J)**
- Opens the Encounter Journal on the current dungeon or raid, on the loot tab of the boss you killed last.

**Hide Blizzard loot popups**
- One checkbox hides the boss loot banner with the bag, the gold toast (`You won ... gold`) and the item toasts (`You received ...`). Gold and items still go to your bags; chat lines are not touched.

**Hotkey**
- Show / hide with a key. Default Ctrl+Shift+N, set once on first start if the key is free. Change it in Key Bindings, AddOns, Mon Loot.

**Look**
- Uses ElvUI skins and fonts when ElvUI is loaded, plain Blizzard frames otherwise.

## Settings
| General | Loot |
| --- | --- |
| ![General](docs/screenshots/settings-general.png) | ![Loot](docs/screenshots/settings-loot.png) |
| **Whisper** | **Window** |
| ![Whisper](docs/screenshots/settings-whisper.png) | ![Window](docs/screenshots/settings-window.png) |

## Commands
`/monloot` (or `/mloot`) without arguments prints this list in chat.

| Command | What it does |
| --- | --- |
| `show`, `hide`, `toggle` | show, hide or switch the window |
| `config` | open the settings |
| `anchor` | unlock or lock the window for dragging |
| `clear` | clear the list |
| `journal` | open the Encounter Journal on the current dungeon or last boss |
| `debug` | print loot events and the reason for every skipped item to chat |
| `test` | add sample loot with made-up names |
| `testleg` | test your own legendary (sound, flash, border) |
| `testbonus` | test your own and another player's bonus loot |
| `gold` | show the Blizzard gold toast (or nothing, if hiding is on) |

## Test tools
- `T` button: sample loot. Shift+T: your own legendary. Ctrl+T: bonus roll loot.
- The same tests are buttons in the settings, plus `Test gold toast`.
- Test players have made-up names; no real player names are used anywhere.

## Notes
- Chest loot of a key arrives about a minute after the last boss dies; the window opens when it does.
- Items from mail, vendors and the auction house are not tracked.
- Item, stat and class names follow your client language.
- If an item does not show up, turn on `/monloot debug`: every skipped item is printed with the reason.

## License and credits
MIT, see [LICENSE](LICENSE). The bundled libraries (LibStub, CallbackHandler-1.0, AceGUI-3.0, AceConfig-3.0) are part of Ace3 and keep their own license (BSD).

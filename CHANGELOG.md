# Changelog

## 1.0.5
- Long checkbox labels in the settings are no longer cut off. Screenshots updated.

## 1.0.4
- Fade out after the hide time, with a slider (1 to 10 s, default 5). Mouse over the window brings it back and restarts the timer. Hide Time default is now 30 s.
- Bonus roll loot (Seal of Broken Fate): silver border, flash and coin for your own, greyed out with `Not tradeable` for others, checkbox to hide it. A late bonus report marks an already added row.
- Encounter Journal button (`J`): current dungeon or raid, loot tab of the last killed boss.
- `/monloot` prints the command list. New commands `show`, `hide`, `toggle`, `journal`, `testbonus`, `gold`.
- Hotkey for show / hide, default Ctrl+Shift+N.
- One checkbox hides the Blizzard loot banner, the gold toast and the item toasts.
- Remembers 100 entries by default, slider 20 to 300.
- Test tools for bonus loot and the gold toast.

## 1.0.3
- Bonus roll loot ("receives bonus loot") is captured, marked as bonus.
- Debug mode prints the reason for every skipped item. A render error is printed once instead of leaving a stale window.
- Gold handling removed from the addon.

## 1.0.2
- Settings rewritten with AceConfig: tabs, scrolling, number boxes on sliders, X and Y position that updates live.
- Hide Time checkbox and slider (5 to 300 s).
- Window anchored top left, grows down, 8 rows then scroll bar with "more" arrow, fixed header with buttons.
- Legendaries: no W button, orange highlight, sound, flash and Blizzard border for your own, checkbox for other classes' legendaries.
- Gear is detected at once without waiting for the item cache. Test uses made-up names only.

## 1.0.1
- First builds: loot window with item level, stats, whisper button, filters, ElvUI skin, tests.

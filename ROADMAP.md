# Audiopsychosis roadmap

Version 1.2, 27 December 2026. Made for Cyberpunk 2077 2.5.

## Next up

- [ ] **Search accepts more characters.** It only takes A-Z, digits and spaces today. Add punctuation (Don't, AC/DC) and accents (ç, ã), following the keyboard layout if the game exposes it. Where: `Character()` in `Panel.reds`.
- [ ] **Remove the debug logging.** The first time the panel opens in a session, about 180 lines describing the menu go to `gamelog.log`. Keep only errors and a few useful lines. Where: `Describe()` and `Explain()` in `Panel.reds`.

## Not tested in the real game yet

- [ ] Losing the internet mid-song, then getting it back.
- [ ] Changing a shortcut in Mod Settings: does its key picture change too? Keys without a picture should show as text, like `[F5]`.

## Later

- [ ] **Controller support.** Previous, pause, next and search only work from the keyboard.
- [ ] **Muffled sound from outside the car.** Today only volume and left/right balance change. Muffling means capturing and rerouting Spotify's audio, which is a big change.

## Before publishing it, if ever

- [ ] The client ID in `companion-config.json` belongs to a personal Spotify app. Check Spotify's current limit on users per app; other players will probably need their own ID and a setup guide.
- [ ] Check Spotify's branding and developer rules.

## Known limits

- Another mod that reads the keyboard directly can still react while a search is typed.
- The bars are not a real spectrum. They only move while music plays.

## How it fits together

| Part | Where | Job |
|---|---|---|
| Game scripts | `r6/scripts/Audiopsychosis` | Radio menu, panel, search, shortcuts |
| Link | `init.lua` in this folder | Passes messages between the scripts and the helper through files in this folder |
| Helper | `Audiopsychosis.exe` in this folder | Talks to Spotify, sets the volume, starts and closes the hidden Spotify app |
| Launcher | `red4ext/plugins/Audiopsychosis` | Starts the helper with the game |

The source is at https://github.com/drlopes/Audiopsychosis. This mod was made with AI: Claude wrote the code and drew the emblem, Daniel Lopes directed and tested it.

## Rules to keep

- Copy the menu's own pictures, colors and text sizes while the game runs. Don't draw lookalikes.
- Text sizes: 50 titles and songs, 42 labels, 38 hints and details, 20 fine print.
- No mention of Spotify on screen in the game.
- Block what a key does, never a specific key, so any key binding works.
- Never call `UnbindProperty` on a widget without color links. That was the 0.9 crash.
- The emblem follows the station icons: one pale color, thin even lines, a double outline, 200 units wide.
- Don't alter Spotify's cover art. The data shards are generated and only borrow its colors.

## When something breaks

- `companion.log` in this folder: the helper.
- `gamelog.log`, two folders up: the game scripts.
- `%LOCALAPPDATA%\REDEngine\ReportQueue`: the game's crash reports.
- The login is in `%LOCALAPPDATA%\Audiopsychosis\login.json`. Never share that file.

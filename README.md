# Audiopsychosis

> **This mod was made with AI.** All of the code, the emblem and most of the text on this page were made by Claude, Anthropic's AI model. Daniel Lopes came up with the mod, decided how it should work and look, and tested every version in the game. If you'd rather not use anything made with AI, this mod isn't for you, and that's completely fine.

A Cyberpunk 2077 mod that plays Spotify through the game's own car radio menu: playlists, liked songs, search, and playback controls in a panel that matches the game.

Made for game version 2.5. Plans and known limits are in [ROADMAP.md](ROADMAP.md).

## Requirements

- redscript, RED4ext, Cyber Engine Tweaks, Codeware and Mod Settings
- The Spotify desktop app, and a Spotify account that allows playback control
- A Spotify client ID (see below)

## Client ID

The mod signs in through a Spotify app that you register. The ID isn't in this repository.

1. Create an app at https://developer.spotify.com/dashboard with the redirect address `http://127.0.0.1:8898/callback`.
2. Copy `companion-config.example.json` to `companion-config.json` and put the client ID in it. Git ignores that file.

No client secret is used. Never commit `login.json`, which holds your sign-in.

## Build

On Linux or WSL, with Go, mingw-w64 and zip installed:

```
./build.sh
```

This writes `dist/Audiopsychosis-<version>.zip`, ready to install with Vortex. **That zip contains your client ID**, so don't share it as is.

`./test.sh` builds the mod and plays through a session with a pretend game, Spotify app and Spotify service. Its extra tools are listed at the top of the script.

## Layout

| Folder | What it is |
|---|---|
| `mod/` | Game scripts (redscript) and the Cyber Engine Tweaks link (`init.lua`), laid out as in the game folder |
| `helper/` | The program that talks to Spotify (Go, with some C for Windows audio) |
| `launcher/` | RED4ext plugin that starts the helper with the game |
| `tests/` | The pretend game, app and service. `json.lua` is by rxi (MIT) |
| `tools/logo.py` | Draws the emblem and writes `Logo.reds`. It has four designs; the skull is the one in use |

## New version

Update the version number wherever `grep -rn "1\.1" mod helper launcher ROADMAP.md` finds it, then commit and tag it (`git tag -a v1.2 -m "Audiopsychosis 1.2"`).

Versions up to 0.4 were called Native Spotify Radio. The source of 0.1 was not kept.

## License

MIT, see [LICENSE](LICENSE). Not affiliated with Spotify or CD PROJEKT RED.

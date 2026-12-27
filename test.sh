#!/bin/bash
# Plays through a whole session with a pretend game, a pretend Spotify app and a pretend
# Spotify web service, using the real helper, launcher and init.lua. No account is touched.
# Needs what build.sh needs, plus 64-bit Wine, Xvfb, PulseAudio, LuaJIT, Python 3 and curl.
# Read the output: it prints what happened, it does not judge it.
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
python3 tests/keys.py
./build.sh
WINE=${WINE:-$(command -v wine64 || command -v wine || echo /usr/lib/wine/wine64)}
run=$root/build/run; game="$run/Cyberpunk 2077"; mod="$game/bin/x64/plugins/cyber_engine_tweaks/mods/Audiopsychosis"
prefix=$run/wine; export FAKE_SPOTIFY_LOG="$run/spotify.txt"
mkdir -p "$game"; cp -r build/package/. "$game/"; touch "$FAKE_SPOTIFY_LOG"
CC=${CC:-x86_64-w64-mingw32-gcc}
$CC -O2 -w -municode -o "$run/x.exe" tests/game.c 2>/dev/null || $CC -O2 -w -o "$run/x.exe" tests/game.c
mv "$run/x.exe" "$game/bin/x64/Cyberpunk2077.exe"

# A private, silent sound device, so the volume code has something to act on.
mkdir -p "$run/pulse"; chmod 700 "$run/pulse"
export PULSE_SERVER="unix:$run/pulse/s"
printf 'load-module module-native-protocol-unix socket="%s" auth-anonymous=1\nload-module module-null-sink sink_name=silent\nset-default-sink silent\n' "$run/pulse/s" >"$run/pulse/config"
env HOME="$run/pulse" XDG_RUNTIME_DIR="$run/pulse" PULSE_SERVER= pulseaudio -n --daemonize=no --exit-idle-time=-1 -F "$run/pulse/config" >"$run/pulse.txt" 2>&1 & pulse=$!
Xvfb :77 >/dev/null 2>&1 & xvfb=$!
(cd tests && exec python3 mock.py) >"$run/mock.txt" 2>&1 & mock=$!
wine() { env -i HOME="$HOME" PATH=/usr/bin:/bin DISPLAY=:77 PULSE_SERVER="$PULSE_SERVER" WINEDEBUG=-all WINEPREFIX="$prefix" \
  FAKE_SPOTIFY_LOG="Z:$FAKE_SPOTIFY_LOG" NSR_TEST_API=http://127.0.0.1:9911 NSR_TEST_ACCOUNTS=http://127.0.0.1:9911 "$WINE" "$@"; }
trap 'touch "$game/bin/x64/quit"; sleep 1; kill $mock $xvfb $pulse 2>/dev/null || true' EXIT
wine cmd /c exit
apps=$(echo "$prefix"/drive_c/users/*/AppData/Local/Microsoft | tr ' ' '\n' | grep -v Public | head -1)/WindowsApps
mkdir -p "$apps"
$CC -O2 -w -mwindows -o "$apps/Spotify.exe" tests/spotify.c -lole32 -luuid

(cd "$game/bin/x64" && wine ./Cyberpunk2077.exe >"$run/game.txt" 2>&1 </dev/null) &
sleep 9
cat "$run/game.txt" "$FAKE_SPOTIFY_LOG"
python3 tests/login.py "$mod/companion.log"
(cd tests && timeout 150 luajit drive.lua "$mod")
echo "== quitting the game"
touch "$game/bin/x64/quit"; sleep 6
cat "$FAKE_SPOTIFY_LOG" "$mod/companion.log"

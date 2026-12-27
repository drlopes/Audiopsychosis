package main

/*
#cgo CFLAGS: -DUNICODE -D_UNICODE -D_WIN32_WINNT=0x0A00 -O2
#cgo LDFLAGS: -lole32 -luuid -luser32 -lshell32 -static
#include "platform_windows.h"
*/
import "C"

import (
	"fmt"
	"log"
	"os/exec"
	"runtime"
	"time"
)

func openURL(target string) error {
	if rehearsing() {
		return nil
	}
	return exec.Command("rundll32", "url.dll,FileProtocolHandler", target).Start()
}

func spotifyRunning() bool { return C.nsr_spotify_count() > 0 }

// launchSpotify starts the app without showing it. Its window would still pop up once
// loaded, so new windows are hidden while it settles.
func launchSpotify() bool {
	if C.nsr_launch_spotify() == 0 {
		return false
	}
	go func() {
		for end := time.Now().Add(60 * time.Second); time.Now().Before(end); {
			C.nsr_hide_windows()
			time.Sleep(60 * time.Millisecond)
		}
	}()
	return true
}

func closeSpotify() { C.nsr_close_spotify() }

func waitForGame(pid int) bool { return C.nsr_wait_process(C.uint(pid)) != 0 }

func findGame() int { return int(C.nsr_find_game()) }

// audioLoop applies the wanted loudness to Spotify's own entry in the Windows mixer.
// It only touches the left/right balance, never the volume slider the user sees.
func audioLoop(next func() (left, right float32), done <-chan struct{}, finished chan<- struct{}) {
	runtime.LockOSThread()
	defer close(finished)
	if C.nsr_audio_init() == 0 {
		log.Print("volume control is not available")
		return
	}
	defer C.nsr_audio_shutdown() // puts the balance back to normal
	tick := time.NewTicker(20 * time.Millisecond)
	defer tick.Stop()
	found := -1
	told, lines, quiet := "", 0, 0
	var checked, logged time.Time
	for {
		select {
		case <-done:
			return
		case <-tick.C:
			l, r := next()
			C.nsr_audio_apply(C.float(l), C.float(r))
			if n := int(C.nsr_audio_sessions()); n != found {
				found = n
				log.Printf("Spotify entries in the Windows mixer: %d", n)
			}
			// Could it be heard, and if not, why? Logged only when it changes.
			if found > 0 && time.Since(checked) > 2*time.Second {
				checked = time.Now()
				var text [1500]C.char
				var peak C.float
				C.nsr_audio_describe(&text[0], C.int(len(text)), &peak)
				quiet++ // a song can have a quiet moment
				if peak > 0.001 {
					quiet = 0
				}
				state := "making sound"
				if peak < 0 {
					state = "at an unknown level"
				} else if quiet > 2 {
					state = "silent"
				}
				now := fmt.Sprintf("Spotify is %s, the game asks for %.2f/%.2f, %s", state, l, r, C.GoString(&text[0]))
				if now != told && lines < 200 && time.Since(logged) > 10*time.Second {
					told, logged = now, checked
					lines++
					log.Print(now)
				}
			}
		}
	}
}

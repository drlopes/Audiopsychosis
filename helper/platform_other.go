//go:build !windows

package main

import "errors"

func openURL(string) error {
	if rehearsing() {
		return nil
	}
	return errors.New("only supported on Windows")
}
func spotifyRunning() bool { return true }
func launchSpotify() bool  { return false }
func closeSpotify()        {}
func waitForGame(int) bool { return false }
func findGame() int        { return 0 }
func audioLoop(next func() (float32, float32), done <-chan struct{}, finished chan<- struct{}) {
	<-done
	close(finished)
}

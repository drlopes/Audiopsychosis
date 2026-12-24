package main

import (
	"fmt"
	"log"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// gameState is what the game script last wrote to state.txt.
type gameState struct {
	session     string
	seq         int // last request the script had sent when it wrote this
	counter     int
	active      bool // Spotify is the current radio source
	playing     bool // and should be heard right now
	left, right float32
}

func parseState(text string) (gameState, bool) {
	var g gameState
	var magic, end string
	var active, playing, left, right int
	n, err := fmt.Sscanf(strings.TrimSpace(text), "%s %s %d %d %d %d %d %d %s",
		&magic, &g.session, &g.seq, &g.counter, &active, &playing, &left, &right, &end)
	if err != nil || n != 9 || magic != "nsr1" || end != "end" {
		return g, false
	}
	g.active, g.playing = active == 1, playing == 1
	g.left, g.right = clamp(left), clamp(right)
	return g, true
}

func clamp(v int) float32 { return float32(max(0, min(v, 1000))) / 1000 }

// player keeps Spotify in step with the game: paused in menus, right loudness, right side.
type player struct {
	s   *spotify
	dir string

	resumed func() // playback went on after a pause

	api sync.Mutex // one playback change at a time

	mu      sync.Mutex
	state   gameState
	fresh   time.Time // when the state last changed
	engaged bool      // the game started this playback
	playing bool      // what Spotify was last told
	since   int       // states written before this request are out of date
	retry   time.Time
	quiet   time.Time // when the game last went silent
	left    float32
	right   float32
}

func newPlayer(s *spotify, dir string) *player {
	return &player{s: s, dir: dir, left: 1, right: 1}
}

func (p *player) read() {
	data, err := os.ReadFile(filepath.Join(p.dir, "state.txt"))
	if err != nil {
		return
	}
	g, ok := parseState(string(data))
	if !ok {
		return
	}
	p.mu.Lock()
	if g.session != p.state.session {
		p.since = 0 // the game's scripts were reloaded and count from the start again
	}
	if g != p.state {
		p.state, p.fresh = g, time.Now()
	}
	p.mu.Unlock()
}

// audible says whether the game wants to hear Spotify. A game that stopped
// reporting (crashed, frozen) counts as silent. Call with mu held.
func (p *player) audible() bool {
	return p.state.active && p.state.playing && time.Since(p.fresh) < 3*time.Second
}

// loudness is asked every 20 ms and eases towards the target, so nothing clicks.
func (p *player) loudness() (float32, float32) {
	p.mu.Lock()
	defer p.mu.Unlock()
	left, right := float32(1), float32(1)
	if p.engaged {
		left, right = 0, 0
		if p.audible() || p.state.seq < p.since {
			left, right = p.state.left, p.state.right
		}
	}
	p.left, p.right = ease(p.left, left), ease(p.right, right)
	return p.left, p.right
}

func ease(from, to float32) float32 {
	next := from + (to-from)*0.25
	if d := next - to; d < 0.002 && d > -0.002 {
		return to
	}
	return next
}

// run follows the game until done is closed.
func (p *player) run(done <-chan struct{}) {
	tick := time.NewTicker(50 * time.Millisecond)
	defer tick.Stop()
	for {
		select {
		case <-done:
			return
		case <-tick.C:
			p.read()
			p.reconcile()
		}
	}
}

func (p *player) reconcile() {
	if !p.api.TryLock() {
		return // a song is being started right now
	}
	defer p.api.Unlock()
	p.mu.Lock()
	if !p.engaged || p.state.seq < p.since || time.Now().Before(p.retry) {
		p.mu.Unlock()
		return
	}
	want, active := p.audible(), p.state.active
	if want {
		p.quiet = time.Time{}
	}
	if want == p.playing {
		if !active {
			p.engaged = false
		}
		p.mu.Unlock()
		return
	}
	// It is already muted; only bother Spotify if this lasts, so flicking a
	// menu open and shut does not send a burst of commands.
	if !want && active {
		if p.quiet.IsZero() {
			p.quiet = time.Now()
		}
		if time.Since(p.quiet) < 400*time.Millisecond {
			p.mu.Unlock()
			return
		}
	}
	p.mu.Unlock()

	var err error
	if want {
		err = p.s.resume()
	} else {
		err = p.s.pause()
	}
	p.mu.Lock()
	defer p.mu.Unlock()
	if err != nil {
		log.Printf("could not pause or resume: %v", err)
		p.retry = time.Now().Add(3 * time.Second)
		return
	}
	p.playing = want
	if want && p.resumed != nil {
		p.resumed()
	}
}

// start runs something that begins playback on behalf of the game.
func (p *player) start(seq int, session string, begin func() error) error {
	p.api.Lock()
	defer p.api.Unlock()
	p.mu.Lock()
	if p.state.session != session {
		p.state = gameState{session: session}
	}
	p.since, p.engaged = seq, true
	p.mu.Unlock()
	err := begin()
	p.mu.Lock()
	defer p.mu.Unlock()
	if err == nil {
		p.playing = true
	}
	p.retry = time.Time{}
	return err
}

func (p *player) isEngaged() bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.engaged
}

// stop is called when the game has closed.
func (p *player) stop() {
	p.api.Lock()
	defer p.api.Unlock()
	p.mu.Lock()
	needed := p.engaged && p.playing
	p.mu.Unlock()
	if needed {
		if err := p.s.pause(); err != nil {
			log.Printf("could not pause: %v", err)
		}
	}
	p.mu.Lock()
	p.engaged, p.playing = false, false
	p.mu.Unlock()
}

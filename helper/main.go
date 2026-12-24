// Audiopsychosis helper 0.9.1
//
// Reads requests the game script writes to request.json, talks to Spotify's Web API,
// and writes answers to response.json. Audio is played by the normal Spotify app, which
// it starts hidden and closes again after the game.
package main

import (
	"encoding/json"
	"errors"
	"flag"
	"log"
	"net"
	"os"
	"path/filepath"
	"time"
)

type command struct {
	Seq     int    `json:"seq"`
	Command string `json:"command"`
	A       string `json:"a"`
	B       string `json:"b"`
}

type request struct {
	Session  string    `json:"session"`
	Commands []command `json:"commands"`
}

type row struct {
	Kind     int    `json:"kind"`
	ID       string `json:"id"`
	Title    string `json:"title"`
	Subtitle string `json:"subtitle"`
	Extra    string `json:"extra"`
	Position int    `json:"position"`
}

type reply struct {
	Seq   int    `json:"seq"`
	Type  string `json:"type"` // "list" or "now"
	Rows  []row  `json:"rows,omitempty"`
	Error string `json:"error,omitempty"`
}

type response struct {
	Session string  `json:"session"`
	Ack     int     `json:"ack"`
	Replies []reply `json:"replies"`
}

type bridge struct {
	dir     string
	session string
	last    int
	replies []reply
}

func (b *bridge) read() (request, bool) {
	var r request
	data, err := os.ReadFile(filepath.Join(b.dir, "request.json"))
	// A half-written file simply fails to parse and is read again on the next pass.
	if err != nil || json.Unmarshal(data, &r) != nil || r.Session == "" {
		return r, false
	}
	return r, true
}

func (b *bridge) write() {
	replies := b.replies
	if replies == nil {
		replies = []reply{}
	}
	data, err := json.Marshal(response{Session: b.session, Ack: b.last, Replies: replies})
	if err != nil {
		log.Printf("could not encode answer: %v", err)
		return
	}
	if err := replaceFile(filepath.Join(b.dir, "response.json"), data); err != nil {
		log.Printf("could not write answer: %v", err)
	}
}

// replaceFile swaps a file in one step, so the game never reads half of it.
func replaceFile(target string, data []byte) error {
	temp := target + ".tmp"
	var err error
	for attempt := 0; attempt < 20; attempt++ {
		if err = os.WriteFile(temp, data, 0o644); err == nil {
			if err = os.Rename(temp, target); err == nil {
				return nil
			}
		}
		time.Sleep(10 * time.Millisecond) // the game may be reading it right now
	}
	return err
}

// take returns the commands not handled yet and acknowledges them.
func (b *bridge) take() []command {
	r, ok := b.read()
	if !ok {
		return nil
	}
	if r.Session != b.session {
		b.session, b.last, b.replies = r.Session, 0, nil
	}
	var fresh []command
	for _, c := range r.Commands {
		if c.Seq > b.last {
			fresh = append(fresh, c)
			b.last = c.Seq
		}
	}
	if len(fresh) > 0 {
		b.write()
	}
	return fresh
}

func (b *bridge) answer(r reply) {
	b.replies = append(b.replies, r)
	if len(b.replies) > 6 {
		b.replies = b.replies[len(b.replies)-6:]
	}
	b.write()
}

func isList(c command) bool {
	return c.Command == "playlists" || c.Command == "tracks" || c.Command == "search"
}

func handle(s *spotify, p *player, t *tracker, session string, c command) reply {
	out := reply{Seq: c.Seq, Type: "now"}
	if isList(c) {
		out.Type = "list"
	}
	var err error
	switch c.Command {
	case "playlists":
		out.Rows, err = s.playlists()
	case "tracks":
		out.Rows, err = s.tracks(c.A, c.B)
	case "search":
		out.Rows, err = s.search(c.A)
	case "play":
		if err = p.start(c.Seq, session, func() error { return s.play(c.A, c.B) }); err == nil {
			t.changed(expected{c.B, s.known[c.B].label()})
		}
	case "playall":
		if err = p.start(c.Seq, session, func() error { return s.playAll(c.A) }); err == nil {
			t.changed(expected{})
		}
	case "next", "previous":
		if p.isEngaged() {
			if err = p.start(c.Seq, session, func() error { return s.skip(c.Command) }); err == nil {
				t.changed(expected{})
			}
		}
	default:
		err = errors.New("Unknown request")
	}
	if err != nil {
		log.Printf("%s failed: %v", c.Command, err)
		out.Error = userMessage(err)
	}
	return out
}

func loadClientID(dir string) (string, error) {
	data, err := os.ReadFile(filepath.Join(dir, "companion-config.json"))
	if err != nil {
		return "", err
	}
	var c struct {
		ClientID string `json:"client_id"`
	}
	if err := json.Unmarshal(data, &c); err != nil {
		return "", err
	}
	if c.ClientID == "" {
		return "", errors.New("client_id is empty")
	}
	return c.ClientID, nil
}

// guard makes sure only one helper runs. After a quick game restart the previous
// one may still be closing Spotify, so give it a moment.
func guard() (net.Listener, error) {
	var err error
	for end := time.Now().Add(20 * time.Second); time.Now().Before(end); time.Sleep(250 * time.Millisecond) {
		var l net.Listener
		if l, err = net.Listen("tcp", "127.0.0.1:48898"); err == nil {
			return l, nil
		}
	}
	return nil, err
}

func gameProcess(pid int) int {
	for end := time.Now().Add(10 * time.Minute); pid == 0 && time.Now().Before(end); time.Sleep(time.Second) {
		pid = findGame()
	}
	return pid
}

func serve(s *spotify, p *player, t *tracker, b *bridge, done <-chan struct{}) {
	for {
		select {
		case <-done:
			return
		case <-time.After(40 * time.Millisecond):
		}
		fresh := b.take()
		for i, c := range fresh {
			superseded := false
			for _, later := range fresh[i+1:] {
				superseded = superseded || (isList(c) && isList(later))
			}
			if !superseded {
				b.answer(handle(s, p, t, b.session, c))
			}
		}
	}
}

func main() {
	log.SetFlags(log.Ltime)
	exe, _ := os.Executable()
	dir := flag.String("dir", filepath.Dir(exe), "the mod's folder inside cyber_engine_tweaks\\mods")
	pid := flag.Int("game-pid", 0, "the game's process id; without it, waits for the game to start")
	flag.Parse()

	// Vortex keeps a second copy in its staging folder; that one can't reach the game.
	if _, err := os.Stat(filepath.Join(*dir, "..", "..", "..", "..", "Cyberpunk2077.exe")); err != nil {
		log.Fatal("this copy is not inside the game folder")
	}
	lock, err := guard()
	if err != nil {
		log.Fatal("the helper is already running")
	}
	defer lock.Close()
	if f, err := os.Create(filepath.Join(*dir, "companion.log")); err == nil {
		defer f.Close()
		log.SetOutput(f)
	}
	log.Print("Audiopsychosis helper 0.9.1")

	clientID, err := loadClientID(*dir)
	if err != nil {
		log.Fatalf("could not read companion-config.json: %v", err)
	}
	game := gameProcess(*pid)
	if game == 0 {
		log.Print("the game was not started")
		return
	}

	s := newSpotify(clientID)
	p := newPlayer(s, *dir)
	t := newTracker(s, p, *dir)
	p.resumed = t.resumed
	b := &bridge{dir: *dir}
	// Requests from before the helper started are stale.
	if r, ok := b.read(); ok {
		b.session = r.Session
		for _, c := range r.Commands {
			b.last = max(b.last, c.Seq)
		}
	}
	done, audioFinished := make(chan struct{}), make(chan struct{})
	go s.connect()
	go serve(s, p, t, b, done)
	go p.run(done)
	go t.run(done)
	go audioLoop(p.loudness, done, audioFinished)

	if !waitForGame(game) {
		log.Print("could not watch the game process")
	}
	log.Print("the game has closed")
	p.stop()
	close(done)
	select {
	case <-audioFinished:
	case <-time.After(3 * time.Second):
	}
	if s.launched.Load() {
		log.Print("closing Spotify")
		closeSpotify()
	}
	log.Print("bye")
}

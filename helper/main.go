// Native Spotify Radio companion 0.3
//
// Reads requests the game script writes to request.json, talks to Spotify's Web API,
// and writes answers to response.json. Audio is played by the normal Spotify app.
package main

import (
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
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
}

type reply struct {
	Seq     int    `json:"seq"`
	Type    string `json:"type"` // "list" or "now"
	Rows    []row  `json:"rows,omitempty"`
	URI     string `json:"uri,omitempty"`
	Title   string `json:"title,omitempty"`
	Artist  string `json:"artist,omitempty"`
	Playing bool   `json:"playing"`
	Error   string `json:"error,omitempty"`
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
	target := filepath.Join(b.dir, "response.json")
	temp := target + ".tmp"
	for attempt := 0; attempt < 20; attempt++ {
		if err = os.WriteFile(temp, data, 0o644); err == nil {
			if err = os.Rename(temp, target); err == nil {
				return
			}
		}
		time.Sleep(10 * time.Millisecond) // the game may be reading it right now
	}
	log.Printf("could not write answer: %v", err)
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

func isList(c command) bool { return c.Command == "playlists" || c.Command == "tracks" }

func handle(s *spotify, c command) reply {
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
	case "play":
		out.URI, out.Title, out.Artist, err = s.play(c.A, c.B)
		out.Playing = err == nil
	case "playall":
		out.URI, out.Title, out.Artist, err = s.playAll(c.A)
		out.Playing = err == nil
	case "pause":
		err = s.pause()
	case "now":
		out.URI, out.Title, out.Artist, out.Playing, err = s.now()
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

func fail(format string, args ...any) {
	log.Printf(format, args...)
	fmt.Println("\nPress Enter to close.")
	fmt.Scanln()
	os.Exit(1)
}

func main() {
	log.SetFlags(log.Ltime)
	exe, _ := os.Executable()
	dir := flag.String("dir", filepath.Dir(exe), "the mod's folder inside cyber_engine_tweaks\\mods")
	noOpen := flag.Bool("no-open", false, "do not start the Spotify app")
	flag.Parse()

	// Vortex keeps a second copy in its staging folder; that one can't reach the game.
	if _, err := os.Stat(filepath.Join(*dir, "..", "..", "..", "..", "Cyberpunk2077.exe")); err != nil {
		fail("This copy is not inside the game folder.\nStart the one in:\n  Cyberpunk 2077\\bin\\x64\\plugins\\cyber_engine_tweaks\\mods\\NativeSpotifyRadio")
	}
	// Holding this local port stops two copies from running at once.
	guard, err := net.Listen("tcp", "127.0.0.1:48898")
	if err != nil {
		fail("The companion is already running.")
	}
	defer guard.Close()

	if f, err := os.Create(filepath.Join(*dir, "companion.log")); err == nil {
		defer f.Close()
		log.SetOutput(io.MultiWriter(os.Stdout, f))
	}
	log.Print("Native Spotify Radio companion 0.3")

	clientID, err := loadClientID(*dir)
	if err != nil {
		fail("Could not read companion-config.json: %v", err)
	}
	s := newSpotify(clientID)
	go s.connect(!*noOpen)

	b := &bridge{dir: *dir}
	// Requests from before the companion started are stale.
	if r, ok := b.read(); ok {
		b.session = r.Session
		for _, c := range r.Commands {
			b.last = max(b.last, c.Seq)
		}
	}
	for {
		fresh := b.take()
		for i, c := range fresh {
			superseded := false
			for _, later := range fresh[i+1:] {
				superseded = superseded || (isList(c) && isList(later))
			}
			if !superseded {
				b.answer(handle(s, c))
			}
		}
		time.Sleep(50 * time.Millisecond)
	}
}

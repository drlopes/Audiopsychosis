package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const (
	likedID  = "liked"
	searchID = "search"
	pageSize = 100
)

// friendly errors are shown in the game as they are.
type friendly string

func (f friendly) Error() string { return string(f) }

const errNoDevice = friendly("Spotify is not ready on this PC yet")

type apiError struct {
	status  int
	message string
}

func (e apiError) Error() string { return fmt.Sprintf("Spotify answered %d: %s", e.status, e.message) }

func userMessage(err error) string {
	var f friendly
	if errors.As(err, &f) {
		return string(f)
	}
	var a apiError
	if errors.As(err, &a) {
		return fmt.Sprintf("Spotify refused the request (%d)", a.status)
	}
	return "Could not reach Spotify"
}

func statusOf(err error) int {
	var a apiError
	if errors.As(err, &a) {
		return a.status
	}
	return 0
}

type track struct {
	URI     string `json:"uri"`
	Name    string `json:"name"`
	Artists []struct {
		Name string `json:"name"`
	} `json:"artists"`
	Show *struct {
		Name string `json:"name"`
	} `json:"show"`
	Duration int `json:"duration_ms"`
	Album    struct {
		Name   string       `json:"name"`
		Images []coverImage `json:"images"`
	} `json:"album"`
}

func (t track) artist() string {
	if t.Show != nil {
		return t.Show.Name
	}
	var names []string
	for _, a := range t.Artists {
		if a.Name != "" {
			names = append(names, a.Name)
		}
	}
	return strings.Join(names, ", ")
}

type trackPage struct {
	Next  *string `json:"next"`
	Items *[]struct {
		IsLocal bool   `json:"is_local"`
		Item    *track `json:"item"`  // playlists
		Track   *track `json:"track"` // liked songs, and the old name in playlists
	} `json:"items"`
}

type spotify struct {
	auth   *auth
	api    string
	client *http.Client

	mu     sync.Mutex
	known  map[string]track // uri -> details, for titles
	liked  []string         // liked song uris loaded so far, in order
	found  []string         // songs of the last search
	device string

	user         string
	noCollection bool

	launched   atomic.Bool // this program started the app, so it also closes it
	launchedAt atomic.Int64
}

func env(name, fallback string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return fallback
}

func newSpotify(clientID string) *spotify {
	client := &http.Client{Timeout: 10 * time.Second}
	return &spotify{
		auth:   newAuth(clientID, client),
		api:    env("NSR_TEST_API", "https://api.spotify.com/v1"),
		client: client,
		known:  map[string]track{},
	}
}

// connect gets the Spotify app going, then logs in.
func (s *spotify) connect() {
	s.ensureApp()
	if err := s.auth.start(); err != nil {
		if errors.Is(err, errOffline) {
			log.Printf("could not reach Spotify yet, will keep trying when the game asks: %v", err)
			return
		}
		log.Printf("login failed, restart the game to try again: %v", err)
		return
	}
	log.Print("connected to Spotify")
}

// ensureApp starts Spotify out of sight unless it is already running.
func (s *spotify) ensureApp() {
	if spotifyRunning() {
		return
	}
	log.Print("starting Spotify hidden")
	if !launchSpotify() {
		log.Print("could not start Spotify")
		return
	}
	s.launched.Store(true)
	s.launchedAt.Store(time.Now().Unix())
}

func (s *spotify) call(method, path string, body, out any) error {
	for attempt := 0; ; attempt++ {
		token, err := s.auth.token(attempt > 0)
		if err != nil {
			return err
		}
		var reader io.Reader
		if body != nil {
			data, err := json.Marshal(body)
			if err != nil {
				return err
			}
			reader = bytes.NewReader(data)
		}
		target := path
		if !strings.HasPrefix(path, "http") {
			target = s.api + path
		}
		req, err := http.NewRequest(method, target, reader)
		if err != nil {
			return err
		}
		req.Header.Set("Authorization", "Bearer "+token)
		if body != nil {
			req.Header.Set("Content-Type", "application/json")
		}
		res, err := s.client.Do(req)
		if err != nil {
			return err
		}
		data, err := io.ReadAll(io.LimitReader(res.Body, 16<<20))
		res.Body.Close()
		if err != nil {
			return err
		}
		switch {
		case res.StatusCode == http.StatusUnauthorized && attempt == 0:
			continue
		case res.StatusCode == http.StatusTooManyRequests:
			wait := res.Header.Get("Retry-After")
			log.Printf("rate limited, retry after %q seconds", wait)
			if wait == "" {
				return friendly("Spotify asks to slow down, try again soon")
			}
			return friendly("Spotify asks to slow down, wait " + wait + "s")
		case res.StatusCode >= 300:
			var e struct {
				Error struct {
					Message string `json:"message"`
				} `json:"error"`
			}
			_ = json.Unmarshal(data, &e)
			return apiError{res.StatusCode, e.Error.Message}
		}
		if out == nil || res.StatusCode == http.StatusNoContent || len(bytes.TrimSpace(data)) == 0 {
			return nil
		}
		return json.Unmarshal(data, out)
	}
}

func (s *spotify) playlists() ([]row, error) {
	rows := []row{
		{Kind: 6, Title: "Search Spotify"},
		{Kind: 1, ID: likedID, Title: "Liked Songs", Subtitle: "Your collection"},
	}
	for offset := 0; offset < 500; offset += 50 {
		var page struct {
			Next  *string `json:"next"`
			Items []*struct {
				ID    string `json:"id"`
				Name  string `json:"name"`
				Owner struct {
					Name string `json:"display_name"`
				} `json:"owner"`
				Items struct {
					Total int `json:"total"`
				} `json:"items"`
			} `json:"items"`
		}
		if err := s.call("GET", fmt.Sprintf("/me/playlists?limit=50&offset=%d", offset), nil, &page); err != nil {
			return nil, err
		}
		for _, p := range page.Items {
			if p == nil || p.ID == "" {
				continue
			}
			name := p.Name
			if strings.TrimSpace(name) == "" {
				name = "Untitled playlist"
			}
			entry := row{Kind: 1, ID: p.ID, Title: fit(name, 32), Subtitle: fit(p.Owner.Name, 24)}
			if p.Items.Total > 0 {
				entry.Extra = fmt.Sprintf("%d tracks", p.Items.Total)
			}
			rows = append(rows, entry)
		}
		if page.Next == nil {
			break
		}
	}
	return rows, nil
}

func (s *spotify) tracks(playlist, from string) ([]row, error) {
	offset, err := strconv.Atoi(from)
	if err != nil || offset < 0 {
		return nil, errors.New("bad offset")
	}
	step, path := pageSize, "/playlists/"+url.PathEscape(playlist)+"/items?additional_types=track,episode"
	if playlist == likedID {
		step, path = 50, "/me/tracks?"
	}
	rows := []row{}
	var uris []string
	more := true
	end := offset + pageSize
	for ; offset < end && more; offset += step {
		var page trackPage
		err := s.call("GET", fmt.Sprintf("%s&limit=%d&offset=%d", path, step, offset), nil, &page)
		if playlist != likedID {
			st := statusOf(err)
			// Spotify only shares the contents of the user's own playlists.
			if st == http.StatusForbidden || st == http.StatusNotFound || (err == nil && page.Items == nil) {
				return []row{
					{Kind: 5, ID: playlist, Title: "Play this playlist"},
					{Kind: 4, Title: "Spotify hides its song list"},
				}, nil
			}
		}
		if err != nil {
			return nil, err
		}
		if page.Items != nil {
			for place, item := range *page.Items {
				t := item.Item
				if t == nil {
					t = item.Track
				}
				if t == nil || t.URI == "" || item.IsLocal || strings.HasPrefix(t.URI, "spotify:local:") {
					continue
				}
				s.known[t.URI] = *t
				uris = append(uris, t.URI)
				rows = append(rows, t.row(offset+place+1))
			}
		}
		more = page.Next != nil
	}
	if playlist == likedID {
		if from == "0" {
			s.liked = nil
		}
		s.liked = append(s.liked, uris...)
	}
	if more {
		rows = append(rows, row{Kind: 3, ID: strconv.Itoa(offset), Title: "Load more songs"})
	}
	return rows, nil
}

// findDevice picks the Spotify app on this PC.
func (s *spotify) findDevice() (string, error) {
	var out struct {
		Devices []struct {
			ID         *string `json:"id"`
			Name       string  `json:"name"`
			Type       string  `json:"type"`
			Active     bool    `json:"is_active"`
			Restricted bool    `json:"is_restricted"`
		} `json:"devices"`
	}
	if err := s.call("GET", "/me/player/devices", nil, &out); err != nil {
		return "", err
	}
	host, _ := os.Hostname()
	var computers []string
	active := ""
	for _, d := range out.Devices {
		if d.ID == nil || d.Restricted || !strings.EqualFold(d.Type, "Computer") {
			continue
		}
		if strings.EqualFold(d.Name, host) {
			return *d.ID, nil
		}
		computers = append(computers, *d.ID)
		if d.Active {
			active = *d.ID
		}
	}
	if len(computers) == 1 {
		return computers[0], nil
	}
	if active != "" {
		return active, nil
	}
	return "", errNoDevice
}

func (s *spotify) setDevice(id string) {
	s.mu.Lock()
	s.device = id
	s.mu.Unlock()
}

// withDevice runs call with the Spotify app on this PC as its target. If the app was
// only just started, or was closed by the user, it waits for it to come up.
func (s *spotify) withDevice(call func(device string) error) error {
	deadline := time.Now().Add(20 * time.Second)
	for attempt := 0; ; attempt++ {
		s.mu.Lock()
		device := s.device
		s.mu.Unlock()
		var err error
		if device == "" {
			if device, err = s.findDevice(); err == nil {
				s.setDevice(device)
			}
		}
		if err == nil {
			err = call(device)
			if statusOf(err) != http.StatusNotFound {
				return err
			}
			// Spotify was restarted and has a new device id.
			s.setDevice("")
			if attempt == 0 {
				continue
			}
			err = errNoDevice
		}
		if !errors.Is(err, errNoDevice) {
			return err
		}
		s.ensureApp()
		starting := time.Since(time.Unix(s.launchedAt.Load(), 0)) < 45*time.Second
		if !starting || time.Now().After(deadline) {
			return errNoDevice
		}
		time.Sleep(time.Second)
	}
}

func (s *spotify) startPlayback(body any) error {
	return s.withDevice(func(device string) error {
		return s.call("PUT", "/me/player/play?device_id="+url.QueryEscape(device), body, nil)
	})
}

func (s *spotify) resume() error {
	err := s.startPlayback(nil)
	// Already playing.
	if statusOf(err) == http.StatusForbidden {
		return nil
	}
	return err
}

func (s *spotify) skip(direction string) error {
	return s.withDevice(func(device string) error {
		return s.call("POST", "/me/player/"+direction+"?device_id="+url.QueryEscape(device), nil, nil)
	})
}

func (s *spotify) play(playlist, uri string) error {
	var err error
	switch playlist {
	case likedID:
		err = s.playLiked(uri)
	case searchID:
		err = s.startPlayback(map[string]any{"uris": from(s.found, uri, 20)})
	default:
		err = s.startPlayback(map[string]any{"context_uri": "spotify:playlist:" + playlist, "offset": map[string]string{"uri": uri}})
	}
	if err == nil {
		log.Printf("playing: %s", s.known[uri].label())
	}
	return err
}

func (s *spotify) playAll(playlist string) error {
	return s.startPlayback(map[string]any{"context_uri": "spotify:playlist:" + playlist})
}

func (s *spotify) pause() error {
	err := s.call("PUT", "/me/player/pause", nil, nil)
	// Already paused, or nothing to pause.
	if st := statusOf(err); st == http.StatusForbidden || st == http.StatusNotFound {
		return nil
	}
	return err
}

package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"image"
	_ "image/jpeg"
	_ "image/png"
	"io"
	"log"
	"math"
	"math/rand/v2"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync/atomic"
	"time"
)

// nowPlaying is what the game draws: now.json, rewritten whenever something changes.
type nowPlaying struct {
	Serial   int          `json:"serial"`
	URI      string       `json:"uri"`
	Title    string       `json:"title"`
	Artist   string       `json:"artist"`
	Album    string       `json:"album"`
	Label    string       `json:"label"`
	Code     string       `json:"code"`
	Glyph    string       `json:"glyph"`
	Colors   [][3]float64 `json:"colors"`
	Next     []string     `json:"next"`
	Duration float64      `json:"duration"`
	Position float64      `json:"position"`
	At       int64        `json:"at"` // unix seconds when Position was measured
}

// fit shortens text to a width in characters; East Asian characters count double.
func fit(text string, width int) string {
	used := 0
	for i, r := range text {
		w := 1
		if r >= 0x1100 && (r <= 0x115f || r >= 0x2e80 && r <= 0xd7a3 || r >= 0xf900 && r <= 0xfaff || r >= 0xfe30 && r <= 0xfe6f || r >= 0xff00 && r <= 0xff60) {
			w = 2
		}
		if used+w > width {
			return strings.TrimSpace(text[:i]) + "..."
		}
		used += w
	}
	return text
}

func clock(ms int) string {
	if ms <= 0 {
		return ""
	}
	return fmt.Sprintf("%d:%02d", ms/60000, ms/1000%60)
}

// ---------------------------------------------------------------- the shard

const shardSize = 32

// shard draws a glyph that belongs to one song: the same song always gives the same one.
// Digits: 0 empty, 1 edge, 2 body, 3 core, 4 traces.
func shard(uri string) string {
	sum := sha256.Sum256([]byte(uri))
	rnd := rand.New(rand.NewChaCha8(sum))
	const half = shardSize / 2
	var body [shardSize][half]bool // mirrored left to right; column 0 is the middle
	cx, cy := 0.0, float64(shardSize-1)/2
	stretch, spikes := 0.75+rnd.Float64()*0.6, float64(2+rnd.IntN(4))
	turn, depth := rnd.Float64()*math.Pi, 0.12+rnd.Float64()*0.22
	for y := range body {
		for x := range body[y] {
			dx, dy := (float64(x)-cx)*stretch, float64(y)-cy
			angle := math.Atan2(dy, dx+0.001)
			reach := 11.5 * (1 + depth*math.Cos(spikes*2*angle+turn))
			body[y][x] = math.Hypot(dx, dy)/reach < 1.05-0.5*rnd.Float64()
		}
	}
	at := func(y, x int) bool {
		if x < 0 {
			x = -x - 1
		}
		return y >= 0 && y < shardSize && x < half && body[y][x]
	}
	for range 2 { // melt the noise into solid plates
		var next [shardSize][half]bool
		for y := range body {
			for x := range body[y] {
				n := 0
				for j := -1; j <= 1; j++ {
					for i := -1; i <= 1; i++ {
						if (i != 0 || j != 0) && at(y+j, x+i) {
							n++
						}
					}
				}
				next[y][x] = n >= 5 || n == 4 && body[y][x]
			}
		}
		body = next
	}
	for range 5 { // cut slits, so it reads as a machine and not as a blob
		y, x, long := rnd.IntN(shardSize-8)+4, rnd.IntN(half-3), rnd.IntN(6)+3
		for i := range long {
			if rnd.IntN(2) == 0 && x+i < half {
				body[y][x+i] = false
			}
			if y+i < shardSize && i < long-2 {
				body[y+i][x] = false
			}
		}
	}
	var out [shardSize][half]byte
	core := rnd.IntN(8) + 12
	for y := range body {
		for x := range body[y] {
			switch {
			case !body[y][x]:
				out[y][x] = '0'
			case !at(y-1, x) || !at(y+1, x) || !at(y, x-1) || !at(y, x+1):
				out[y][x] = '1'
			case math.Hypot(float64(x), float64(y-core)) < 3.4:
				out[y][x] = '3'
			default:
				out[y][x] = '2'
			}
		}
	}
	for range 7 { // circuit traces running out to the border
		y, x := rnd.IntN(shardSize-4)+2, half-1
		for x > 0 && out[y][x] == '0' {
			out[y][x] = '4'
			if rnd.IntN(4) == 0 && y > 1 && y < shardSize-2 {
				y += rnd.IntN(3) - 1
				if out[y][x] == '0' {
					out[y][x] = '4'
				}
			}
			x--
		}
	}
	var b strings.Builder
	for y := range out {
		for x := half - 1; x >= 0; x-- {
			b.WriteByte(out[y][x])
		}
		b.Write(out[y][:])
	}
	return b.String()
}

func shardCode(uri string) string {
	sum := sha256.Sum256([]byte(uri))
	h := strings.ToUpper(hex.EncodeToString(sum[:4]))
	return h[:4] + "-" + h[4:]
}

// ------------------------------------------------------------------ colors

func toHSL(r, g, b float64) (h, s, l float64) {
	hi, lo := max(r, g, b), min(r, g, b)
	l = (hi + lo) / 2
	d := hi - lo
	if d < 1e-6 {
		return 0, 0, l
	}
	s = d / (1 - math.Abs(2*l-1))
	switch hi {
	case r:
		h = math.Mod((g-b)/d+6, 6)
	case g:
		h = (b-r)/d + 2
	default:
		h = (r-g)/d + 4
	}
	return h * 60, min(s, 1), l
}

func fromHSL(h, s, l float64) [3]float64 {
	c := (1 - math.Abs(2*l-1)) * s
	x := c * (1 - math.Abs(math.Mod(h/60, 2)-1))
	var v [3]float64
	switch int(h/60) % 6 {
	case 0:
		v = [3]float64{c, x, 0}
	case 1:
		v = [3]float64{x, c, 0}
	case 2:
		v = [3]float64{0, c, x}
	case 3:
		v = [3]float64{0, x, c}
	case 4:
		v = [3]float64{x, 0, c}
	default:
		v = [3]float64{c, 0, x}
	}
	for i := range v {
		v[i] = math.Round((v[i]+l-c/2)*1000) / 1000
	}
	return v
}

// palette turns a cover into four neon tones: accent, body, core, traces.
// Only colors are taken from the picture; the picture itself is never shown.
func palette(img image.Image) [][3]float64 {
	var weight [36]float64
	if img != nil {
		b := img.Bounds()
		for y := b.Min.Y; y < b.Max.Y; y++ {
			for x := b.Min.X; x < b.Max.X; x++ {
				r, g, bl, _ := img.At(x, y).RGBA()
				h, s, l := toHSL(float64(r)/65535, float64(g)/65535, float64(bl)/65535)
				if l > 0.08 && l < 0.95 {
					weight[int(h/10)%36] += s * s * (1 - math.Abs(l-0.5))
				}
			}
		}
	}
	order := make([]int, 36)
	total := 0.0
	for i := range order {
		order[i] = i
		total += weight[i]
	}
	sort.SliceStable(order, func(a, b int) bool { return weight[order[a]] > weight[order[b]] })
	first := float64(order[0])*10 + 5
	second := math.Mod(first+165, 360)
	if total < 8 { // black and white cover: cold cyan and red, like the city
		first, second = 187, 355
	} else {
		for _, o := range order[1:] {
			h := float64(o)*10 + 5
			gap := math.Abs(h - first)
			if gap = min(gap, 360-gap); gap >= 50 && weight[o] > weight[order[0]]*0.12 {
				second = h
				break
			}
		}
	}
	// Blues need more light than yellows to look equally bright.
	light := 0.60
	if first > 215 && first < 290 {
		light = 0.72
	}
	return [][3]float64{
		fromHSL(first, 0.95, light),
		fromHSL(first, 0.75, light*0.42),
		fromHSL(second, 0.95, 0.66),
		fromHSL(first, 0.45, 0.30),
	}
}

type coverImage struct {
	URL   string `json:"url"`
	Width int    `json:"width"`
}

// cover fetches the smallest version, only from Spotify's own image servers.
func (s *spotify) cover(images []coverImage) image.Image {
	if len(images) == 0 {
		return nil
	}
	best := images[0]
	for _, i := range images {
		if i.Width >= 60 && (i.Width < best.Width || best.Width < 60) {
			best = i
		}
	}
	u, err := url.Parse(best.URL)
	if err != nil || !rehearsing() && (u.Scheme != "https" || !(strings.HasSuffix(u.Host, ".scdn.co") || strings.HasSuffix(u.Host, ".spotifycdn.com"))) {
		return nil
	}
	res, err := s.client.Get(best.URL)
	if err != nil {
		return nil
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return nil
	}
	data, err := io.ReadAll(io.LimitReader(res.Body, 4<<20))
	if err != nil {
		return nil
	}
	if c, _, err := image.DecodeConfig(bytes.NewReader(data)); err != nil || c.Width > 1000 || c.Height > 1000 {
		return nil
	}
	img, _, err := image.Decode(bytes.NewReader(data))
	if err != nil {
		return nil
	}
	return img
}

// -------------------------------------------------------------- the tracker

// tracker keeps now.json current without asking Spotify more than it has to:
// after every change made by the game, and when the running song should be over.
type expected struct{ uri, label string }

type tracker struct {
	s      *spotify
	p      *player
	path   string
	kick   chan expected
	serial int
	last   nowPlaying
	shown  atomic.Value // expected: the song now.json talks about
}

func newTracker(s *spotify, p *player, dir string) *tracker {
	t := &tracker{s: s, p: p, path: filepath.Join(dir, "now.json"), kick: make(chan expected, 4)}
	_ = os.Remove(t.path)
	return t
}

// changed is called when the game started, skipped or resumed something. An empty
// value means "whatever comes next".
func (t *tracker) changed(e expected) {
	select {
	case t.kick <- e:
	default:
	}
}

func (t *tracker) resumed() {
	e, _ := t.shown.Load().(expected)
	t.changed(e)
}

func (t *tracker) run(done <-chan struct{}) {
	wait := time.Hour
	for {
		select {
		case <-done:
			return
		case e := <-t.kick:
			wait = t.refresh(e, true)
		case <-time.After(wait):
			wait = t.refresh(expected{}, false)
		}
	}
}

type playback struct {
	Progress int    `json:"progress_ms"`
	Playing  bool   `json:"is_playing"`
	Item     *track `json:"item"`
	Device   struct {
		Name   string `json:"name"`
		Type   string `json:"type"`
		Volume *int   `json:"volume_percent"`
	} `json:"device"`
}

func (s *spotify) playback() (playback, error) {
	var out playback
	err := s.call("GET", "/me/player?additional_types=track,episode", nil, &out)
	if err == nil && out.Device.Type != "" {
		s.noteDevice(out)
	}
	if err == nil && !strings.EqualFold(out.Device.Type, "Computer") {
		out.Item = nil
	}
	return out, err
}

// noteDevice logs where Spotify plays and how loud its own volume bar is, when that changes.
func (s *spotify) noteDevice(p playback) {
	volume := "unknown volume"
	if p.Device.Volume != nil {
		volume = fmt.Sprintf("Spotify's own volume at %d%%", *p.Device.Volume)
	}
	now := fmt.Sprintf("Spotify plays on %q (%s), %s", p.Device.Name, p.Device.Type, volume)
	s.mu.Lock()
	changed := now != s.told
	s.told = now
	s.mu.Unlock()
	if changed {
		log.Print(now)
	}
}

func (s *spotify) upNext() []string {
	var out struct {
		Queue []track `json:"queue"`
	}
	if err := s.call("GET", "/me/player/queue", nil, &out); err != nil {
		return []string{}
	}
	next := []string{}
	for _, t := range out.Queue[:min(3, len(out.Queue))] {
		next = append(next, fit(t.label(), 44))
	}
	return next
}

func (t track) label() string {
	if a := t.artist(); a != "" {
		return t.Name + " - " + a
	}
	return t.Name
}

func (e expected) matches(t track) bool {
	return e.uri != "" && (t.URI == e.uri || t.label() == e.label)
}

// refresh asks Spotify what is on and says how long that answer stays true.
func (t *tracker) refresh(e expected, asked bool) time.Duration {
	if !t.p.isEngaged() {
		return time.Hour
	}
	var state playback
	var err error
	// Right after a command Spotify still reports the old song for a moment.
	for try := 0; try < 6; try++ {
		if asked {
			time.Sleep(350 * time.Millisecond)
		}
		if state, err = t.s.playback(); err != nil {
			log.Printf("could not read the current song: %v", err)
			return 15 * time.Second
		}
		if !asked || state.Item != nil && (e.matches(*state.Item) || e.uri == "" && state.Item.URI != t.last.URI) {
			break
		}
	}
	if state.Item == nil {
		return 10 * time.Second
	}
	item := *state.Item
	now := nowPlaying{
		URI: item.URI, Title: fit(item.Name, 26), Artist: fit(item.artist(), 42), Album: fit(item.Album.Name, 52),
		Label: item.label(), Code: shardCode(item.URI), Duration: float64(item.Duration) / 1000,
		Position: float64(state.Progress) / 1000, At: time.Now().Unix(),
	}
	if e.uri != "" && e.matches(item) {
		// Spotify sometimes plays a regional twin with another id; the list knows the one picked.
		now.URI = e.uri
	}
	if now.Label == t.last.Label && t.last.Glyph != "" {
		now.Glyph, now.Colors, now.Code = t.last.Glyph, t.last.Colors, t.last.Code
	} else {
		now.Glyph, now.Colors = shard(item.URI), palette(t.s.cover(item.Album.Images))
	}
	now.Next = t.s.upNext()
	t.serial++
	now.Serial = t.serial
	t.last = now
	t.shown.Store(expected{now.URI, now.Label})
	data, _ := json.Marshal(now)
	if err := replaceFile(t.path, data); err != nil {
		log.Printf("could not write the current song: %v", err)
	}
	if !state.Playing {
		return 30 * time.Second
	}
	left := time.Duration(item.Duration-state.Progress)*time.Millisecond + 900*time.Millisecond
	return max(2*time.Second, min(left, 45*time.Second))
}

// ------------------------------------------------------------------ search

func (s *spotify) search(query string) ([]row, error) {
	rows := []row{}
	var songs []track
	var lists []*struct {
		ID   string `json:"id"`
		Name string `json:"name"`
	}
	for page := range 2 {
		kinds := "track,playlist"
		if page > 0 {
			kinds = "track"
		}
		var out struct {
			Tracks struct {
				Items []*track `json:"items"`
			} `json:"tracks"`
			Playlists struct {
				Items json.RawMessage `json:"items"`
			} `json:"playlists"`
		}
		q := url.Values{"q": {query}, "type": {kinds}, "limit": {"10"}, "offset": {fmt.Sprint(page * 10)}}
		if err := s.call("GET", "/search?"+q.Encode(), nil, &out); err != nil {
			if page > 0 {
				break
			}
			return nil, err
		}
		for _, t := range out.Tracks.Items {
			if t != nil && t.URI != "" {
				songs = append(songs, *t)
			}
		}
		if page == 0 && len(out.Playlists.Items) > 0 {
			_ = json.Unmarshal(out.Playlists.Items, &lists)
		}
		if len(out.Tracks.Items) < 10 {
			break
		}
	}
	s.found = nil
	for i, t := range songs {
		s.known[t.URI] = t
		s.found = append(s.found, t.URI)
		rows = append(rows, t.row(i+1))
	}
	for _, l := range lists {
		if l == nil || l.ID == "" {
			continue
		}
		rows = append(rows, row{Kind: 1, ID: l.ID, Title: fit(l.Name, 28), Subtitle: "Playlist"})
	}
	if len(rows) == 0 {
		return []row{{Kind: 4, Title: "Nothing found"}}, nil
	}
	return rows, nil
}

func (t track) row(position int) row {
	return row{Kind: 2, ID: t.URI, Title: fit(t.Name, 24), Subtitle: fit(t.artist(), 18), Extra: clock(t.Duration), Position: position}
}

// ------------------------------------------------------------- liked songs

// playLiked starts the whole Liked Songs collection at one song. Spotify does not
// document this kind of address, so the result is checked; if it is not what was
// asked for, the known way is used, which stops after the songs sent along.
func (s *spotify) playLiked(uri string) error {
	if s.user == "" {
		var me struct {
			ID string `json:"id"`
		}
		if err := s.call("GET", "/me", nil, &me); err == nil {
			s.user = me.ID
		}
	}
	if s.user != "" && !s.noCollection {
		err := s.startPlayback(map[string]any{
			"context_uri": "spotify:user:" + s.user + ":collection",
			"offset":      map[string]string{"uri": uri},
		})
		if errors.Is(err, errNoDevice) {
			return err
		}
		if err == nil {
			want := s.known[uri].label()
			for range 5 {
				time.Sleep(300 * time.Millisecond)
				if now, e := s.playback(); e == nil && now.Item != nil && (now.Item.URI == uri || now.Item.label() == want) {
					return nil
				}
			}
		}
		log.Printf("whole collection not available (%v), playing a batch", err)
		s.noCollection = true
	}
	return s.startPlayback(map[string]any{"uris": from(s.liked, uri, 100)})
}

func from(list []string, uri string, count int) []string {
	for i, u := range list {
		if u == uri {
			return list[i:min(i+count, len(list))]
		}
	}
	return []string{uri}
}

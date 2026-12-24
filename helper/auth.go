package main

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"html"
	"io"
	"log"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"
)

const (
	redirectAddr = "127.0.0.1:8898"
	redirectURI  = "http://" + redirectAddr + "/callback"
	scopes       = "playlist-read-private playlist-read-collaborative user-library-read user-read-playback-state user-modify-playback-state"
)

var (
	errLoginExpired = errors.New("saved login is no longer valid")
	errOffline      = errors.New("offline")
)

// auth keeps the login. The refresh token is stored in the user's own local app data,
// never in the game folder, and tokens are never logged.
type auth struct {
	clientID string
	accounts string
	client   *http.Client

	mu      sync.Mutex
	access  string
	expires time.Time
	refresh string
}

func newAuth(clientID string, client *http.Client) *auth {
	return &auth{clientID: clientID, accounts: env("NSR_TEST_ACCOUNTS", "https://accounts.spotify.com"), client: client}
}

func tokenPath() (string, error) {
	base, err := os.UserCacheDir() // %LOCALAPPDATA% on Windows
	if err != nil {
		return "", err
	}
	return filepath.Join(base, "NativeSpotifyRadio", "login.json"), nil
}

func (a *auth) save() {
	path, err := tokenPath()
	if err == nil {
		err = os.MkdirAll(filepath.Dir(path), 0o700)
	}
	if err == nil {
		data, _ := json.Marshal(map[string]string{"client_id": a.clientID, "refresh_token": a.refresh})
		err = os.WriteFile(path, data, 0o600)
	}
	if err != nil {
		log.Printf("Could not save the login, you will be asked again next time: %v", err)
	}
}

func (a *auth) load() {
	path, err := tokenPath()
	if err != nil {
		return
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return
	}
	var saved map[string]string
	if json.Unmarshal(data, &saved) == nil && saved["client_id"] == a.clientID {
		a.refresh = saved["refresh_token"]
	}
}

// exchange must be called with the lock held.
func (a *auth) exchange(form url.Values) error {
	form.Set("client_id", a.clientID)
	res, err := a.client.PostForm(a.accounts+"/api/token", form)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	data, err := io.ReadAll(io.LimitReader(res.Body, 1<<20))
	if err != nil {
		return err
	}
	var t struct {
		Access  string `json:"access_token"`
		Refresh string `json:"refresh_token"`
		Expires int    `json:"expires_in"`
		Error   string `json:"error"`
	}
	_ = json.Unmarshal(data, &t)
	if t.Error == "invalid_grant" {
		return errLoginExpired
	}
	if res.StatusCode != http.StatusOK || t.Access == "" {
		return fmt.Errorf("Spotify login answered %d %s", res.StatusCode, t.Error)
	}
	a.access = t.Access
	a.expires = time.Now().Add(time.Duration(t.Expires) * time.Second)
	if t.Refresh != "" && t.Refresh != a.refresh {
		a.refresh = t.Refresh
		a.save()
	}
	return nil
}

func (a *auth) token(force bool) (string, error) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.refresh == "" {
		return "", friendly("Log in to Spotify in your browser first")
	}
	if force || a.access == "" || time.Until(a.expires) < time.Minute {
		err := a.exchange(url.Values{"grant_type": {"refresh_token"}, "refresh_token": {a.refresh}})
		if errors.Is(err, errLoginExpired) {
			a.refresh, a.access = "", ""
			return "", friendly("Login expired, restart the companion")
		}
		if err != nil {
			return "", err
		}
	}
	return a.access, nil
}

func (a *auth) start() error {
	a.mu.Lock()
	a.load()
	saved := a.refresh != ""
	a.mu.Unlock()
	if saved {
		if _, err := a.token(true); err == nil {
			return nil
		} else if expired := friendly(""); !errors.As(err, &expired) {
			return fmt.Errorf("%w: %v", errOffline, err)
		}
		log.Print("The saved login expired.")
	}
	return a.login()
}

func randomText() string {
	b := make([]byte, 48)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return base64.RawURLEncoding.EncodeToString(b)
}

// login runs the browser login (authorization code with PKCE, no client secret).
func (a *auth) login() error {
	verifier, state := randomText(), randomText()
	sum := sha256.Sum256([]byte(verifier))
	listener, err := net.Listen("tcp", redirectAddr)
	if err != nil {
		return fmt.Errorf("port 8898 is in use by another program: %w", err)
	}
	type result struct {
		code string
		err  error
	}
	done := make(chan result, 1)
	mux := http.NewServeMux()
	mux.HandleFunc("/callback", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query()
		if q.Get("state") != state {
			http.Error(w, "This login page is out of date.", http.StatusBadRequest)
			return
		}
		res, message := result{code: q.Get("code")}, "Connected. You can close this tab and go back to the game."
		if res.code == "" {
			res.err = fmt.Errorf("Spotify said: %s", q.Get("error"))
			message = "Login was not completed: " + q.Get("error")
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		fmt.Fprintf(w, "<!doctype html><title>Native Spotify Radio</title><p style=\"font:18px sans-serif;margin:3em\">%s</p>", html.EscapeString(message))
		select {
		case done <- res:
		default:
		}
	})
	server := &http.Server{Handler: mux, ReadHeaderTimeout: 5 * time.Second}
	go server.Serve(listener)
	defer func() {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		server.Shutdown(ctx)
	}()

	page := a.accounts + "/authorize?" + url.Values{
		"client_id":             {a.clientID},
		"response_type":         {"code"},
		"redirect_uri":          {redirectURI},
		"scope":                 {scopes},
		"state":                 {state},
		"code_challenge_method": {"S256"},
		"code_challenge":        {base64.RawURLEncoding.EncodeToString(sum[:])},
	}.Encode()
	log.Print("Opening Spotify's login page in your browser...")
	if err := openURL(page); err != nil {
		log.Printf("Could not open the browser: %v", err)
	}
	fmt.Printf("\nIf no page opened, copy this address into your browser:\n%s\n\n", page)

	select {
	case res := <-done:
		if res.err != nil {
			return res.err
		}
		a.mu.Lock()
		defer a.mu.Unlock()
		return a.exchange(url.Values{
			"grant_type":    {"authorization_code"},
			"code":          {res.code},
			"redirect_uri":  {redirectURI},
			"code_verifier": {verifier},
		})
	case <-time.After(10 * time.Minute):
		return errors.New("no login after 10 minutes")
	}
}

func openURL(target string) error {
	if os.Getenv("NSR_TEST_ACCOUNTS") != "" {
		return nil
	}
	if runtime.GOOS == "windows" {
		return exec.Command("rundll32", "url.dll,FileProtocolHandler", target).Start()
	}
	if strings.HasPrefix(target, "http") {
		return exec.Command("xdg-open", target).Start()
	}
	return errors.New("only supported on Windows")
}

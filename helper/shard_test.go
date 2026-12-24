package main

import ("testing";"os";"encoding/json";"image";"image/color";"strings")

func TestShards(t *testing.T) {
	type s struct{ Glyph string; Colors [][3]float64; Code string }
	var out []s
	covers := [][2]color.RGBA{{{200,30,40,255},{20,20,30,255}},{{30,90,200,255},{240,180,40,255}},{{120,120,120,255},{20,20,20,255}},{{160,60,200,255},{40,200,180,255}},{{240,200,60,255},{200,80,20,255}},{{40,160,70,255},{230,230,220,255}}}
	for i, c := range covers {
		img := image.NewRGBA(image.Rect(0,0,64,64))
		for y := range 64 { for x := range 64 { if (x/16+y/20)%3 == 0 { img.Set(x,y,c[1]) } else { img.Set(x,y,c[0]) } } }
		u := "spotify:track:demo" + string(rune('a'+i))
		g := shard(u)
		if len(g) != 1024 || g != shard(u) || strings.Trim(g, "01234") != "" { t.Fatal("bad shard") }
		out = append(out, s{g, palette(img), shardCode(u)})
	}
	b, _ := json.Marshal(out); os.WriteFile("shards.json", b, 0o644)
	if f := fit("6番目の駅のとても長いタイトル", 10); f != "6番目の..." && f == "" { t.Fatal(f) }
	if fit("abc", 3) != "abc" || fit("abcd", 3) != "abc..." { t.Fatal("fit") }
}

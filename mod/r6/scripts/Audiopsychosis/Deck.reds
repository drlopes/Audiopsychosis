// Audiopsychosis 0.5 - the deck: the full-screen Spotify view inside the radio popup.
// Everything is drawn with the game's own fonts and widgets, on a 3840 x 2160 canvas
// that lives in the popup, so the game scales it and removes it together with the popup.
module Audiopsychosis

public class SpotifyDeckTick extends DelayCallback {
  public let deck: wref<SpotifyDeck>;

  public func Call() -> Void {
    if IsDefined(this.deck) {
      this.deck.OnTick();
    }
  }
}

public class SpotifyDeckRow extends IScriptable {
  public let root: ref<inkCanvas>;
  public let fill: ref<inkRectangle>;
  public let edge: ref<inkRectangle>;
  public let number: ref<inkText>;
  public let title: ref<inkText>;
  public let artist: ref<inkText>;
  public let extra: ref<inkText>;
}

public class SpotifyDeck extends IScriptable {
  private let popup: wref<VehicleRadioPopupGameController>;
  private let player: wref<PlayerPuppet>;
  private let root: ref<inkCanvas>;
  private let hidden: array<wref<inkWidget>>;
  private let open: Bool;
  private let ticks: Int32;

  private let logoGhost: ref<inkText>;
  private let logo: ref<inkText>;
  private let status: ref<inkText>;
  private let heading: ref<inkText>;
  private let count: ref<inkText>;
  private let queryText: ref<inkText>;
  private let queryLine: ref<inkRectangle>;
  private let caret: ref<inkRectangle>;
  private let scrollThumb: ref<inkRectangle>;
  private let deckRows: array<ref<SpotifyDeckRow>>;

  private let shard: ref<inkCanvas>;
  private let cells: array<ref<inkRectangle>>;
  private let cellsDone: Int32;
  private let shardCode: ref<inkText>;
  private let bars: array<ref<inkRectangle>>;
  private let levels: array<Float>;
  private let songTitle: ref<inkText>;
  private let songArtist: ref<inkText>;
  private let songAlbum: ref<inkText>;
  private let progress: ref<inkRectangle>;
  private let progressKnob: ref<inkRectangle>;
  private let timeNow: ref<inkText>;
  private let timeEnd: ref<inkText>;
  private let pauseLabel: ref<inkText>;
  private let nextTexts: array<ref<inkText>>;
  private let volume: ref<inkText>;
  private let accented: array<ref<inkWidget>>;

  private let rows: array<ref<IScriptable>>;
  private let selected: Int32;
  private let top: Int32;
  private let songVersion: Int32;
  private let wasPaused: Bool;
  private let accent: HDRColor;
  private let typing: Bool;
  private let query: String;
  private let typedAt: Float;

  // ------------------------------------------------------------ palette

  public static func Red() -> HDRColor { return new HDRColor(1.1761, 0.3809, 0.3476, 1.0); }
  public static func Cyan() -> HDRColor { return new HDRColor(0.3686, 0.9647, 1.0, 1.0); }
  public static func White() -> HDRColor { return new HDRColor(0.93, 0.95, 0.97, 1.0); }
  public static func Grey() -> HDRColor { return new HDRColor(0.52, 0.56, 0.62, 1.0); }
  public static func Ink() -> HDRColor { return new HDRColor(0.03, 0.025, 0.05, 1.0); }
  public static func Panel() -> HDRColor { return new HDRColor(0.075, 0.05, 0.085, 1.0); }

  // ------------------------------------------------------------ helpers

  private final func Box(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float) -> ref<inkCanvas> {
    let box: ref<inkCanvas> = new inkCanvas();
    box.SetAnchor(inkEAnchor.TopLeft);
    box.SetMargin(x, y, 0.0, 0.0);
    box.SetSize(w, h);
    box.Reparent(parent);
    return box;
  }

  private final func Rect(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float, color: HDRColor, opacity: Float) -> ref<inkRectangle> {
    let rect: ref<inkRectangle> = new inkRectangle();
    rect.SetAnchor(inkEAnchor.TopLeft);
    rect.SetMargin(x, y, 0.0, 0.0);
    rect.SetSize(w, h);
    rect.SetTintColor(color);
    rect.SetOpacity(opacity);
    rect.Reparent(parent);
    return rect;
  }

  // align: 0 = x is the left edge, 1 = x is the right edge, 0.5 = centered on x
  private final func Label(parent: ref<inkCompoundWidget>, x: Float, y: Float, size: Int32, style: CName, text: String, color: HDRColor, align: Float) -> ref<inkText> {
    let label: ref<inkText> = new inkText();
    label.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    label.SetFontStyle(style);
    label.SetFontSize(size);
    label.SetText(text);
    label.SetTintColor(color);
    label.SetFitToContent(true);
    label.SetAnchor(inkEAnchor.TopLeft);
    label.SetAnchorPoint(align, 0.0);
    label.SetMargin(x, y, 0.0, 0.0);
    label.Reparent(parent);
    return label;
  }

  private final func KeyHint(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, key: String, text: String) -> ref<inkText> {
    this.Rect(parent, x, y, w, 56.0, SpotifyDeck.Cyan(), 0.16);
    this.Rect(parent, x, y + 52.0, w, 4.0, SpotifyDeck.Cyan(), 0.9);
    this.Label(parent, x + w / 2.0, y + 2.0, 40, n"Bold", key, SpotifyDeck.Cyan(), 0.5);
    return this.Label(parent, x + w + 22.0, y + 2.0, 40, n"Medium", text, SpotifyDeck.White(), 0.0);
  }

  // ------------------------------------------------------------- opening

  public static func Open(popup: ref<VehicleRadioPopupGameController>, player: wref<PlayerPuppet>) -> ref<SpotifyDeck> {
    let deck: ref<SpotifyDeck> = new SpotifyDeck();
    deck.popup = popup;
    deck.player = player;
    let parent: ref<inkCompoundWidget> = popup.GetRootCompoundWidget();
    if !IsDefined(parent) {
      return null;
    }
    let size: Vector2 = parent.GetSize();
    FTLog("[Audiopsychosis] popup size " + FloatToString(size.X) + " x " + FloatToString(size.Y) + ", children " + IntToString(parent.GetNumChildren()));
    let i: Int32 = 0;
    while i < parent.GetNumChildren() {
      let child: wref<inkWidget> = parent.GetWidgetByIndex(i);
      if IsDefined(child) && child.IsVisible() {
        child.SetVisible(false);
        ArrayPush(deck.hidden, child);
      }
      i += 1;
    }
    deck.root = new inkCanvas();
    deck.root.SetName(n"audiopsychosis_deck");
    deck.root.SetSize(3840.0, 2160.0);
    deck.root.SetAnchor(inkEAnchor.Centered);
    deck.root.SetAnchorPoint(0.5, 0.5);
    deck.root.Reparent(parent);
    deck.accent = SpotifyDeck.Cyan();
    deck.songVersion = -1;
    deck.open = true;
    deck.Build();
    deck.FadeIn(deck.root, 0.0, 0.0, 0.18);
    GameInstance.GetCallbackSystem().RegisterCallback(n"Input/Key", deck, n"OnKey");
    deck.ScheduleTick();
    return deck;
  }

  // Stops all activity. The widgets go away together with the popup.
  public final func Shut() -> Void {
    if this.open {
      this.open = false;
      this.typing = false;
      GameInstance.GetCallbackSystem().UnregisterCallback(n"Input/Key", this);
    }
  }

  // Back to the game's station list.
  public final func Close() -> Void {
    if !this.open {
      return;
    }
    this.Shut();
    let i: Int32 = 0;
    while i < ArraySize(this.hidden) {
      if IsDefined(this.hidden[i]) {
        this.hidden[i].SetVisible(true);
      }
      i += 1;
    }
    if IsDefined(this.popup) {
      let parent: wref<inkCompoundWidget> = this.popup.GetRootCompoundWidget();
      if IsDefined(parent) {
        parent.RemoveChild(this.root);
      }
    }
  }

  private final func FadeIn(widget: ref<inkWidget>, shift: Float, delay: Float, duration: Float) -> Void {
    let animation: ref<inkAnimDef> = new inkAnimDef();
    let fade: ref<inkAnimTransparency> = new inkAnimTransparency();
    fade.SetStartTransparency(0.0);
    fade.SetEndTransparency(1.0);
    fade.SetStartDelay(delay);
    fade.SetDuration(duration);
    animation.AddInterpolator(fade);
    if shift != 0.0 {
      let slide: ref<inkAnimTranslation> = new inkAnimTranslation();
      slide.SetStartTranslation(new Vector2(shift, 0.0));
      slide.SetEndTranslation(new Vector2(0.0, 0.0));
      slide.SetStartDelay(delay);
      slide.SetDuration(duration);
      slide.SetType(inkanimInterpolationType.Quadratic);
      slide.SetMode(inkanimInterpolationMode.EasyOut);
      animation.AddInterpolator(slide);
    }
    widget.PlayAnimation(animation);
  }

  // -------------------------------------------------------------- layout

  private final func Build() -> Void {
    let r: ref<inkCanvas> = this.root;
    this.Rect(r, -2000.0, -1200.0, 7840.0, 4560.0, SpotifyDeck.Ink(), 0.82);
    this.Rect(r, 420.0, 230.0, 3000.0, 1700.0, SpotifyDeck.Panel(), 0.94);
    this.BuildFrame(r);
    this.BuildList(r);
    this.BuildSong(r);
    this.BuildFooter(r);
  }

  private final func BuildFrame(r: ref<inkCanvas>) -> Void {
    let i: Int32 = 0;
    // Faint scan lines over the whole panel.
    while i < 28 {
      this.Rect(r, 420.0, 230.0 + Cast<Float>(i) * 61.0, 3000.0, 2.0, SpotifyDeck.Red(), 0.05);
      i += 1;
    }
    this.Rect(r, 420.0, 230.0, 3000.0, 160.0, SpotifyDeck.Red(), 0.09);
    this.Rect(r, 420.0, 230.0, 3000.0, 6.0, SpotifyDeck.Red(), 1.0);
    this.Rect(r, 420.0, 388.0, 3000.0, 2.0, SpotifyDeck.Red(), 0.6);
    this.Rect(r, 420.0, 1924.0, 3000.0, 6.0, SpotifyDeck.Red(), 1.0);
    // Heavy corners.
    this.Rect(r, 404.0, 214.0, 150.0, 14.0, SpotifyDeck.Red(), 1.0);
    this.Rect(r, 404.0, 214.0, 14.0, 150.0, SpotifyDeck.Red(), 1.0);
    this.Rect(r, 3286.0, 1932.0, 150.0, 14.0, SpotifyDeck.Red(), 1.0);
    this.Rect(r, 3422.0, 1796.0, 14.0, 150.0, SpotifyDeck.Red(), 1.0);
    // Warning ticks down the right edge.
    i = 0;
    while i < 9 {
      this.Rect(r, 3428.0, 420.0 + Cast<Float>(i) * 34.0, 22.0, 18.0, SpotifyDeck.Red(), 0.85 - Cast<Float>(i) * 0.08);
      i += 1;
    }
    this.logoGhost = this.Label(r, 472.0, 240.0, 124, n"Bold", "AUDIOPSYCHOSIS", SpotifyDeck.Cyan(), 0.0);
    this.logoGhost.SetOpacity(0.55);
    this.logo = this.Label(r, 480.0, 244.0, 124, n"Bold", "AUDIOPSYCHOSIS", SpotifyDeck.Red(), 0.0);
    this.status = this.Label(r, 3360.0, 254.0, 48, n"Semi-Bold", "SPOTIFY LINK // ONLINE", SpotifyDeck.Cyan(), 1.0);
    this.Label(r, 3360.0, 312.0, 34, n"Medium", "NEURAL AUDIO IMPLANT  //  NIGHT CITY, NUSA", SpotifyDeck.Grey(), 1.0);
  }

  private final func BuildList(r: ref<inkCanvas>) -> Void {
    this.heading = this.Label(r, 480.0, 414.0, 80, n"Bold", "LIBRARY", SpotifyDeck.White(), 0.0);
    this.count = this.Label(r, 2150.0, 440.0, 42, n"Medium", "", SpotifyDeck.Grey(), 1.0);
    this.Rect(r, 480.0, 524.0, 1670.0, 84.0, SpotifyDeck.Ink(), 0.85);
    this.queryLine = this.Rect(r, 480.0, 604.0, 1670.0, 4.0, SpotifyDeck.Cyan(), 0.5);
    this.Label(r, 506.0, 536.0, 50, n"Bold", ">", SpotifyDeck.Cyan(), 0.0);
    this.queryText = this.Label(r, 552.0, 536.0, 50, n"Medium", "", SpotifyDeck.Grey(), 0.0);
    this.caret = this.Rect(r, 552.0, 542.0, 22.0, 46.0, SpotifyDeck.Cyan(), 0.0);
    let i: Int32 = 0;
    while i < 10 {
      let row: ref<SpotifyDeckRow> = new SpotifyDeckRow();
      row.root = this.Box(r, 480.0, 640.0 + Cast<Float>(i) * 116.0, 1670.0, 108.0);
      this.Rect(row.root, 0.0, 106.0, 1670.0, 2.0, SpotifyDeck.Red(), 0.18);
      row.fill = this.Rect(row.root, 0.0, 0.0, 1670.0, 106.0, SpotifyDeck.Cyan(), 0.0);
      row.edge = this.Rect(row.root, 0.0, 0.0, 10.0, 106.0, SpotifyDeck.Red(), 0.35);
      row.number = this.Label(row.root, 100.0, 30.0, 42, n"Medium", "", SpotifyDeck.Grey(), 1.0);
      row.title = this.Label(row.root, 134.0, 20.0, 56, n"Semi-Bold", "", SpotifyDeck.White(), 0.0);
      row.artist = this.Label(row.root, 1010.0, 30.0, 42, n"Medium", "", SpotifyDeck.Grey(), 0.0);
      row.extra = this.Label(row.root, 1640.0, 30.0, 42, n"Medium", "", SpotifyDeck.Grey(), 1.0);
      ArrayPush(this.deckRows, row);
      i += 1;
    }
    this.Rect(r, 2176.0, 640.0, 6.0, 1150.0, SpotifyDeck.Red(), 0.2);
    this.scrollThumb = this.Rect(r, 2172.0, 640.0, 14.0, 120.0, SpotifyDeck.Red(), 1.0);
    this.Rect(r, 2234.0, 420.0, 2.0, 1380.0, SpotifyDeck.Red(), 0.35);
  }

  private final func BuildSong(r: ref<inkCanvas>) -> Void {
    this.Rect(r, 2290.0, 424.0, 640.0, 640.0, SpotifyDeck.Ink(), 0.9);
    this.Accent(this.Rect(r, 2278.0, 412.0, 90.0, 8.0, SpotifyDeck.Cyan(), 1.0));
    this.Accent(this.Rect(r, 2278.0, 412.0, 8.0, 90.0, SpotifyDeck.Cyan(), 1.0));
    this.Accent(this.Rect(r, 2852.0, 1068.0, 90.0, 8.0, SpotifyDeck.Cyan(), 1.0));
    this.Accent(this.Rect(r, 2934.0, 986.0, 8.0, 90.0, SpotifyDeck.Cyan(), 1.0));
    this.shard = this.Box(r, 2290.0, 424.0, 640.0, 640.0);
    this.Label(r, 2980.0, 420.0, 34, n"Medium", "DATA SHARD", SpotifyDeck.Grey(), 0.0);
    this.shardCode = this.Label(r, 2980.0, 454.0, 62, n"Bold", "--------", SpotifyDeck.Cyan(), 0.0);
    this.Accent(this.shardCode);
    let i: Int32 = 0;
    while i < 14 {
      this.Rect(r, 2980.0 + Cast<Float>(i) * 27.0, 1056.0, 19.0, 4.0, SpotifyDeck.Red(), 0.5);
      let bar: ref<inkRectangle> = this.Rect(r, 2980.0 + Cast<Float>(i) * 27.0, 1034.0, 19.0, 16.0, SpotifyDeck.Cyan(), 0.9);
      ArrayPush(this.bars, bar);
      ArrayPush(this.levels, 0.0);
      this.Accent(bar);
      i += 1;
    }
    this.songTitle = this.Label(r, 2286.0, 1094.0, 88, n"Bold", "NO SIGNAL", SpotifyDeck.White(), 0.0);
    this.songArtist = this.Label(r, 2290.0, 1194.0, 54, n"Semi-Bold", "Pick a song to jack in", SpotifyDeck.Cyan(), 0.0);
    this.Accent(this.songArtist);
    this.songAlbum = this.Label(r, 2290.0, 1260.0, 40, n"Medium", "", SpotifyDeck.Grey(), 0.0);
    this.Rect(r, 2290.0, 1344.0, 1070.0, 8.0, SpotifyDeck.White(), 0.16);
    this.progress = this.Rect(r, 2290.0, 1344.0, 1.0, 8.0, SpotifyDeck.Cyan(), 1.0);
    this.Accent(this.progress);
    this.progressKnob = this.Rect(r, 2286.0, 1332.0, 8.0, 32.0, SpotifyDeck.White(), 1.0);
    this.timeNow = this.Label(r, 2290.0, 1370.0, 40, n"Medium", "0:00", SpotifyDeck.Grey(), 0.0);
    this.timeEnd = this.Label(r, 3360.0, 1370.0, 40, n"Medium", "0:00", SpotifyDeck.Grey(), 1.0);
    this.KeyHint(r, 2290.0, 1450.0, 60.0, "Q", "PREVIOUS");
    this.pauseLabel = this.KeyHint(r, 2700.0, 1450.0, 60.0, "X", "PAUSE");
    this.KeyHint(r, 3110.0, 1450.0, 60.0, "E", "NEXT");
    this.Rect(r, 2290.0, 1550.0, 1070.0, 2.0, SpotifyDeck.Red(), 0.35);
    this.Label(r, 2290.0, 1562.0, 38, n"Bold", "UP NEXT", SpotifyDeck.Red(), 0.0);
    i = 0;
    while i < 3 {
      ArrayPush(this.nextTexts, this.Label(r, 2290.0, 1614.0 + Cast<Float>(i) * 58.0, 44, n"Medium", "", SpotifyDeck.White(), 0.0));
      this.nextTexts[i].SetOpacity(0.9 - Cast<Float>(i) * 0.22);
      i += 1;
    }
  }

  private final func BuildFooter(r: ref<inkCanvas>) -> Void {
    this.Rect(r, 420.0, 1820.0, 3000.0, 104.0, SpotifyDeck.Ink(), 0.55);
    this.KeyHint(r, 480.0, 1844.0, 60.0, "F", "SELECT");
    this.KeyHint(r, 770.0, 1844.0, 90.0, "ESC", "BACK");
    this.KeyHint(r, 1050.0, 1844.0, 90.0, "TAB", "SEARCH");
    this.volume = this.Label(r, 3360.0, 1846.0, 44, n"Semi-Bold", "", SpotifyDeck.White(), 1.0);
  }

  private final func Accent(widget: ref<inkWidget>) -> Void {
    ArrayPush(this.accented, widget);
  }

  // ---------------------------------------------------------------- list

  public final func SetHeading(text: String) -> Void {
    this.heading.SetText(text);
  }

  public final func SetRows(rows: array<ref<IScriptable>>, select: Int32, animate: Bool) -> Void {
    this.rows = rows;
    this.selected = select;
    if !this.IsSelectable(this.selected) {
      this.Step(1);
    }
    this.top = 0;
    this.KeepVisible();
    this.DrawRows();
    if animate {
      let i: Int32 = 0;
      while i < 10 {
        this.FadeIn(this.deckRows[i].root, -70.0, Cast<Float>(i) * 0.025, 0.16);
        i += 1;
      }
    }
  }

  private final func GetRow(index: Int32) -> ref<SpotifyRowData> {
    if index < 0 || index >= ArraySize(this.rows) {
      return null;
    }
    return this.rows[index] as SpotifyRowData;
  }

  public final func GetSelectedRow() -> ref<SpotifyRowData> {
    return this.GetRow(this.selected);
  }

  public final func GetSelectedIndex() -> Int32 {
    return this.selected;
  }

  private final func IsSelectable(index: Int32) -> Bool {
    let row: ref<SpotifyRowData> = this.GetRow(index);
    return IsDefined(row) && row.kind != 4 && row.kind != 7;
  }

  private final func Step(direction: Int32) -> Bool {
    let i: Int32 = this.selected + direction;
    while i >= 0 && i < ArraySize(this.rows) {
      if this.IsSelectable(i) {
        this.selected = i;
        return true;
      }
      i += direction;
    }
    return false;
  }

  public final func Navigate(direction: Int32) -> Bool {
    if !this.Step(direction) {
      return false;
    }
    this.KeepVisible();
    this.DrawRows();
    return true;
  }

  private final func KeepVisible() -> Void {
    if this.selected < this.top + 1 {
      this.top = this.selected - 1;
    }
    if this.selected > this.top + 8 {
      this.top = this.selected - 8;
    }
    if this.top > ArraySize(this.rows) - 10 {
      this.top = ArraySize(this.rows) - 10;
    }
    if this.top < 0 {
      this.top = 0;
    }
  }

  public final func DrawRows() -> Void {
    let songs: Int32 = 0;
    let i: Int32 = 0;
    while i < 10 {
      this.DrawRow(this.deckRows[i], this.top + i);
      i += 1;
    }
    i = 0;
    while i < ArraySize(this.rows) {
      let row: ref<SpotifyRowData> = this.GetRow(i);
      if IsDefined(row) && row.kind == 2 {
        songs += 1;
      }
      i += 1;
    }
    this.count.SetText(songs > 0 ? IntToString(songs) + " TRACKS LOADED" : "");
    let total: Float = MaxF(Cast<Float>(ArraySize(this.rows)), 10.0);
    this.scrollThumb.SetSize(14.0, MaxF(1150.0 * 10.0 / total, 50.0));
    let travel: Float = 1150.0 - MaxF(1150.0 * 10.0 / total, 50.0);
    this.scrollThumb.SetTranslation(0.0, total > 10.0 ? travel * Cast<Float>(this.top) / (total - 10.0) : 0.0);
  }

  private final func DrawRow(slot: ref<SpotifyDeckRow>, index: Int32) -> Void {
    let row: ref<SpotifyRowData> = this.GetRow(index);
    if !IsDefined(row) {
      slot.root.SetVisible(false);
      return;
    }
    slot.root.SetVisible(true);
    let isSelected: Bool = index == this.selected && this.IsSelectable(index);
    let label: String = "";
    if row.kind == 2 {
      label = IntToString(row.position);
    }
    if row.kind == 1 || row.kind == 5 {
      label = "//";
    }
    if row.kind == 3 || row.kind == 6 {
      label = "+";
    }
    if row.isPlaying {
      label = ">>";
    }
    slot.number.SetText(label);
    slot.title.SetText(row.title);
    slot.artist.SetText(row.subtitle);
    slot.extra.SetText(row.extra);
    slot.fill.SetTintColor(this.accent);
    slot.fill.SetOpacity(isSelected ? 0.95 : (row.isPlaying ? 0.16 : 0.0));
    slot.edge.SetTintColor(isSelected || row.isPlaying ? this.accent : SpotifyDeck.Red());
    slot.edge.SetOpacity(isSelected || row.isPlaying ? 1.0 : 0.35);
    let strong: HDRColor = SpotifyDeck.White();
    let weak: HDRColor = SpotifyDeck.Grey();
    if row.kind == 7 {
      strong = SpotifyDeck.Red();
    }
    if row.kind == 4 {
      strong = SpotifyDeck.Grey();
    }
    if row.isPlaying {
      strong = this.accent;
      weak = this.accent;
    }
    if isSelected {
      strong = SpotifyDeck.Ink();
      weak = SpotifyDeck.Ink();
    }
    slot.title.SetTintColor(strong);
    slot.number.SetTintColor(weak);
    slot.artist.SetTintColor(weak);
    slot.extra.SetTintColor(weak);
  }

  // ------------------------------------------------------------ the song

  public final func SetStatus(text: String, bad: Bool) -> Void {
    this.status.SetText(text);
    this.status.SetTintColor(bad ? SpotifyDeck.Red() : SpotifyDeck.Cyan());
  }

  private final func DrawSong(song: ref<SpotifySong>) -> Void {
    this.songVersion = song.version;
    this.songTitle.SetText(song.title);
    this.songArtist.SetText(song.artist);
    this.songAlbum.SetText(song.album);
    this.shardCode.SetText(song.code);
    this.accent = ArraySize(song.colors) > 0 ? song.colors[0] : SpotifyDeck.Cyan();
    let i: Int32 = 0;
    while i < ArraySize(this.accented) {
      this.accented[i].SetTintColor(this.accent);
      i += 1;
    }
    i = 0;
    while i < ArraySize(this.nextTexts) {
      this.nextTexts[i].SetText(i < ArraySize(song.next) ? song.next[i] : "");
      i += 1;
    }
    this.shard.RemoveAllChildren();
    ArrayClear(this.cells);
    this.cellsDone = 0;
    this.FadeIn(this.songTitle, 60.0, 0.0, 0.2);
    this.FadeIn(this.songArtist, 60.0, 0.05, 0.2);
    this.FadeIn(this.songAlbum, 60.0, 0.1, 0.2);
    this.popup.NsrMarkRows(this.rows);
    this.DrawRows();
  }

  // The shard: 32 x 32 cells, written a few lines per tick, like data coming in.
  private final func DrawShard(song: ref<SpotifySong>, lines: Int32) -> Void {
    let last: Int32 = Min(this.cellsDone + lines * 32, StrLen(song.glyph));
    while this.cellsDone < last {
      let tone: Int32 = StringToInt(StrMid(song.glyph, this.cellsDone, 1), 0);
      if tone > 0 && tone <= ArraySize(song.colors) {
        let x: Float = Cast<Float>(this.cellsDone % 32) * 20.0;
        let y: Float = Cast<Float>(this.cellsDone / 32) * 20.0;
        ArrayPush(this.cells, this.Rect(this.shard, x + 1.0, y + 1.0, 18.0, 18.0, song.colors[tone - 1], 1.0));
      }
      this.cellsDone += 1;
    }
  }

  private static func Clock(seconds: Float) -> String {
    let whole: Int32 = Max(FloorF(seconds), 0);
    let rest: Int32 = whole % 60;
    return IntToString(whole / 60) + (rest < 10 ? ":0" : ":") + IntToString(rest);
  }

  // ------------------------------------------------------------ the pulse

  private final func ScheduleTick() -> Void {
    if !IsDefined(this.player) {
      return;
    }
    let tick: ref<SpotifyDeckTick> = new SpotifyDeckTick();
    tick.deck = this;
    GameInstance.GetDelaySystem(this.player.GetGame()).DelayCallback(tick, 0.05, false);
  }

  public final func OnTick() -> Void {
    if !this.open || !IsDefined(this.popup) || !IsDefined(this.player) {
      return;
    }
    this.ticks += 1;
    let song: ref<SpotifySong> = this.player.NsrGetSong();
    let playing: Bool = this.player.NsrIsActive() && !this.player.NsrIsPaused();
    if IsDefined(song) && this.player.NsrIsActive() {
      if song.version != this.songVersion {
        this.DrawSong(song);
      }
      this.DrawShard(song, 3);
      let position: Float = this.player.NsrGetSongPosition();
      let part: Float = song.duration > 0.0 ? ClampF(position / song.duration, 0.0, 1.0) : 0.0;
      this.progress.SetSize(MaxF(1070.0 * part, 1.0), 8.0);
      this.progressKnob.SetTranslation(1070.0 * part, 0.0);
      this.timeNow.SetText(SpotifyDeck.Clock(position));
      this.timeEnd.SetText(SpotifyDeck.Clock(song.duration));
    }
    if NotEquals(this.wasPaused, this.player.NsrIsPaused()) {
      this.wasPaused = this.player.NsrIsPaused();
      this.pauseLabel.SetText(this.wasPaused ? "RESUME" : "PAUSE");
      this.popup.NsrMarkRows(this.rows);
      this.DrawRows();
    }
    this.PulseBars(playing && IsDefined(song) && song.duration > 0.0);
    this.Glitch();
    this.caret.SetOpacity(this.typing && (this.ticks / 8) % 2 == 0 ? 0.9 : 0.0);
    if this.ticks % 4 == 1 {
      this.volume.SetText("VOLUME  " + IntToString(this.popup.NsrGetVolumePercent()) + "%");
    }
    this.ScheduleTick();
  }

  // Not a real spectrum: Spotify does not share one. It moves only while music plays.
  private final func PulseBars(playing: Bool) -> Void {
    let i: Int32 = 0;
    while i < ArraySize(this.bars) {
      let target: Float = 0.0;
      if playing {
        target = RandRangeF(0.12, 1.0) * (1.0 - 0.045 * AbsF(Cast<Float>(i) - 5.0));
      }
      this.levels[i] = this.levels[i] + (target - this.levels[i]) * (target > this.levels[i] ? 0.55 : 0.2);
      let height: Float = 16.0 + 470.0 * this.levels[i];
      this.bars[i].SetSize(19.0, height);
      this.bars[i].SetTranslation(0.0, 16.0 - height);
      i += 1;
    }
  }

  // Every few seconds the picture tears for a moment.
  private final func Glitch() -> Void {
    let phase: Int32 = this.ticks % 70;
    if phase == 0 || phase == 2 {
      this.logoGhost.SetTranslation(RandRangeF(-26.0, 26.0), RandRangeF(-8.0, 8.0));
      this.logo.SetTranslation(RandRangeF(-6.0, 6.0), 0.0);
      let slice: Int32 = RandRange(0, 32);
      let shift: Float = RandRangeF(-46.0, 46.0);
      let i: Int32 = 0;
      while i < ArraySize(this.cells) {
        let margin: inkMargin = this.cells[i].GetMargin();
        let line: Int32 = RoundF((margin.top - 1.0) / 20.0);
        if line >= slice && line < slice + 5 {
          this.cells[i].SetTranslation(shift, 0.0);
        }
        i += 1;
      }
    }
    if phase == 4 {
      this.logoGhost.SetTranslation(0.0, 0.0);
      this.logo.SetTranslation(0.0, 0.0);
      let j: Int32 = 0;
      while j < ArraySize(this.cells) {
        this.cells[j].SetTranslation(0.0, 0.0);
        j += 1;
      }
    }
  }

  // ------------------------------------------------------------ keyboard

  private final func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.player.GetGame()));
  }

  // While typing, and just after, the popup must not react to the same keys.
  public final func IsTyping() -> Bool {
    return this.typing || this.Now() - this.typedAt < 0.25;
  }

  public final func StartTyping() -> Void {
    this.typing = true;
    this.typedAt = this.Now();
    this.query = "";
    this.DrawQuery();
  }

  private final func StopTyping() -> Void {
    this.typing = false;
    this.typedAt = this.Now();
    this.DrawQuery();
  }

  public final func DrawQuery() -> Void {
    let hint: Bool = !this.typing && Equals(this.query, "");
    this.queryText.SetText(hint ? "SEARCH SPOTIFY" : this.query);
    this.queryText.SetTintColor(hint ? SpotifyDeck.Grey() : SpotifyDeck.White());
    this.queryLine.SetOpacity(this.typing ? 1.0 : 0.5);
    let size: Vector2 = this.queryText.GetDesiredSize();
    this.caret.SetTranslation(Equals(this.query, "") ? 0.0 : size.X + 10.0, 0.0);
  }

  protected cb func OnKey(evt: ref<KeyInputEvent>) -> Void {
    if !this.open || !IsDefined(this.popup) || !IsDefined(this.player) || NotEquals(evt.GetAction(), EInputAction.IACT_Press) {
      return;
    }
    let key: Int32 = EnumInt(evt.GetKey());
    if !this.typing {
      switch key {
        case EnumInt(EInputKey.IK_Tab):
          this.StartTyping();
          break;
        case EnumInt(EInputKey.IK_Q):
          this.popup.NsrTransport("previous");
          break;
        case EnumInt(EInputKey.IK_E):
          this.popup.NsrTransport("next");
          break;
        case EnumInt(EInputKey.IK_X):
          this.popup.NsrTransport("pause");
          break;
        default:
          break;
      }
      return;
    }
    this.typedAt = this.Now();
    if key == EnumInt(EInputKey.IK_Escape) || key == EnumInt(EInputKey.IK_Tab) {
      this.query = "";
      this.StopTyping();
      return;
    }
    if key == EnumInt(EInputKey.IK_Enter) {
      let query: String = this.query;
      this.StopTyping();
      if NotEquals(query, "") {
        this.popup.NsrSearch(query);
      }
      return;
    }
    if key == EnumInt(EInputKey.IK_Backspace) {
      this.query = StrLeft(this.query, Max(StrLen(this.query) - 1, 0));
    } else {
      if StrLen(this.query) < 40 {
        this.query += SpotifyDeck.Character(key);
      }
    }
    this.DrawQuery();
  }

  private static func Character(key: Int32) -> String {
    if key >= 65 && key <= 90 {
      return StrMid("ABCDEFGHIJKLMNOPQRSTUVWXYZ", key - 65, 1);
    }
    if key >= 48 && key <= 57 {
      return StrMid("0123456789", key - 48, 1);
    }
    if key >= 96 && key <= 105 {
      return StrMid("0123456789", key - 96, 1);
    }
    return key == 32 ? " " : "";
  }
}

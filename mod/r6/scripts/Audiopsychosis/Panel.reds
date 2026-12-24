// Audiopsychosis 0.8 - the Spotify column next to the game's own radio menu.
// The radio menu itself stays: it moves aside, keeps its list, title and hints, and this
// draws only what the game has no place for, in the menu's own colors and shapes.
module Audiopsychosis

public class SpotifyPanelTick extends DelayCallback {
  public let panel: wref<SpotifyPanel>;

  public func Call() -> Void {
    if IsDefined(this.panel) {
      this.panel.OnTick();
    }
  }
}

public class SpotifyPanel extends IScriptable {
  private let popup: wref<VehicleRadioPopupGameController>;
  private let player: wref<PlayerPuppet>;
  private let screen: wref<inkCompoundWidget>;
  private let root: ref<inkCanvas>;
  private let open: Bool;
  private let closing: Int32;
  private let ticks: Int32;

  // The game's own widgets
  private let movers: array<wref<inkWidget>>;
  private let icon: wref<inkWidget>;
  private let list: wref<inkWidget>;
  private let title: wref<inkText>;
  private let titleText: String;
  private let titleCase: textLetterCase;
  private let track: wref<inkWidget>;
  private let left: Float;
  private let topEdge: Float;
  private let right: Float;
  private let bottom: Float;
  private let shift: Float;

  // Ours
  private let shard: ref<inkCanvas>;
  private let cells: array<ref<inkRectangle>>;
  private let cellsDone: Int32;
  private let hasShard: Bool;
  private let bars: array<ref<inkRectangle>>;
  private let levels: array<Float>;
  private let songTitle: ref<inkText>;
  private let songArtist: ref<inkText>;
  private let songAlbum: ref<inkText>;
  private let shardCode: ref<inkText>;
  private let progress: ref<inkRectangle>;
  private let timeNow: ref<inkText>;
  private let timeEnd: ref<inkText>;
  private let pauseLabel: ref<inkText>;
  private let nextTexts: array<ref<inkText>>;
  private let queryText: ref<inkText>;
  private let queryFill: ref<inkRectangle>;
  private let caret: ref<inkRectangle>;
  private let status: ref<inkText>;
  private let songVersion: Int32;
  private let wasPaused: Bool;
  private let typing: Bool;
  private let query: String;
  private let typedAt: Float;
  private let typingFrom: Float;
  private let held: array<Int32>;
  private let lastKey: Int32;
  private let lastKeyAt: Float;

  // The radio menu's own colors.
  public static func Red() -> HDRColor { return new HDRColor(1.1761, 0.3809, 0.3476, 1.0); }
  public static func Gold() -> HDRColor { return new HDRColor(1.1192, 0.8441, 0.2565, 1.0); }
  public static func White() -> HDRColor { return new HDRColor(0.95, 1.0, 1.0, 1.0); }
  public static func Dark() -> HDRColor { return new HDRColor(0.13, 0.02, 0.045, 1.0); }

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
    label.SetLetterCase(textLetterCase.UpperCase);
    label.SetText(text);
    label.SetTintColor(color);
    label.SetFitToContent(true);
    label.SetAnchor(inkEAnchor.TopLeft);
    label.SetAnchorPoint(align, 0.0);
    label.SetMargin(x, y, 0.0, 0.0);
    label.Reparent(parent);
    return label;
  }

  // The menu's frame shape: thin line, lower right corner cut off, optional heavy left edge.
  private final func Frame(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float, color: HDRColor, edge: Float, fill: Float) -> Void {
    let cut: Float = 28.0;
    let step: Float = 4.0;
    this.Rect(parent, x, y, w, h - cut, SpotifyPanel.Dark(), fill);
    let i: Int32 = 0;
    while i < 7 {
      let inset: Float = Cast<Float>(i + 1) * step;
      this.Rect(parent, x, y + h - cut + inset - step, w - inset, step, SpotifyPanel.Dark(), fill);
      this.Rect(parent, x + w - inset - 1.0, y + h - cut + inset - step, 6.0, 6.0, color, 1.0);
      i += 1;
    }
    this.Rect(parent, x, y, w, 4.0, color, 1.0);
    this.Rect(parent, x + w - 4.0, y, 4.0, h - cut, color, 1.0);
    this.Rect(parent, x, y + h - 4.0, w - cut, 4.0, color, 1.0);
    this.Rect(parent, x, y, MaxF(edge, 4.0), h, color, 1.0);
  }

  private final func Key(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, key: String, text: String, color: HDRColor) -> ref<inkText> {
    this.Rect(parent, x, y, w, 64.0, SpotifyPanel.Dark(), 0.5);
    this.Rect(parent, x + 4.0, y, w - 8.0, 5.0, SpotifyPanel.White(), 1.0);
    this.Rect(parent, x + 4.0, y + 59.0, w - 8.0, 5.0, SpotifyPanel.White(), 1.0);
    this.Rect(parent, x, y + 4.0, 5.0, 56.0, SpotifyPanel.White(), 1.0);
    this.Rect(parent, x + w - 5.0, y + 4.0, 5.0, 56.0, SpotifyPanel.White(), 1.0);
    this.Label(parent, x + w / 2.0, y + 4.0, 46, n"Bold", key, SpotifyPanel.White(), 0.5);
    return this.Label(parent, x + w + 14.0, y + 5.0, 46, n"Semi-Bold", text, color, 0.0);
  }

  // ------------------------------------------------- finding our way around

  private static func Has(parent: wref<inkWidget>, widget: wref<inkWidget>) -> Bool {
    let step: wref<inkWidget> = widget;
    let i: Int32 = 0;
    while IsDefined(step) && i < 30 {
      if step == parent {
        return true;
      }
      step = step.GetParentWidget();
      i += 1;
    }
    return false;
  }

  private final func GetPlace(widget: wref<inkWidget>) -> Vector2 {
    return SpotifyPanel.PlaceOf(this.screen, widget);
  }

  // Position on the 3840 x 2160 screen of the popup.
  public static func PlaceOf(screen: wref<inkCompoundWidget>, widget: wref<inkWidget>) -> Vector2 {
    let place: Vector2 = new Vector2(0.0, 0.0);
    let step: wref<inkWidget> = widget;
    let i: Int32 = 0;
    while IsDefined(step) && step != screen && i < 30 {
      let parent: wref<inkCompoundWidget> = step.GetParentWidget() as inkCompoundWidget;
      if IsDefined(parent) {
        let at: Vector2 = parent.GetChildPosition(step);
        place.X += at.X;
        place.Y += at.Y;
      }
      step = parent;
      i += 1;
    }
    return place;
  }

  private static func GetExtent(widget: wref<inkWidget>) -> Vector2 {
    let parent: wref<inkCompoundWidget> = widget.GetParentWidget() as inkCompoundWidget;
    if IsDefined(parent) {
      return parent.GetChildSize(widget);
    }
    return new Vector2(0.0, 0.0);
  }

  // Which parts of the menu to slide, and the area they cover. Full-screen layers such as
  // the red tint are looked through, and stay where they are.
  private final func Measure() -> Void {
    this.left = 10000.0;
    this.topEdge = 10000.0;
    let layer: wref<inkCompoundWidget> = this.screen;
    let depth: Int32 = 0;
    while IsDefined(layer) && depth < 6 {
      let deeper: wref<inkCompoundWidget> = null;
      let i: Int32 = 0;
      while i < layer.GetNumChildren() {
        let part: wref<inkWidget> = layer.GetWidgetByIndex(i);
        let extent: Vector2 = layer.GetChildSize(part);
        if extent.X < 3000.0 && NotEquals(part.GetName(), n"audiopsychosis_logo") {
          this.AddMover(part, extent);
        } else {
          if SpotifyPanel.Has(part, this.list) {
            deeper = part as inkCompoundWidget;
          }
        }
        i += 1;
      }
      layer = deeper;
      depth += 1;
    }
    FTLog("[Audiopsychosis] menu area " + FloatToString(this.left) + "," + FloatToString(this.topEdge) + " - " + FloatToString(this.right) + "," + FloatToString(this.bottom) + ", moving " + IntToString(ArraySize(this.movers)));
    // If the numbers make no sense, use the ones measured from a picture of the menu.
    if this.right - this.left < 900.0 || this.right - this.left > 1900.0 || this.topEdge < 0.0 || this.topEdge > 700.0 {
      this.left = 1240.0;
      this.right = 2600.0;
      this.topEdge = 238.0;
      this.bottom = 1970.0;
    }
  }

  private final func AddMover(part: wref<inkWidget>, extent: Vector2) -> Void {
    ArrayPush(this.movers, part);
    if part.IsVisible() && extent.X > 200.0 {
      let place: Vector2 = this.GetPlace(part);
      this.left = MinF(this.left, place.X);
      this.topEdge = MinF(this.topEdge, place.Y);
      this.right = MaxF(this.right, place.X + extent.X);
      this.bottom = MaxF(this.bottom, place.Y + extent.Y);
    }
  }

  private final func FindTitle(widget: wref<inkWidget>) -> Void {
    if IsDefined(this.title) || !IsDefined(widget) || widget == this.list || widget == this.track {
      return;
    }
    let text: wref<inkText> = widget as inkText;
    if IsDefined(text) {
      if StrFindFirst(StrUpper(GetLocalizedText(text.GetText())), "RADIO") >= 0 {
        this.title = text;
        this.titleText = text.GetText();
        this.titleCase = text.GetLetterCase();
      }
      return;
    }
    let parent: wref<inkCompoundWidget> = widget as inkCompoundWidget;
    if IsDefined(parent) {
      let i: Int32 = 0;
      while i < parent.GetNumChildren() {
        this.FindTitle(parent.GetWidgetByIndex(i));
        i += 1;
      }
    }
  }

  // One look at how the menu is built, for the log.
  private final func Describe(widget: wref<inkWidget>, depth: Int32) -> Void {
    if !IsDefined(widget) || depth > 7 {
      return;
    }
    let place: Vector2 = this.GetPlace(widget);
    let extent: Vector2 = SpotifyPanel.GetExtent(widget);
    let line: String = "[Audiopsychosis] tree " + IntToString(depth) + " " + NameToString(widget.GetClassName()) + " " + NameToString(widget.GetName());
    line += " @" + IntToString(RoundF(place.X)) + "," + IntToString(RoundF(place.Y)) + " " + IntToString(RoundF(extent.X)) + "x" + IntToString(RoundF(extent.Y));
    let text: wref<inkText> = widget as inkText;
    if IsDefined(text) {
      line += " '" + text.GetText() + "' size " + IntToString(text.GetFontSize());
    }
    FTLog(line);
    let parent: wref<inkCompoundWidget> = widget as inkCompoundWidget;
    if IsDefined(parent) {
      let i: Int32 = 0;
      while i < Min(parent.GetNumChildren(), widget == this.list ? 1 : 14) {
        this.Describe(parent.GetWidgetByIndex(i), depth + 1);
        i += 1;
      }
    }
  }

  // ------------------------------------------------------ opening, closing

  public static func Open(popup: ref<VehicleRadioPopupGameController>, player: wref<PlayerPuppet>, icon: wref<inkWidget>, list: wref<inkWidget>, track: wref<inkWidget>, logo: wref<inkWidget>, describe: Bool) -> ref<SpotifyPanel> {
    let panel: ref<SpotifyPanel> = new SpotifyPanel();
    panel.popup = popup;
    panel.player = player;
    panel.icon = icon;
    panel.list = list;
    panel.track = track;
    panel.screen = popup.GetRootCompoundWidget();
    if !IsDefined(panel.screen) || !IsDefined(icon) || !IsDefined(list) {
      return null;
    }
    if describe {
      panel.Describe(panel.screen, 0);
    }
    panel.Measure();
    panel.FindTitle(panel.screen);
    // Both columns together sit in the middle of the screen.
    panel.shift = -645.0;
    panel.root = new inkCanvas();
    panel.root.SetName(n"audiopsychosis");
    panel.root.SetSize(3840.0, 2160.0);
    panel.root.SetAnchor(inkEAnchor.TopLeft);
    panel.root.Reparent(panel.screen);
    panel.songVersion = -1;
    panel.open = true;
    panel.BuildShard();
    let y: Float = panel.topEdge + 22.0;
    if IsDefined(panel.title) {
      let at: Vector2 = panel.GetPlace(panel.title);
      let extent: Vector2 = SpotifyPanel.GetExtent(panel.title);
      if at.Y > 60.0 && at.Y < 800.0 && extent.Y > 10.0 && extent.Y < 200.0 {
        y = at.Y + extent.Y / 2.0 - 48.0;
      }
    }
    let column: ref<inkCanvas> = panel.Box(panel.root, panel.right + 110.0, y, 1180.0, 1700.0);
    panel.Build(column);
    panel.DrawQuery();
    panel.Animate(column, -260.0, 0.0, 0.0, 1.0, 0.1, 0.26);
    let i: Int32 = 0;
    ArrayPush(panel.movers, panel.root);
    if IsDefined(logo) {
      ArrayPush(panel.movers, logo);
    }
    while i < ArraySize(panel.movers) {
      panel.Slide(panel.movers[i], 0.0, panel.shift);
      i += 1;
    }
    GameInstance.GetCallbackSystem().RegisterCallback(n"Input/Key", panel, n"OnKey");
    panel.ScheduleTick();
    return panel;
  }

  // Stops all activity. The widgets go away together with the popup.
  public final func Shut() -> Void {
    if this.open {
      this.open = false;
      this.typing = false;
      if IsDefined(this.player) {
        this.player.NsrSetTyping(false);
      }
      GameInstance.GetCallbackSystem().UnregisterCallback(n"Input/Key", this);
    }
  }

  // Back to the plain radio: everything glides to where it came from.
  public final func Close() -> Void {
    if !this.open {
      return;
    }
    this.Shut();
    this.SetHeading("");
    let i: Int32 = 0;
    while i < ArraySize(this.movers) {
      if IsDefined(this.movers[i]) {
        this.Slide(this.movers[i], this.shift, 0.0);
      }
      i += 1;
    }
    this.Animate(this.root, this.shift, 0.0, 1.0, 0.0, 0.0, 0.16);
    this.root.SetOpacity(0.0);
    this.closing = 8;
    this.ScheduleTick();
  }

  // Ends the closing slide at once, also when Spotify is opened again halfway through it.
  public final func Finish() -> Void {
    if this.closing > 0 {
      this.closing = 0;
      let i: Int32 = 0;
      while i < ArraySize(this.movers) {
        if IsDefined(this.movers[i]) {
          this.movers[i].StopAllAnimations();
        }
        i += 1;
      }
      this.Place(0.0);
      if IsDefined(this.screen) {
        this.screen.RemoveChild(this.root);
      }
    }
  }

  private final func Animate(widget: ref<inkWidget>, fromX: Float, toX: Float, fromAlpha: Float, toAlpha: Float, delay: Float, duration: Float) -> Void {
    let animation: ref<inkAnimDef> = new inkAnimDef();
    let slide: ref<inkAnimTranslation> = new inkAnimTranslation();
    slide.SetStartTranslation(new Vector2(fromX, 0.0));
    slide.SetEndTranslation(new Vector2(toX, 0.0));
    slide.SetStartDelay(delay);
    slide.SetDuration(duration);
    slide.SetType(inkanimInterpolationType.Qubic);
    slide.SetMode(inkanimInterpolationMode.EasyOut);
    animation.AddInterpolator(slide);
    if fromAlpha != toAlpha {
      let fade: ref<inkAnimTransparency> = new inkAnimTransparency();
      fade.SetStartTransparency(fromAlpha);
      fade.SetEndTransparency(toAlpha);
      fade.SetStartDelay(delay);
      fade.SetDuration(duration);
      animation.AddInterpolator(fade);
    }
    widget.PlayAnimation(animation);
  }

  private final func Slide(widget: wref<inkWidget>, from: Float, to: Float) -> Void {
    this.Animate(widget, from, to, 1.0, 1.0, 0.0, 0.26);
  }

  // The menu's title: the section we are in, or the game's own text when empty.
  public final func SetHeading(text: String) -> Void {
    if IsDefined(this.title) {
      this.title.SetText(Equals(text, "") ? this.titleText : text);
      this.title.SetLetterCase(Equals(text, "") ? this.titleCase : textLetterCase.UpperCase);
    }
  }

  // -------------------------------------------------------------- layout

  private final func BuildShard() -> Void {
    let middle: Vector2 = SpotifyPanel.IconCenter(this.screen, this.icon);
    this.shard = this.Box(this.root, middle.X - 192.0, middle.Y - 192.0, 384.0, 384.0);
  }

  // The middle of the station logo's frame. Before the menu is laid out, or if the numbers
  // make no sense, the spot measured from a picture of the menu.
  public static func IconCenter(screen: wref<inkCompoundWidget>, icon: wref<inkWidget>) -> Vector2 {
    let place: Vector2 = SpotifyPanel.PlaceOf(screen, icon);
    let extent: Vector2 = SpotifyPanel.GetExtent(icon);
    let middle: Vector2 = new Vector2(place.X + extent.X / 2.0, place.Y + extent.Y / 2.0);
    if extent.X < 20.0 || middle.X < 1240.0 || middle.X > 2000.0 || middle.Y < 350.0 || middle.Y > 1000.0 {
      return new Vector2(1534.0, 639.0);
    }
    return middle;
  }

  public final func HasShard() -> Bool {
    return this.hasShard;
  }

  private final func Build(r: ref<inkCanvas>) -> Void {
    let i: Int32 = 0;
    this.Label(r, 0.0, -36.0, 26, n"Medium", "AUDIOPSYCHOSIS_LINK.EXE", SpotifyPanel.Red(), 0.0);
    this.Frame(r, 0.0, 0.0, 1180.0, 96.0, SpotifyPanel.Red(), 28.0, 0.7);
    this.Label(r, 54.0, 13.0, 58, n"Semi-Bold", "NOW PLAYING", SpotifyPanel.White(), 0.0);
    this.shardCode = this.Label(r, 1130.0, 28.0, 38, n"Medium", "", SpotifyPanel.Red(), 1.0);
    this.songTitle = this.Label(r, 0.0, 136.0, 82, n"Semi-Bold", "NO SIGNAL", SpotifyPanel.White(), 0.0);
    this.songArtist = this.Label(r, 0.0, 236.0, 54, n"Semi-Bold", "PICK A SONG TO JACK IN", SpotifyPanel.Gold(), 0.0);
    this.songAlbum = this.Label(r, 0.0, 304.0, 40, n"Medium", "", SpotifyPanel.Red(), 0.0);
    while i < 40 {
      ArrayPush(this.bars, this.Rect(r, Cast<Float>(i) * 29.7, 594.0, 18.0, 6.0, SpotifyPanel.Red(), 1.0));
      ArrayPush(this.levels, 0.0);
      i += 1;
    }
    this.Rect(r, 0.0, 634.0, 1180.0, 8.0, SpotifyPanel.Dark(), 0.85);
    this.progress = this.Rect(r, 0.0, 634.0, 1.0, 8.0, SpotifyPanel.Gold(), 1.0);
    this.timeNow = this.Label(r, 0.0, 654.0, 42, n"Medium", "0:00", SpotifyPanel.White(), 0.0);
    this.timeEnd = this.Label(r, 1180.0, 654.0, 42, n"Medium", "0:00", SpotifyPanel.White(), 1.0);
    this.Key(r, 0.0, 742.0, 64.0, "Q", "PREVIOUS", SpotifyPanel.Gold());
    this.pauseLabel = this.Key(r, 460.0, 742.0, 64.0, "X", "PAUSE", SpotifyPanel.Red());
    this.Key(r, 860.0, 742.0, 64.0, "E", "NEXT", SpotifyPanel.Gold());
    this.Label(r, 0.0, 868.0, 46, n"Semi-Bold", "UP NEXT", SpotifyPanel.Gold(), 0.0);
    this.Rect(r, 0.0, 930.0, 1180.0, 3.0, SpotifyPanel.Red(), 1.0);
    i = 0;
    while i < 3 {
      ArrayPush(this.nextTexts, this.Label(r, 0.0, 950.0 + Cast<Float>(i) * 76.0, 48, n"Medium", "", SpotifyPanel.White(), 0.0));
      i += 1;
    }
    this.Label(r, 0.0, 1222.0, 46, n"Semi-Bold", "SEARCH", SpotifyPanel.Gold(), 0.0);
    this.queryFill = this.Rect(r, 0.0, 1290.0, 1180.0, 80.0, SpotifyPanel.White(), 0.0);
    this.Frame(r, 0.0, 1290.0, 1180.0, 108.0, SpotifyPanel.White(), 4.0, 0.35);
    this.queryText = this.Label(r, 40.0, 1310.0, 54, n"Semi-Bold", "", SpotifyPanel.White(), 0.0);
    this.caret = this.Rect(r, 42.0, 1318.0, 24.0, 52.0, SpotifyPanel.White(), 0.0);
    this.Rect(r, 0.0, 1584.0, 1180.0, 4.0, SpotifyPanel.Red(), 1.0);
    this.status = this.Label(r, 1180.0, 1604.0, 40, n"Medium", "", SpotifyPanel.Red(), 1.0);
  }

  // ------------------------------------------------------------ the song

  public final func SetStatus(text: String, bad: Bool) -> Void {
    this.status.SetText(text);
    this.status.SetTintColor(bad ? SpotifyPanel.Gold() : SpotifyPanel.Red());
  }

  private final func DrawSong(song: ref<SpotifySong>) -> Void {
    this.songVersion = song.version;
    this.songTitle.SetText(song.title);
    this.songArtist.SetText(song.artist);
    this.songAlbum.SetText(song.album);
    this.shardCode.SetText(song.code);
    let i: Int32 = 0;
    while i < ArraySize(this.nextTexts) {
      this.nextTexts[i].SetText(i < ArraySize(song.next) ? song.next[i] : "");
      i += 1;
    }
    this.shard.RemoveAllChildren();
    ArrayClear(this.cells);
    this.cellsDone = 0;
    this.hasShard = NotEquals(song.glyph, "");
    this.popup.NsrShowIcon();
    this.Animate(this.songTitle, 70.0, 0.0, 0.0, 1.0, 0.0, 0.2);
    this.Animate(this.songArtist, 70.0, 0.0, 0.0, 1.0, 0.05, 0.2);
    this.Animate(this.songAlbum, 70.0, 0.0, 0.0, 1.0, 0.1, 0.2);
    this.popup.NsrRefreshStations();
  }

  // The shard: 32 x 32 cells, drawn where the station logo sits, a few lines per tick.
  private final func DrawShard(song: ref<SpotifySong>, lines: Int32) -> Void {
    let last: Int32 = Min(this.cellsDone + lines * 32, StrLen(song.glyph));
    while this.cellsDone < last {
      let tone: Int32 = StringToInt(StrMid(song.glyph, this.cellsDone, 1), 0);
      if tone > 0 && tone <= ArraySize(song.colors) {
        let x: Float = Cast<Float>(this.cellsDone % 32) * 12.0;
        let y: Float = Cast<Float>(this.cellsDone / 32) * 12.0;
        ArrayPush(this.cells, this.Rect(this.shard, x + 0.5, y + 0.5, 11.0, 11.0, song.colors[tone - 1], 1.0));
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
    let tick: ref<SpotifyPanelTick> = new SpotifyPanelTick();
    tick.panel = this;
    GameInstance.GetDelaySystem(this.player.GetGame()).DelayCallback(tick, 0.05, false);
  }

  public final func OnTick() -> Void {
    if !IsDefined(this.popup) || !IsDefined(this.player) || !IsDefined(this.screen) {
      return;
    }
    if this.closing > 0 {
      this.closing -= 1;
      if this.closing == 0 {
        this.closing = 1;
        this.Finish();
      } else {
        this.ScheduleTick();
      }
      return;
    }
    if !this.open {
      return;
    }
    this.ticks += 1;
    if this.ticks == 7 {
      this.Place(this.shift);
    }
    let song: ref<SpotifySong> = this.player.NsrGetSong();
    let playing: Bool = this.player.NsrIsActive() && !this.player.NsrIsPaused();
    if IsDefined(song) && this.player.NsrIsActive() {
      if song.version != this.songVersion {
        this.DrawSong(song);
      }
      this.DrawShard(song, 3);
      let position: Float = this.player.NsrGetSongPosition();
      let part: Float = song.duration > 0.0 ? ClampF(position / song.duration, 0.0, 1.0) : 0.0;
      this.progress.SetSize(MaxF(1180.0 * part, 1.0), 8.0);
      this.timeNow.SetText(SpotifyPanel.Clock(position));
      this.timeEnd.SetText(SpotifyPanel.Clock(song.duration));
    }
    if NotEquals(this.wasPaused, this.player.NsrIsPaused()) {
      this.wasPaused = this.player.NsrIsPaused();
      this.pauseLabel.SetText(this.wasPaused ? "RESUME" : "PAUSE");
      this.popup.NsrRefreshStations();
    }
    this.PulseBars(playing && IsDefined(song) && song.duration > 0.0);
    this.Glitch();
    // Holding backspace keeps erasing.
    if this.typing && this.lastKey == EnumInt(EInputKey.IK_Backspace) && ArrayContains(this.held, this.lastKey) && this.Now() - this.lastKeyAt > 0.45 && this.Now() - this.lastKeyAt < 5.0 {
      this.Erase();
    }
    this.caret.SetOpacity(this.typing && (this.ticks / 8) % 2 == 0 ? 1.0 : 0.0);
    this.ScheduleTick();
  }

  private final func Place(x: Float) -> Void {
    let i: Int32 = 0;
    while i < ArraySize(this.movers) {
      if IsDefined(this.movers[i]) {
        this.movers[i].SetTranslation(x, 0.0);
      }
      i += 1;
    }
  }

  // Not a real spectrum: Spotify does not share one. It moves only while music plays.
  private final func PulseBars(playing: Bool) -> Void {
    let i: Int32 = 0;
    while i < ArraySize(this.bars) {
      let target: Float = 0.0;
      if playing {
        target = RandRangeF(0.05, 1.0) * (1.0 - 0.017 * AbsF(Cast<Float>(i) - 14.0));
      }
      this.levels[i] = this.levels[i] + (target - this.levels[i]) * (target > this.levels[i] ? 0.5 : 0.22);
      let height: Float = 6.0 + 190.0 * this.levels[i];
      this.bars[i].SetSize(18.0, height);
      this.bars[i].SetTranslation(0.0, 6.0 - height);
      i += 1;
    }
  }

  // Every few seconds the shard tears for a moment.
  private final func Glitch() -> Void {
    let phase: Int32 = this.ticks % 90;
    if phase == 60 || phase == 62 {
      let slice: Int32 = RandRange(0, 32);
      let shove: Float = RandRangeF(-36.0, 36.0);
      let i: Int32 = 0;
      while i < ArraySize(this.cells) {
        let margin: inkMargin = this.cells[i].GetMargin();
        let line: Int32 = RoundF((margin.top - 0.5) / 12.0);
        if line >= slice && line < slice + 5 {
          this.cells[i].SetTranslation(shove, 0.0);
        }
        i += 1;
      }
    }
    if phase == 64 {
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
    // The key that opened the search is not part of it.
    this.typingFrom = this.typedAt + 0.12;
    this.query = "";
    this.player.NsrSetTyping(true);
    FTLog("[Audiopsychosis] search opened");
    this.DrawQuery();
  }

  private final func StopTyping() -> Void {
    this.typing = false;
    this.typedAt = this.Now();
    this.player.NsrSetTyping(false);
    FTLog("[Audiopsychosis] search closed: " + this.query);
    this.DrawQuery();
  }

  public final func DrawQuery() -> Void {
    let hint: Bool = !this.typing && Equals(this.query, "");
    this.queryText.SetText(hint ? "PRESS TAB TO SCAN THE NET" : this.query);
    this.queryText.SetOpacity(hint ? 0.45 : 1.0);
    this.queryFill.SetOpacity(this.typing ? 0.28 : 0.0);
    let size: Vector2 = this.queryText.GetDesiredSize();
    this.caret.SetTranslation(Equals(this.query, "") ? 0.0 : size.X + 8.0, 0.0);
  }

  // The game can report one key press more than once. Only the first report counts,
  // until the key is let go.
  private final func IsNewPress(evt: ref<KeyInputEvent>) -> Bool {
    let key: Int32 = EnumInt(evt.GetKey());
    if Equals(evt.GetAction(), EInputAction.IACT_Release) {
      ArrayRemove(this.held, key);
      return false;
    }
    if NotEquals(evt.GetAction(), EInputAction.IACT_Press) {
      return false;
    }
    let since: Float = this.Now() - this.lastKeyAt;
    if key == this.lastKey && (since < 0.05 || ArrayContains(this.held, key) && since < 1.0) {
      return false;
    }
    if !ArrayContains(this.held, key) {
      ArrayPush(this.held, key);
    }
    this.lastKey = key;
    this.lastKeyAt = this.Now();
    return true;
  }

  private final func Erase() -> Void {
    this.query = StrLeft(this.query, Max(StrLen(this.query) - 1, 0));
    this.DrawQuery();
  }

  protected cb func OnKey(evt: ref<KeyInputEvent>) -> Void {
    if !this.open || !IsDefined(this.popup) || !IsDefined(this.player) || !this.IsNewPress(evt) {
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
    if key == EnumInt(EInputKey.IK_Escape) {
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
      this.Erase();
    } else {
      if StrLen(this.query) < 40 && this.Now() >= this.typingFrom {
        this.query += SpotifyPanel.Character(key);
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

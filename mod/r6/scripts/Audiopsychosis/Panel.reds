// Audiopsychosis 0.9.1 - the Spotify column next to the game's own radio menu.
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
  private let hint: wref<inkText>;
  private let tag: wref<inkText>;
  private let item: wref<inkText>;
  private let small: wref<inkText>;
  private let keys: ref<SpotifyKeys>;
  private let keyImages: array<ref<inkImage>>;
  private let keyNames: array<ref<inkText>>;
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
  public static func Cyan() -> HDRColor { return new HDRColor(0.3686, 0.9647, 1.0, 1.0); }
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

  // --------------------------------------------------- copying the menu's own pieces

  private static func Find(widget: wref<inkWidget>, name: CName, depth: Int32) -> wref<inkWidget> {
    let parent: wref<inkCompoundWidget> = widget as inkCompoundWidget;
    if !IsDefined(parent) || depth > 12 {
      return null;
    }
    let i: Int32 = 0;
    while i < parent.GetNumChildren() {
      let child: wref<inkWidget> = parent.GetWidgetByIndex(i);
      if IsDefined(child) {
        if Equals(child.GetName(), name) {
          return child;
        }
        let deeper: wref<inkWidget> = SpotifyPanel.Find(child, name, depth + 1);
        if IsDefined(deeper) {
          return deeper;
        }
      }
      i += 1;
    }
    return null;
  }

  private static func FindText(widget: wref<inkWidget>, path: CName, name: CName) -> wref<inkText> {
    // Directly inside first: a key hint also has other things called "text" deeper down.
    let parent: wref<inkCompoundWidget> = SpotifyPanel.Find(widget, path, 0) as inkCompoundWidget;
    let i: Int32 = 0;
    while IsDefined(parent) && i < parent.GetNumChildren() {
      let child: wref<inkText> = parent.GetWidgetByIndex(i) as inkText;
      if IsDefined(child) && Equals(child.GetName(), name) {
        return child;
      }
      i += 1;
    }
    return SpotifyPanel.Find(parent, name, 0) as inkText;
  }

  // Color, style and glow of a widget of the menu, whatever they are in this game version.
  private final func Dress(widget: ref<inkWidget>, model: wref<inkWidget>) -> Void {
    let step: wref<inkWidget> = model;
    let i: Int32 = 0;
    while IsDefined(step) && i < 12 {
      if ResRef.IsValid(step.GetStylePath()) {
        widget.SetStyle(step.GetStylePath());
        i = 12;
      } else {
        step = step.GetParentWidget();
        i += 1;
      }
    }
    widget.SetTintColor(model.GetTintColor());
    let manager: ref<inkPropertyManager> = model.propertyManager;
    if IsDefined(manager) {
      let bindings: array<inkPropertyBinding> = manager.bindings;
      let j: Int32 = 0;
      while j < ArraySize(bindings) {
        let binding: inkPropertyBinding = bindings[j];
        // Sizes and weights are set by hand, so every role keeps exactly one size.
        if Equals(binding.propertyName, n"tintColor") {
          widget.BindProperty(binding.propertyName, binding.stylePath);
        }
        j += 1;
      }
    }
    let effects: array<ref<inkIEffect>> = model.effects;
    let k: Int32 = 0;
    while k < ArraySize(effects) {
      let glow: ref<inkInnerGlowEffect> = effects[k] as inkInnerGlowEffect;
      if IsDefined(glow) {
        let copy: ref<inkInnerGlowEffect> = new inkInnerGlowEffect();
        copy.isEnabled = glow.isEnabled;
        copy.effectName = glow.effectName;
        copy.colorR = glow.colorR;
        copy.colorG = glow.colorG;
        copy.colorB = glow.colorB;
        copy.colorA = glow.colorA;
        copy.offsetX = glow.offsetX;
        copy.offsetY = glow.offsetY;
        widget.AddEffect(copy);
      }
      k += 1;
    }
  }

  // The menu's cyan, for pieces of our own that have no color link yet.
  // Never call UnbindProperty: on a widget without links the game crashes.
  private final func MakeCyan(widget: ref<inkWidget>) -> Void {
    widget.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    widget.SetTintColor(SpotifyPanel.Cyan());
    widget.BindProperty(n"tintColor", n"MainColors.Blue");
  }

  // A text that looks exactly like one of the menu's own.
  private final func Like(model: wref<inkText>, parent: ref<inkCompoundWidget>, x: Float, y: Float, size: Int32, text: String, align: Float) -> ref<inkText> {
    let isRed: Bool = model != this.title;
    let label: ref<inkText> = this.Label(parent, x, y, size, n"Medium", text, isRed ? SpotifyPanel.Red() : SpotifyPanel.Cyan(), align);
    if IsDefined(model) {
      label.SetFontStyle(model.GetFontStyle());
      label.SetTracking(model.GetTracking());
      this.Dress(label, model);
    }
    return label;
  }

  private final func Picture(model: wref<inkImage>, parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float, cyan: Bool) -> ref<inkImage> {
    let image: ref<inkImage> = new inkImage();
    let atlas: ResourceAsyncRef = model.textureAtlas;
    image.SetAtlasResource(ResourceAsyncRef.GetPath(atlas));
    image.SetTexturePart(model.GetTexturePart());
    image.useNineSliceScale = model.useNineSliceScale;
    image.nineSliceScale = model.nineSliceScale;
    image.tileType = model.tileType;
    image.mirrorType = model.mirrorType;
    image.SetContentHAlign(model.GetContentHAlign());
    image.SetContentVAlign(model.GetContentVAlign());
    image.SetOpacity(model.GetOpacity());
    image.SetAnchor(inkEAnchor.TopLeft);
    image.SetMargin(x, y, 0.0, 0.0);
    image.SetSize(w, h);
    if cyan {
      this.MakeCyan(image);
      image.SetOpacity(0.8);
    } else {
      this.Dress(image, model);
    }
    image.Reparent(parent);
    return image;
  }

  // The title card, made of the same pictures as the one next to it: 1170 x 77.
  private final func Card(parent: ref<inkCompoundWidget>, y: Float, cyan: Bool) -> Void {
    let holder: wref<inkWidget> = SpotifyPanel.Find(this.screen, n"top_holder", 0);
    let bar: wref<inkCompoundWidget> = SpotifyPanel.Find(holder, n"barHolder", 0) as inkCompoundWidget;
    let bracket: wref<inkCompoundWidget> = SpotifyPanel.Find(holder, n"bracket", 0) as inkCompoundWidget;
    let done: Bool = false;
    let i: Int32 = 0;
    while IsDefined(bar) && i < bar.GetNumChildren() {
      let piece: wref<inkImage> = bar.GetWidgetByIndex(i) as inkImage;
      if IsDefined(piece) && piece.IsVisible() {
        this.Picture(piece, parent, cyan ? 0.0 : 22.0, y, cyan ? 1170.0 : 1148.0, 77.0, cyan && Equals(piece.GetName(), n"frame_topBar"));
        done = true;
      }
      i += 1;
    }
    i = 0;
    while !cyan && IsDefined(bracket) && i < bracket.GetNumChildren() {
      let edge: wref<inkImage> = bracket.GetWidgetByIndex(i) as inkImage;
      if IsDefined(edge) && edge.IsVisible() {
        this.Picture(edge, parent, 0.0, y, 20.0, 77.0, false);
      }
      i += 1;
    }
    if !done {
      this.Rect(parent, 0.0, y, 1170.0, 77.0, SpotifyPanel.Dark(), 0.6);
      this.Rect(parent, 0.0, y + 74.0, 1170.0, 3.0, cyan ? SpotifyPanel.Cyan() : SpotifyPanel.Red(), 1.0);
    }
  }

  private final func Line(parent: ref<inkCompoundWidget>, y: Float) -> Void {
    let line: ref<inkRectangle> = this.Rect(parent, 0.0, y, 1170.0, 3.0, SpotifyPanel.Red(), 1.0);
    let model: wref<inkWidget> = SpotifyPanel.Find(this.screen, n"divider-top", 0);
    if IsDefined(model) {
      this.Dress(line, model);
      line.SetOpacity(model.GetOpacity());
    }
  }

  // A key as the game draws it, from the game's own set of key pictures.
  private final func KeyPicture(parent: ref<inkCompoundWidget>, x: Float, y: Float, key: EInputKey) -> Void {
    let name: String = SpotifyKeys.Name(key);
    let written: ref<inkText> = this.Like(this.title, parent, x + 32.0, y + 8.0, 38, "[" + name + "]", 0.5);
    written.SetVisible(false);
    let image: ref<inkImage> = new inkImage();
    image.SetAtlasResource(r"base\\gameplay\\gui\\common\\input\\icons_keyboard.inkatlas");
    image.SetTexturePart(StringToName("kb_" + StrLower(name)));
    image.SetAnchor(inkEAnchor.TopLeft);
    image.SetMargin(x, y, 0.0, 0.0);
    image.SetSize(64.0, 64.0);
    image.Reparent(parent);
    this.MakeCyan(image);
    ArrayPush(this.keyImages, image);
    ArrayPush(this.keyNames, written);
  }

  // Keys the game has no picture for are written out. Pictures need a moment to load.
  private final func CheckKeys() -> Void {
    let i: Int32 = 0;
    while i < ArraySize(this.keyImages) {
      if !this.keyImages[i].IsTexturePartExist(this.keyImages[i].GetTexturePart()) {
        this.keyImages[i].SetVisible(false);
        this.keyNames[i].SetVisible(true);
        FTLog("[Audiopsychosis] no key picture " + NameToString(this.keyImages[i].GetTexturePart()));
      }
      i += 1;
    }
  }

  private final func Key(parent: ref<inkCompoundWidget>, x: Float, y: Float, key: EInputKey, text: String) -> ref<inkText> {
    this.KeyPicture(parent, x, y, key);
    return this.Like(this.hint, parent, x + 69.0, y + 8.0, 38, text, 0.0);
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

  private final func TakeTitle(text: wref<inkText>) -> Void {
    if IsDefined(text) {
      this.title = text;
      this.titleText = text.GetText();
      this.titleCase = text.GetLetterCase();
    }
  }

  // How one widget gets its looks, for the log.
  private static func Explain(widget: wref<inkWidget>) -> Void {
    if !IsDefined(widget) {
      return;
    }
    let tint: HDRColor = widget.GetTintColor();
    let line: String = "[Audiopsychosis] look " + NameToString(widget.GetName()) + " tint " + FloatToString(tint.Red) + "," + FloatToString(tint.Green) + "," + FloatToString(tint.Blue) + " opacity " + FloatToString(widget.GetOpacity());
    let manager: ref<inkPropertyManager> = widget.propertyManager;
    if IsDefined(manager) {
      let bindings: array<inkPropertyBinding> = manager.bindings;
      let i: Int32 = 0;
      while i < ArraySize(bindings) {
        let binding: inkPropertyBinding = bindings[i];
        line += " | " + NameToString(binding.propertyName) + "=" + NameToString(binding.stylePath);
        i += 1;
      }
    }
    let effects: array<ref<inkIEffect>> = widget.effects;
    let j: Int32 = 0;
    while j < ArraySize(effects) {
      line += " | effect " + NameToString(effects[j].GetClassName());
      j += 1;
    }
    let text: wref<inkText> = widget as inkText;
    if IsDefined(text) {
      line += " | font " + NameToString(text.GetFontStyle()) + " " + IntToString(text.GetFontSize());
    }
    let image: wref<inkImage> = widget as inkImage;
    if IsDefined(image) {
      line += " | part " + NameToString(image.GetTexturePart());
    }
    FTLog(line);
  }

  private final func FindTitle(widget: wref<inkWidget>) -> Void {
    if IsDefined(this.title) || !IsDefined(widget) || widget == this.list || widget == this.track {
      return;
    }
    let text: wref<inkText> = widget as inkText;
    if IsDefined(text) {
      if StrFindFirst(StrUpper(GetLocalizedText(text.GetText())), "RADIO") >= 0 {
        this.TakeTitle(text);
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

  public static func Open(popup: ref<VehicleRadioPopupGameController>, player: wref<PlayerPuppet>, icon: wref<inkWidget>, list: wref<inkWidget>, track: wref<inkWidget>, logo: wref<inkWidget>, item: wref<inkText>, describe: Bool) -> ref<SpotifyPanel> {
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
    panel.TakeTitle(SpotifyPanel.Find(panel.screen, n"RadioportTitle", 0) as inkText);
    panel.FindTitle(panel.screen);
    panel.tag = SpotifyPanel.FindText(panel.screen, n"volume-percentage", n"volume");
    panel.hint = SpotifyPanel.FindText(panel.screen, n"inputClose", n"text");
    panel.small = SpotifyPanel.Find(panel.screen, n"fluff_name-t", 0) as inkText;
    panel.item = item;
    panel.keys = new SpotifyKeys();
    panel.keys.Load();
    if describe {
      SpotifyPanel.Explain(panel.title);
      SpotifyPanel.Explain(track);
      SpotifyPanel.Explain(panel.tag);
      SpotifyPanel.Explain(panel.hint);
      SpotifyPanel.Explain(item);
      SpotifyPanel.Explain(SpotifyPanel.Find(SpotifyPanel.Find(panel.screen, n"inputClose", 0), n"inputIcon", 0));
      SpotifyPanel.Explain(SpotifyPanel.Find(panel.screen, n"frame_topBar", 0));
      SpotifyPanel.Explain(SpotifyPanel.Find(panel.screen, n"bg_topBar", 0));
      SpotifyPanel.Explain(SpotifyPanel.Find(panel.screen, n"divider-top", 0));
    }
    // Both columns together sit in the middle of the screen.
    panel.shift = -640.0;
    panel.root = new inkCanvas();
    panel.root.SetName(n"audiopsychosis");
    panel.root.SetSize(3840.0, 2160.0);
    panel.root.SetAnchor(inkEAnchor.TopLeft);
    panel.root.Reparent(panel.screen);
    panel.songVersion = -1;
    panel.open = true;
    panel.BuildShard();
    let y: Float = panel.topEdge - 4.0;
    if IsDefined(panel.title) {
      let at: Vector2 = panel.GetPlace(panel.title);
      let extent: Vector2 = SpotifyPanel.GetExtent(panel.title);
      if at.Y > 60.0 && at.Y < 800.0 && extent.Y > 10.0 && extent.Y < 200.0 {
        y = at.Y - 8.0;
      }
    }
    let column: ref<inkCanvas> = panel.Box(panel.root, panel.right + 110.0, y, 1170.0, 1600.0);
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
      if this.typing && IsDefined(this.player) {
        this.player.NsrSetTyping(false);
      }
      this.typing = false;
      this.keys.Release();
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

  // Same measures as the column next to it. Four text sizes, as in the menu itself:
  // 50 titles and rows, 42 labels, 38 key hints and details, 20 fine print.
  private final func Build(r: ref<inkCanvas>) -> Void {
    let i: Int32 = 0;
    this.Like(this.small, r, 0.0, -30.0, 20, "AUDIOPSYCHOSIS_LINK.EXE", 0.0);
    this.Card(r, 0.0, false);
    this.Like(this.title, r, 48.0, 8.0, 50, "NOW PLAYING", 0.0);
    this.shardCode = this.Like(this.small, r, 0.0, 101.0, 20, "DATA SHARD", 0.0);
    this.Line(r, 129.0);
    this.songTitle = this.Like(this.title, r, 0.0, 160.0, 50, "NO SIGNAL", 0.0);
    this.songArtist = this.Like(this.tag, r, 0.0, 228.0, 42, "PICK A SONG TO JACK IN", 0.0);
    this.songAlbum = this.Like(this.hint, r, 0.0, 288.0, 38, "", 0.0);
    while i < 40 {
      let bar: ref<inkRectangle> = this.Rect(r, Cast<Float>(i) * 29.5, 554.0, 18.0, 6.0, SpotifyPanel.Red(), 1.0);
      if IsDefined(this.tag) {
        this.Dress(bar, this.tag);
      }
      ArrayPush(this.bars, bar);
      ArrayPush(this.levels, 0.0);
      i += 1;
    }
    this.Rect(r, 0.0, 588.0, 1170.0, 6.0, SpotifyPanel.Dark(), 0.85);
    this.progress = this.Rect(r, 0.0, 588.0, 1.0, 6.0, SpotifyPanel.Cyan(), 1.0);
    this.MakeCyan(this.progress);
    this.timeNow = this.Like(this.title, r, 0.0, 606.0, 38, "0:00", 0.0);
    this.timeEnd = this.Like(this.title, r, 1170.0, 606.0, 38, "0:00", 1.0);
    this.Key(r, 0.0, 690.0, this.keys.audiopsychosisPrevious, "PREVIOUS");
    this.pauseLabel = this.Key(r, 440.0, 690.0, this.keys.audiopsychosisPause, "PAUSE");
    this.Key(r, 830.0, 690.0, this.keys.audiopsychosisNext, "NEXT");
    this.Like(this.tag, r, 0.0, 800.0, 42, "UP NEXT", 0.0);
    this.Line(r, 860.0);
    i = 0;
    while i < 3 {
      ArrayPush(this.nextTexts, this.Like(this.title, r, 0.0, 880.0 + Cast<Float>(i) * 70.0, 50, "", 0.0));
      i += 1;
    }
    this.Like(this.tag, r, 0.0, 1134.0, 42, "SEARCH", 0.0);
    this.KeyPicture(r, 1106.0, 1126.0, this.keys.audiopsychosisSearch);
    this.Card(r, 1204.0, true);
    this.queryText = this.Like(this.title, r, 34.0, 1212.0, 50, "", 0.0);
    this.caret = this.Rect(r, 36.0, 1218.0, 20.0, 48.0, SpotifyPanel.Cyan(), 0.0);
    this.Line(r, 1411.0);
    this.status = this.Like(this.hint, r, 1140.0, 1452.0, 38, "", 1.0);
  }

  // ------------------------------------------------------------ the song

  public final func SetStatus(text: String, bad: Bool) -> Void {
    this.status.SetText(text);
    this.status.SetOpacity(bad ? 1.0 : 0.7);
  }

  private final func DrawSong(song: ref<SpotifySong>) -> Void {
    this.songVersion = song.version;
    this.songTitle.SetText(song.title);
    this.songArtist.SetText(song.artist);
    this.songAlbum.SetText(song.album);
    this.shardCode.SetText("DATA SHARD " + song.code);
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
    if this.ticks == 20 {
      this.CheckKeys();
    }
    if this.typing {
      this.player.NsrKeepTyping();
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
      this.progress.SetSize(MaxF(1170.0 * part, 1.0), 6.0);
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
    this.queryText.SetText(hint ? "SCAN THE NET" : this.query);
    this.queryText.SetOpacity(hint ? 0.45 : 1.0);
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
      if key == EnumInt(this.keys.audiopsychosisSearch) {
        this.StartTyping();
      }
      if key == EnumInt(this.keys.audiopsychosisPrevious) {
        this.popup.NsrTransport("previous");
      }
      if key == EnumInt(this.keys.audiopsychosisNext) {
        this.popup.NsrTransport("next");
      }
      if key == EnumInt(this.keys.audiopsychosisPause) {
        this.popup.NsrTransport("pause");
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

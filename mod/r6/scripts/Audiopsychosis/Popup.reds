// Audiopsychosis 1.1 - radio popup
// Adds a "Spotify" row to the game's own radio popup, which fills the same list with your music
// and opens the Spotify column next to it.
// Only @wrapMethod / @addField / @addMethod are used. Nothing is written to save games.
module Audiopsychosis

// -------------------------------------------------------------- station list

// The popup is the only vanilla caller of this function.
@wrapMethod(VehiclesManagerDataHelper)
public final static func GetRadioStations(player: ref<GameObject>) -> array<ref<IScriptable>> {
  let source: array<ref<IScriptable>> = wrappedMethod(player);
  let rows: array<ref<IScriptable>>;
  let row: ref<SpotifyRowData> = SpotifyRowData.Create(0, "", "Audiopsychosis", "", "", 0);
  let i: Int32 = 0;
  while i < ArraySize(source) {
    ArrayPush(rows, source[i]);
    if i == 0 {
      ArrayPush(rows, row);
    }
    i += 1;
  }
  if ArraySize(source) == 0 {
    ArrayPush(rows, row);
  }
  return rows;
}

// ---------------------------------------------------------------- row widget

// Vanilla calls this whenever a row's data or the playing station changes.
@wrapMethod(RadioStationListItemController)
private final func UpdateEquializer() -> Void {
  wrappedMethod();
  let row: ref<SpotifyRowData> = this.m_stationData as SpotifyRowData;
  if IsDefined(row) {
    inkTextRef.SetText(this.m_label, row.title);
    this.NsrShowDetail(row);
    inkWidgetRef.SetVisible(this.m_equilizerIcon, row.isPlaying);
    inkWidgetRef.SetVisible(this.m_codeTLicon, !row.isPlaying);
  } else {
    this.NsrShowDetail(null);
  }
}

@addMethod(RadioStationListItemController)
public final func NsrGetLabel() -> wref<inkText> {
  return inkTextRef.Get(this.m_label) as inkText;
}

// Artist and length at the right end of the game's own row.
@addMethod(RadioStationListItemController)
private final func NsrShowDetail(row: ref<SpotifyRowData>) -> Void {
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(root) {
    return;
  }
  let detail: ref<inkText> = root.GetWidgetByPathName(n"nsr_detail") as inkText;
  let text: String = "";
  if IsDefined(row) {
    text = row.subtitle;
    if NotEquals(row.extra, "") {
      text += (Equals(text, "") ? "" : "   ") + row.extra;
    }
  }
  if !IsDefined(detail) {
    if Equals(text, "") {
      return;
    }
    detail = new inkText();
    detail.SetName(n"nsr_detail");
    detail.SetFontFamily("base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily");
    detail.SetFontStyle(n"Medium");
    detail.SetFontSize(38);
    detail.SetLetterCase(textLetterCase.UpperCase);
    detail.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    detail.SetTintColor(SpotifyPanel.Red());
    detail.BindProperty(n"tintColor", n"MainColors.Red");
    detail.SetFitToContent(true);
    detail.SetAnchor(inkEAnchor.CenterRight);
    detail.SetAnchorPoint(1.0, 0.5);
    detail.SetHAlign(inkEHorizontalAlign.Right);
    detail.SetVAlign(inkEVerticalAlign.Center);
    detail.SetMargin(0.0, 0.0, 40.0, 0.0);
    detail.Reparent(root);
  }
  detail.SetText(text);
  detail.SetVisible(NotEquals(text, ""));
}

// ------------------------------------------------------------- popup: fields

// 0 = the game's station list, 1 = library, 2 = songs, 3 = search results
@addField(VehicleRadioPopupGameController)
private let nsrLevel: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrPanel: ref<SpotifyPanel>;

// Keeps the column alive while it slides away.
@addField(VehicleRadioPopupGameController)
private let nsrClosing: ref<SpotifyPanel>;

@addField(VehicleRadioPopupGameController)
private let nsrLogo: ref<inkCanvas>;

@addField(VehicleRadioPopupGameController)
private let nsrLibrary: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrResults: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrTracks: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrIncoming: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrLibraryIndex: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrResultsIndex: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrFromResults: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrQuery: String;

@addField(VehicleRadioPopupGameController)
private let nsrPlaylistId: String;

@addField(VehicleRadioPopupGameController)
private let nsrAppending: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrStations: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrStationsIndex: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrListPending: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrLastNavTime: Float;

@addField(VehicleRadioPopupGameController)
private let nsrSwallowRelease: Bool;

// Request bookkeeping. A sequence of 0 means "nothing outstanding".
@addField(VehicleRadioPopupGameController)
private let nsrAssignedSeq: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrListSeq: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrNowSeq: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrAckSeq: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrTicks: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrTicking: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrLastPlayTime: Float;

// ------------------------------------------------- popup: link to the CET part

// Observed by the CET script, which writes the request and calls NsrAssign.
@addMethod(VehicleRadioPopupGameController)
public func NsrRequest(command: String, a: String, b: String) -> Void {}

// Observed by the CET script, which delivers waiting answers through the methods below.
@addMethod(VehicleRadioPopupGameController)
public func NsrPoll() -> Void {}

@addMethod(VehicleRadioPopupGameController)
public func NsrAssign(seq: Int32) -> Void {
  this.nsrAssignedSeq = seq;
}

@addMethod(VehicleRadioPopupGameController)
public func NsrAck(seq: Int32) -> Void {
  this.nsrAckSeq = seq;
}

@addMethod(VehicleRadioPopupGameController)
public func NsrListBegin(seq: Int32) -> Void {
  ArrayClear(this.nsrIncoming);
}

@addMethod(VehicleRadioPopupGameController)
public func NsrListRow(kind: Int32, id: String, title: String, subtitle: String, extra: String, position: Int32) -> Void {
  ArrayPush(this.nsrIncoming, SpotifyRowData.Create(kind, id, title, subtitle, extra, position));
}

@addMethod(VehicleRadioPopupGameController)
public func NsrListEnd(seq: Int32, error: String) -> Void {
  if seq != this.nsrListSeq || seq == 0 {
    return;
  }
  this.nsrListSeq = 0;
  if NotEquals(error, "") {
    this.NsrListFailed(error);
    return;
  }
  let select: Int32 = 0;
  let rows: array<ref<IScriptable>>;
  let i: Int32 = 0;
  if this.nsrAppending {
    // Everything except the trailing "load more" row, then the new page.
    while i < ArraySize(this.nsrTracks) - 1 {
      ArrayPush(rows, this.nsrTracks[i]);
      i += 1;
    }
    select = ArraySize(rows);
    i = 0;
  }
  while i < ArraySize(this.nsrIncoming) {
    ArrayPush(rows, this.nsrIncoming[i]);
    i += 1;
  }
  this.nsrAppending = false;
  if this.nsrLevel == 1 {
    this.nsrLibrary = rows;
  }
  if this.nsrLevel == 2 {
    this.nsrTracks = rows;
  }
  if this.nsrLevel == 3 {
    this.nsrResults = rows;
  }
  this.NsrShowRows(rows, select);
}

@addMethod(VehicleRadioPopupGameController)
public func NsrNow(seq: Int32, error: String) -> Void {
  if seq != this.nsrNowSeq || seq == 0 {
    return;
  }
  this.nsrNowSeq = 0;
  if NotEquals(error, "") {
    this.NsrNowFailed(error);
  } else {
    this.NsrSetStatus("NEURAL LINK // ONLINE", false);
  }
}

// ------------------------------------------------------ popup: request handling

@addMethod(VehicleRadioPopupGameController)
private final func NsrSend(command: String, a: String, b: String) -> Int32 {
  this.nsrAssignedSeq = 0;
  this.NsrRequest(command, a, b);
  FTLog("[Audiopsychosis] request " + command + " -> " + IntToString(this.nsrAssignedSeq));
  if this.nsrAssignedSeq > 0 {
    this.nsrTicks = 0;
    this.NsrScheduleTick();
  }
  return this.nsrAssignedSeq;
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrScheduleTick() -> Void {
  if this.nsrTicking || !IsDefined(this.m_player) {
    return;
  }
  this.nsrTicking = true;
  let tick: ref<SpotifyRadioTick> = new SpotifyRadioTick();
  tick.popup = this;
  GameInstance.GetDelaySystem(this.m_player.GetGame()).DelayCallback(tick, 0.1, false);
}

@addMethod(VehicleRadioPopupGameController)
public final func NsrTick() -> Void {
  this.nsrTicking = false;
  if this.nsrListSeq == 0 && this.nsrNowSeq == 0 {
    return;
  }
  this.nsrTicks += 1;
  // Let the current list finish drawing before swapping it again.
  if !this.nsrListPending || this.NsrSecondsSinceNav() >= 1.0 {
    this.NsrPoll();
    this.NsrCheckTimeout(this.nsrListSeq, true);
    this.NsrCheckTimeout(this.nsrNowSeq, false);
  }
  if this.nsrListSeq > 0 || this.nsrNowSeq > 0 {
    this.NsrScheduleTick();
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrCheckTimeout(seq: Int32, isList: Bool) -> Void {
  let message: String = "";
  if seq == 0 {
    return;
  }
  if this.nsrAckSeq < seq && this.nsrTicks > 25 {
    message = "Implant offline - restart the game";
  }
  if this.nsrTicks > 300 {
    message = "No response from the Net";
  }
  if Equals(message, "") {
    return;
  }
  if isList {
    this.nsrListSeq = 0;
    this.NsrListFailed(message);
  } else {
    this.nsrNowSeq = 0;
    this.NsrNowFailed(message);
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrListFailed(message: String) -> Void {
  FTLog("[Audiopsychosis] list failed: " + message);
  this.NsrSetStatus("NEURAL LINK // ERROR", true);
  if this.nsrAppending {
    // Keep the songs already loaded; the last row can be tried again.
    this.nsrAppending = false;
    this.NsrSetLastRowTitle("Load more songs - " + message);
    return;
  }
  this.NsrShowMessage(message);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrNowFailed(message: String) -> Void {
  FTLog("[Audiopsychosis] playback failed: " + message);
  this.m_player.NsrFail(message);
  this.NsrSetStatus("NEURAL LINK // ERROR", true);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrAskList(command: String, a: String, b: String) -> Void {
  this.nsrListSeq = this.NsrSend(command, a, b);
  if this.nsrListSeq == 0 {
    this.NsrListFailed("Implant not installed correctly");
  }
}

// ---------------------------------------------------------------- popup: view

@addMethod(VehicleRadioPopupGameController)
private final func NsrTime() -> Float {
  return EngineTime.ToFloat(GameInstance.GetEngineTime(this.m_player.GetGame()));
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrSecondsSinceNav() -> Float {
  if this.nsrLastNavTime <= 0.0 {
    return 1000.0;
  }
  return this.NsrTime() - this.nsrLastNavTime;
}

// Swaps the list content through the popup's own startup path, so selection,
// scrolling and animation are the vanilla ones.
@addMethod(VehicleRadioPopupGameController)
private final func NsrShowRows(rows: array<ref<IScriptable>>, select: Int32) -> Void {
  if !IsDefined(this.m_dataSource) || !IsDefined(this.m_player) {
    return;
  }
  this.NsrMarkRows(rows);
  this.nsrListPending = true;
  this.nsrLastNavTime = this.NsrTime();
  this.m_startupIndex = Cast<Uint32>(Max(select, 0));
  this.m_firstInit = true;
  this.m_dataSource.Reset(rows);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrSelectedIndex() -> Int32 {
  return Cast<Int32>(this.m_listController.GetSelectedIndex());
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrShowMessage(text: String) -> Void {
  let rows: array<ref<IScriptable>>;
  ArrayPush(rows, SpotifyRowData.Create(4, "", text, "", "", 0));
  this.NsrShowRows(rows, 0);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrSetStatus(text: String, bad: Bool) -> Void {
  if IsDefined(this.nsrPanel) {
    this.nsrPanel.SetStatus(text, bad);
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrSound() -> Void {
  this.PlaySound(n"Holocall", n"Navigation");
}

@addMethod(VehicleRadioPopupGameController)
public final func NsrMarkRows(rows: array<ref<IScriptable>>) -> Void {
  let song: ref<SpotifySong> = this.m_player.NsrGetSong();
  let playing: Bool = this.m_player.NsrIsActive() && !this.m_player.NsrIsPaused();
  let i: Int32 = 0;
  while i < ArraySize(rows) {
    let row: ref<SpotifyRowData> = rows[i] as SpotifyRowData;
    if IsDefined(row) {
      row.isPlaying = playing && (row.kind == 0 || row.kind == 2 && IsDefined(song) && Equals(row.id, song.uri));
    }
    i += 1;
  }
}

// The "playing" marker on every row, using the event vanilla rows already listen to.
@addMethod(VehicleRadioPopupGameController)
public final func NsrRefreshStations() -> Void {
  if !IsDefined(this.m_dataSource) {
    return;
  }
  if this.m_player.NsrIsActive() {
    this.m_currentRadioId = -1;
  }
  this.NsrMarkRows(this.m_dataSource.GetArray());
  let evt: ref<RadioStationChangedEvent> = new RadioStationChangedEvent();
  evt.m_radioIndex = this.m_currentRadioId;
  this.QueueEvent(evt);
  this.SetTrackName(this.GetRadioReceiverTrackName());
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrSetLastRowTitle(title: String) -> Void {
  let count: Int32 = ArraySize(this.nsrTracks);
  if count == 0 {
    return;
  }
  let row: ref<SpotifyRowData> = this.nsrTracks[count - 1] as SpotifyRowData;
  if IsDefined(row) && row.kind == 3 && IsDefined(this.nsrPanel) {
    row.title = title;
    this.NsrRefreshStations();
  }
}

// The emblem, drawn the first time it is needed, in the station logo's frame.
@addMethod(VehicleRadioPopupGameController)
private final func NsrGetLogo() -> ref<inkCanvas> {
  let screen: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(this.nsrLogo) && IsDefined(screen) {
    this.nsrLogo = new inkCanvas();
    this.nsrLogo.SetName(n"audiopsychosis_logo");
    this.nsrLogo.SetAnchor(inkEAnchor.TopLeft);
    this.nsrLogo.SetSize(200.0, 200.0); // as wide as the stations' own icons
    this.nsrLogo.SetVisible(false);
    this.nsrLogo.Reparent(screen);
    SpotifyLogo.Draw(this.nsrLogo);
  }
  return this.nsrLogo;
}

// What the frame shows: the game's station logo, our emblem, or the shard of the song.
@addMethod(VehicleRadioPopupGameController)
public final func NsrShowIcon() -> Void {
  let ours: Bool = IsDefined(this.nsrPanel);
  if !ours && IsDefined(this.m_selectedItem) {
    ours = IsDefined(this.m_selectedItem.GetStationData() as SpotifyRowData);
  }
  let emblem: Bool = ours && !(IsDefined(this.nsrPanel) && this.nsrPanel.HasShard());
  let icon: wref<inkWidget> = inkWidgetRef.Get(this.m_icon);
  if IsDefined(icon) {
    icon.SetAffectsLayoutWhenHidden(true); // its frame keeps its size
    icon.SetVisible(!ours);
  }
  if emblem {
    let middle: Vector2 = SpotifyPanel.IconCenter(this.GetRootCompoundWidget(), icon);
    this.NsrGetLogo().SetMargin(Cast<Float>(RoundF(middle.X)) - 100.0, Cast<Float>(RoundF(middle.Y)) - 100.0, 0.0, 0.0);
  }
  if IsDefined(this.nsrLogo) {
    this.nsrLogo.SetVisible(emblem);
  }
}

@wrapMethod(VehicleRadioPopupGameController)
protected func Select(previous: ref<inkVirtualCompoundItemController>, next: ref<inkVirtualCompoundItemController>) -> Void {
  wrappedMethod(previous, next);
  this.NsrShowIcon();
}

// --------------------------------------------------------------- popup: actions

@addMethod(VehicleRadioPopupGameController)
private final func NsrOpenPanel() -> Void {
  if IsDefined(this.nsrClosing) {
    this.nsrClosing.Finish();
    this.nsrClosing = null;
  }
  this.nsrStations = this.m_dataSource.GetArray();
  this.nsrStationsIndex = this.NsrSelectedIndex();
  this.nsrPanel = SpotifyPanel.Open(this, this.m_player, inkWidgetRef.Get(this.m_icon), inkWidgetRef.Get(this.m_content), inkWidgetRef.Get(this.m_trackName), this.NsrGetLogo(), IsDefined(this.m_selectedItem) ? this.m_selectedItem.NsrGetLabel() : null, !this.m_player.NsrWasDescribed());
  if !IsDefined(this.nsrPanel) {
    return;
  }
  this.nsrLevel = 1;
  this.NsrShowIcon();
  this.NsrSetStatus("NEURAL LINK // ONLINE", false);
  this.nsrPanel.SetHeading("LIBRARY");
  this.NsrShowMessage("Syncing implant...");
  this.NsrAskList("playlists", "", "");
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrGoBack() -> Void {
  // Answers still on their way for the level being left are ignored.
  this.nsrListSeq = 0;
  this.nsrAppending = false;
  this.NsrSound();
  if this.nsrLevel == 2 && this.nsrFromResults {
    this.nsrLevel = 3;
    this.nsrPlaylistId = "search";
    this.nsrPanel.SetHeading("SEARCH // " + this.nsrQuery);
    this.NsrShowRows(this.nsrResults, this.nsrResultsIndex);
    return;
  }
  if this.nsrLevel >= 2 {
    this.nsrLevel = 1;
    this.nsrFromResults = false;
    this.nsrPanel.SetHeading("LIBRARY");
    if ArraySize(this.nsrLibrary) == 0 {
      this.NsrShowMessage("Syncing implant...");
      this.NsrAskList("playlists", "", "");
    } else {
      this.NsrShowRows(this.nsrLibrary, this.nsrLibraryIndex);
    }
    return;
  }
  this.nsrLevel = 0;
  this.nsrPanel.Close();
  this.nsrClosing = this.nsrPanel;
  this.nsrPanel = null;
  this.NsrShowRows(this.nsrStations, this.nsrStationsIndex);
}

@addMethod(VehicleRadioPopupGameController)
public final func NsrSearch(query: String) -> Void {
  if this.nsrLevel == 1 {
    this.nsrLibraryIndex = this.NsrSelectedIndex();
  }
  this.nsrLevel = 3;
  this.nsrAppending = false;
  this.nsrFromResults = false;
  this.nsrQuery = query;
  this.nsrPlaylistId = "search";
  this.nsrPanel.SetHeading("SEARCH // " + query);
  this.NsrShowMessage("Scanning the Net...");
  this.NsrAskList("search", query, "");
}

@addMethod(VehicleRadioPopupGameController)
public final func NsrTransport(command: String) -> Void {
  if !this.m_player.NsrIsActive() {
    return;
  }
  this.NsrSound();
  if Equals(command, "pause") {
    this.m_player.NsrTogglePause();
  } else {
    this.m_player.NsrResume();
    this.m_player.NsrCommand(command);
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrActivateRow(row: ref<SpotifyRowData>) -> Void {
  switch row.kind {
    case 0:
      this.NsrOpenPanel();
      break;
    case 1:
      if this.nsrLevel == 3 {
        this.nsrResultsIndex = this.NsrSelectedIndex();
        this.nsrFromResults = true;
      } else {
        this.nsrLibraryIndex = this.NsrSelectedIndex();
        this.nsrFromResults = false;
      }
      this.nsrPlaylistId = row.id;
      this.nsrLevel = 2;
      this.nsrPanel.SetHeading(row.title);
      this.NsrShowMessage("Decrypting tracks...");
      this.NsrAskList("tracks", row.id, "0");
      break;
    case 2:
      this.NsrPlay("play", this.nsrPlaylistId, row.id, row.title, row.subtitle);
      break;
    case 3:
      if this.nsrListSeq == 0 {
        this.nsrAppending = true;
        this.NsrSetLastRowTitle("Decrypting tracks...");
        this.NsrAskList("tracks", this.nsrPlaylistId, row.id);
      }
      break;
    case 5:
      this.NsrPlay("playall", row.id, "", row.title, "");
      break;
    case 6:
      this.nsrPanel.StartTyping();
      break;
    default:
      break;
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrPlay(command: String, playlistId: String, uri: String, title: String, artist: String) -> Void {
  let now: Float = this.NsrTime();
  if now - this.nsrLastPlayTime < 0.25 {
    return;
  }
  this.nsrLastPlayTime = now;
  let song: ref<SpotifySong> = this.m_player.NsrGetSong();
  // Picking the song that is already on pauses or resumes it.
  if Equals(command, "play") && this.m_player.NsrIsActive() && IsDefined(song) && Equals(uri, song.uri) {
    this.m_player.NsrTogglePause();
    return;
  }
  // Also turns the game's own station off, like picking "no station".
  this.m_player.NsrStart();
  this.m_currentRadioId = -1;
  this.m_player.NsrExpect(uri, title, artist);
  this.NsrSetStatus("NEURAL LINK // TUNING", false);
  this.nsrNowSeq = this.NsrSend(command, playlistId, uri);
  if this.nsrNowSeq == 0 {
    this.NsrNowFailed("Implant not installed correctly");
  }
}

// ------------------------------------------------------ popup: vanilla functions

// Like the game does for its own stations: open with the one that is playing selected.
@wrapMethod(VehicleRadioPopupGameController)
protected func SetupData() -> Void {
  wrappedMethod();
  if IsDefined(this.m_player) && this.m_player.NsrIsActive() && this.m_dataSource.GetArraySize() > 1u {
    this.m_startupIndex = 1u;
    this.m_currentRadioId = -1;
  }
}

@wrapMethod(VehicleRadioPopupGameController)
protected func VirtualListReady() -> Void {
  this.nsrListPending = false;
  wrappedMethod();
  if this.m_player.NsrIsActive() {
    this.NsrRefreshStations();
  }
}

// While Spotify is the radio, the song line above the station list shows its song.
@wrapMethod(VehicleRadioPopupGameController)
private final func SetTrackName(track: CName) -> Void {
  wrappedMethod(track);
  if IsDefined(this.m_player) && this.m_player.NsrIsActive() {
    let song: ref<SpotifySong> = this.m_player.NsrGetSong();
    if IsDefined(song) && NotEquals(song.label, "") {
      inkTextRef.SetText(this.m_trackName, song.label);
      inkWidgetRef.SetVisible(this.m_trackName, true);
    }
  }
}

@wrapMethod(VehicleRadioPopupGameController)
protected func Activate() -> Void {
  // Ignore input while a new list is being drawn, and the second half of a key press
  // that arrives as two actions.
  if this.nsrListPending && this.NsrSecondsSinceNav() < 1.0 || this.NsrSecondsSinceNav() < 0.1 {
    return;
  }
  let data: ref<RadioListItemData>;
  if IsDefined(this.m_selectedItem) {
    data = this.m_selectedItem.GetStationData();
  }
  let row: ref<SpotifyRowData> = data as SpotifyRowData;
  if IsDefined(row) {
    this.nsrSwallowRelease = true;
    this.NsrActivateRow(row);
    return;
  }
  // A game station (or "no station") was picked: Spotify goes quiet.
  let wasSpotify: Bool = IsDefined(data) && this.m_player.NsrIsActive();
  if wasSpotify {
    this.m_player.NsrStop();
    this.nsrNowSeq = 0;
  }
  wrappedMethod();
  if IsDefined(data) && IsDefined(data.m_record) {
    // Keeps the "now playing" marker right after returning from Spotify.
    this.m_currentRadioId = data.m_record.Index();
  }
  if wasSpotify {
    this.NsrRefreshStations();
  }
}

@wrapMethod(VehicleRadioPopupGameController)
protected func OnClose() -> Void {
  if IsDefined(this.nsrPanel) {
    this.nsrPanel.Shut();
  }
  wrappedMethod();
}

@wrapMethod(VehicleRadioPopupGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let actionName: CName = ListenerAction.GetName(action);
  let actionType: gameinputActionType = ListenerAction.GetType(action);
  let pressed: Bool = Equals(actionType, gameinputActionType.BUTTON_PRESSED);

  // Vanilla activates on both press and release of "proceed". Without this,
  // opening a list would immediately pick its first row.
  if Equals(actionName, n"proceed") {
    if pressed {
      this.nsrSwallowRelease = false;
    }
    if Equals(actionType, gameinputActionType.BUTTON_RELEASED) && this.nsrSwallowRelease {
      this.nsrSwallowRelease = false;
      return false;
    }
  }
  let back: Bool = Equals(actionName, n"cancel") || Equals(actionName, n"OpenPauseMenu");
  if IsDefined(this.nsrPanel) && this.nsrPanel.IsTyping() {
    // Every key belongs to the search field.
    if pressed && Equals(actionName, n"OpenPauseMenu") {
      ListenerActionConsumer.DontSendReleaseEvent(consumer);
    }
    return false;
  }
  // Inside Spotify, cancel goes up one level instead of closing the popup.
  if pressed && back {
    let justNavigated: Bool = this.NsrSecondsSinceNav() < 0.1;
    if IsDefined(this.nsrPanel) || justNavigated {
      if Equals(actionName, n"OpenPauseMenu") {
        ListenerActionConsumer.DontSendReleaseEvent(consumer);
      }
      if !justNavigated {
        this.NsrGoBack();
      }
      return false;
    }
  }
  return wrappedMethod(action, consumer);
}

// Native Spotify Radio 0.4 - menu
// Adds a "Spotify" row and submenus to the game's own radio popup.
// Only @wrapMethod / @addField / @addMethod are used. Nothing is written to save games.
module NativeSpotifyRadio

// -------------------------------------------------------------- station list

// The popup is the only vanilla caller of this function.
@wrapMethod(VehiclesManagerDataHelper)
public final static func GetRadioStations(player: ref<GameObject>) -> array<ref<IScriptable>> {
  let source: array<ref<IScriptable>> = wrappedMethod(player);
  let rows: array<ref<IScriptable>>;
  let row: ref<SpotifyRowData> = SpotifyRowData.Create(0, "", "Spotify", "");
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
    inkTextRef.SetText(this.m_label, row.GetLabel());
    inkWidgetRef.SetVisible(this.m_equilizerIcon, row.isPlaying);
    inkWidgetRef.SetVisible(this.m_codeTLicon, !row.isPlaying);
  }
}

// ------------------------------------------------------------- popup: fields

// 0 = station list, 1 = playlists, 2 = songs
@addField(VehicleRadioPopupGameController)
private let nsrLevel: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrStations: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrPlaylists: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrTracks: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrIncoming: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrStationsIndex: Uint32;

@addField(VehicleRadioPopupGameController)
private let nsrPlaylistsIndex: Uint32;

@addField(VehicleRadioPopupGameController)
private let nsrPlaylistId: String;

@addField(VehicleRadioPopupGameController)
private let nsrAppending: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrNowUri: String;

@addField(VehicleRadioPopupGameController)
private let nsrNowText: String;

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
private let nsrNowSilent: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrAckSeq: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrTicks: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrTicking: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrAskedNow: Bool;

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
public func NsrListRow(kind: Int32, id: String, title: String, subtitle: String) -> Void {
  ArrayPush(this.nsrIncoming, SpotifyRowData.Create(kind, id, title, subtitle));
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
  let select: Uint32 = 0u;
  let rows: array<ref<IScriptable>>;
  let i: Int32 = 0;
  if this.nsrAppending {
    // Everything except the trailing "load more" row, then the new page.
    while i < ArraySize(this.nsrTracks) - 1 {
      ArrayPush(rows, this.nsrTracks[i]);
      i += 1;
    }
    select = Cast<Uint32>(ArraySize(rows));
    i = 0;
  }
  while i < ArraySize(this.nsrIncoming) {
    ArrayPush(rows, this.nsrIncoming[i]);
    i += 1;
  }
  this.nsrAppending = false;
  if ArraySize(rows) == 0 {
    ArrayPush(rows, SpotifyRowData.Create(4, "", "Nothing here yet", ""));
  }
  if Cast<Int32>(select) >= ArraySize(rows) {
    select = Cast<Uint32>(ArraySize(rows) - 1);
  }
  if this.nsrLevel == 1 {
    this.nsrPlaylists = rows;
  } else {
    this.nsrTracks = rows;
  }
  this.NsrMarkPlaying(rows);
  this.NsrShowRows(rows, select);
}

@addMethod(VehicleRadioPopupGameController)
public func NsrNow(seq: Int32, uri: String, title: String, artist: String, playing: Bool, error: String) -> Void {
  if seq != this.nsrNowSeq || seq == 0 {
    return;
  }
  this.nsrNowSeq = 0;
  if NotEquals(error, "") {
    this.NsrNowFailed(error);
    return;
  }
  if playing {
    this.nsrNowUri = uri;
    this.nsrNowText = title;
    if NotEquals(artist, "") {
      this.nsrNowText = title + " - " + artist;
    }
    this.NsrShowText(this.nsrNowText);
  } else {
    this.nsrNowUri = "";
    this.nsrNowText = "";
  }
  this.NsrRefreshMarkers();
}

// ------------------------------------------------------ popup: request handling

@addMethod(VehicleRadioPopupGameController)
private final func NsrSend(command: String, a: String, b: String) -> Int32 {
  this.nsrAssignedSeq = 0;
  this.NsrRequest(command, a, b);
  FTLog("[NativeSpotifyRadio] request " + command + " -> " + IntToString(this.nsrAssignedSeq));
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
    message = "Spotify helper is not running";
  }
  if this.nsrTicks > 300 {
    message = "Spotify took too long to answer";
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
  FTLog("[NativeSpotifyRadio] list failed: " + message);
  if this.nsrAppending {
    // Keep the songs already loaded; just report it at the top.
    this.nsrAppending = false;
    this.NsrSetLastRowTitle("Load more songs");
    this.NsrShowText(message);
    return;
  }
  let rows: array<ref<IScriptable>>;
  ArrayPush(rows, SpotifyRowData.Create(4, "", message, ""));
  this.NsrShowRows(rows, 0u);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrNowFailed(message: String) -> Void {
  FTLog("[NativeSpotifyRadio] playback failed: " + message);
  if this.nsrNowSilent {
    return;
  }
  this.m_player.NsrStop();
  this.nsrNowUri = "";
  this.nsrNowText = "";
  this.NsrShowText(message);
  this.NsrRefreshMarkers();
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrAskList(command: String, a: String, b: String) -> Void {
  this.nsrListSeq = this.NsrSend(command, a, b);
  if this.nsrListSeq == 0 {
    this.NsrListFailed("Spotify script is not loaded");
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrAskNow(command: String, a: String, b: String, silent: Bool) -> Void {
  this.nsrNowSilent = silent;
  this.nsrNowSeq = this.NsrSend(command, a, b);
  if this.nsrNowSeq == 0 {
    this.NsrNowFailed("Spotify script is not loaded");
  }
}

// ---------------------------------------------------------------- popup: view

@addMethod(VehicleRadioPopupGameController)
private final func NsrSecondsSinceNav() -> Float {
  if this.nsrLastNavTime <= 0.0 {
    return 1000.0;
  }
  return EngineTime.ToFloat(GameInstance.GetEngineTime(this.m_player.GetGame())) - this.nsrLastNavTime;
}

// Swaps the list content through the popup's own startup path, so selection,
// scrolling and animation are the vanilla ones.
@addMethod(VehicleRadioPopupGameController)
private final func NsrShowRows(rows: array<ref<IScriptable>>, selectIndex: Uint32) -> Void {
  if !IsDefined(this.m_dataSource) || !IsDefined(this.m_player) {
    return;
  }
  this.nsrListPending = true;
  this.nsrLastNavTime = EngineTime.ToFloat(GameInstance.GetEngineTime(this.m_player.GetGame()));
  this.m_startupIndex = selectIndex;
  this.m_firstInit = true;
  this.m_dataSource.Reset(rows);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrShowLoading() -> Void {
  let rows: array<ref<IScriptable>>;
  ArrayPush(rows, SpotifyRowData.Create(4, "", "Loading...", ""));
  this.NsrShowRows(rows, 0u);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrShowText(text: String) -> Void {
  inkTextRef.SetText(this.m_trackName, text);
  inkWidgetRef.SetVisible(this.m_trackName, true);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrMarkPlaying(rows: array<ref<IScriptable>>) -> Void {
  let i: Int32 = 0;
  while i < ArraySize(rows) {
    let row: ref<SpotifyRowData> = rows[i] as SpotifyRowData;
    if IsDefined(row) {
      row.isPlaying = row.kind == 2 && NotEquals(this.nsrNowUri, "") && Equals(row.id, this.nsrNowUri);
      if row.kind == 0 {
        row.isPlaying = NotEquals(this.nsrNowText, "");
      }
      if !IsDefined(this.m_player) || this.m_player.NsrIsPaused() {
        row.isPlaying = false;
      }
    }
    i += 1;
  }
}

// Updates the "playing" marker on every row, using the event vanilla rows already listen to.
@addMethod(VehicleRadioPopupGameController)
private final func NsrRefreshMarkers() -> Void {
  if !IsDefined(this.m_dataSource) {
    return;
  }
  this.NsrMarkPlaying(this.m_dataSource.GetArray());
  this.NsrMarkPlaying(this.nsrStations);
  let evt: ref<RadioStationChangedEvent> = new RadioStationChangedEvent();
  evt.m_radioIndex = this.m_currentRadioId;
  this.QueueEvent(evt);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrSetLastRowTitle(title: String) -> Void {
  let count: Int32 = ArraySize(this.nsrTracks);
  if count == 0 {
    return;
  }
  let row: ref<SpotifyRowData> = this.nsrTracks[count - 1] as SpotifyRowData;
  if IsDefined(row) && row.kind == 3 {
    row.title = title;
  }
  this.NsrRefreshMarkers();
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrGoBack() -> Void {
  // Answers still on their way for the level being left are ignored.
  this.nsrListSeq = 0;
  this.nsrAppending = false;
  if this.nsrLevel == 2 {
    this.nsrLevel = 1;
    this.NsrShowRows(this.nsrPlaylists, this.nsrPlaylistsIndex);
  } else {
    this.nsrLevel = 0;
    this.NsrMarkPlaying(this.nsrStations);
    this.NsrShowRows(this.nsrStations, this.nsrStationsIndex);
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrActivateRow(row: ref<SpotifyRowData>) -> Void {
  switch row.kind {
    case 0:
      this.nsrStations = this.m_dataSource.GetArray();
      this.nsrStationsIndex = this.m_listController.GetSelectedIndex();
      this.nsrLevel = 1;
      this.NsrShowLoading();
      this.NsrAskList("playlists", "", "");
      break;
    case 1:
      this.nsrPlaylistsIndex = this.m_listController.GetSelectedIndex();
      this.nsrPlaylistId = row.id;
      this.nsrLevel = 2;
      this.NsrShowLoading();
      this.NsrAskList("tracks", row.id, "0");
      break;
    case 2:
      this.NsrPlay("play", this.nsrPlaylistId, row.id, row.GetLabel());
      break;
    case 3:
      if this.nsrListSeq == 0 {
        this.nsrAppending = true;
        this.NsrSetLastRowTitle("Loading...");
        this.NsrAskList("tracks", this.nsrPlaylistId, row.id);
      }
      break;
    case 5:
      this.NsrPlay("playall", row.id, "", row.title);
      break;
    default:
      break;
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrPlay(command: String, playlistId: String, uri: String, label: String) -> Void {
  let now: Float = EngineTime.ToFloat(GameInstance.GetEngineTime(this.m_player.GetGame()));
  if now - this.nsrLastPlayTime < 0.25 {
    return;
  }
  this.nsrLastPlayTime = now;
  // Picking the song that is already on pauses or resumes it.
  if Equals(command, "play") && this.m_player.NsrIsActive() && Equals(uri, this.nsrNowUri) {
    this.m_player.NsrTogglePause();
    this.NsrRefreshMarkers();
    return;
  }
  // Also turns the game's own station off, like picking "no station".
  this.m_player.NsrStart();
  this.m_currentRadioId = -1;
  this.nsrNowUri = uri;
  this.nsrNowText = label;
  this.NsrShowText(label);
  this.NsrRefreshMarkers();
  this.NsrAskNow(command, playlistId, uri, false);
}

// ------------------------------------------------------ popup: vanilla functions

@wrapMethod(VehicleRadioPopupGameController)
protected func VirtualListReady() -> Void {
  this.nsrListPending = false;
  wrappedMethod();
  // Once per popup: if Spotify is the current radio source, show its song.
  if this.nsrLevel == 0 && !this.nsrAskedNow {
    this.nsrAskedNow = true;
    if this.m_player.NsrIsActive() {
      this.NsrAskNow("now", "", "", true);
    }
  }
}

@wrapMethod(VehicleRadioPopupGameController)
private final func SetTrackName(track: CName) -> Void {
  wrappedMethod(track);
  if NotEquals(this.nsrNowText, "") {
    this.NsrShowText(this.nsrNowText);
  }
}

@wrapMethod(VehicleRadioPopupGameController)
protected func Activate() -> Void {
  // Ignore input while the new list is being drawn (never for more than a second).
  if this.nsrListPending && this.NsrSecondsSinceNav() < 1.0 {
    return;
  }
  // One key press can arrive as two actions.
  if this.NsrSecondsSinceNav() < 0.1 {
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
  if IsDefined(data) && this.m_player.NsrIsActive() {
    this.m_player.NsrStop();
    this.nsrNowSeq = 0;
    this.nsrNowUri = "";
    this.nsrNowText = "";
    this.NsrRefreshMarkers();
  }
  wrappedMethod();
  if IsDefined(data) && IsDefined(data.m_record) {
    // Keeps the "now playing" marker right after returning from a submenu.
    this.m_currentRadioId = data.m_record.Index();
  }
}

@wrapMethod(VehicleRadioPopupGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  let actionName: CName = ListenerAction.GetName(action);
  let actionType: gameinputActionType = ListenerAction.GetType(action);

  // Vanilla activates on both press and release of "proceed". Without this,
  // opening a submenu would immediately click its first row.
  if Equals(actionName, n"proceed") {
    if Equals(actionType, gameinputActionType.BUTTON_PRESSED) {
      this.nsrSwallowRelease = false;
    }
    if Equals(actionType, gameinputActionType.BUTTON_RELEASED) && this.nsrSwallowRelease {
      this.nsrSwallowRelease = false;
      return false;
    }
  }

  // Inside a submenu, cancel goes up one level instead of closing the popup.
  if Equals(actionType, gameinputActionType.BUTTON_PRESSED)
    && (Equals(actionName, n"cancel") || Equals(actionName, n"OpenPauseMenu")) {
    let justNavigated: Bool = this.NsrSecondsSinceNav() < 0.1;
    if this.nsrLevel > 0 || justNavigated {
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

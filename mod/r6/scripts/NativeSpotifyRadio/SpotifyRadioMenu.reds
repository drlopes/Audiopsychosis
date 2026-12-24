// Native Spotify Radio - prototype 0.2
// Adds a "Spotify" row and submenus to the game's own radio popup.
// Only @wrapMethod / @addField / @addMethod are used: vanilla code always still runs
// for vanilla rows. Nothing is written to save games.
module NativeSpotifyRadio

// -------------------------------------------------------------- station list

// Adds the "Spotify" row to the list the popup loads, right below "no station".
// The popup is the only vanilla caller of this function.
@wrapMethod(VehiclesManagerDataHelper)
public final static func GetRadioStations(player: ref<GameObject>) -> array<ref<IScriptable>> {
  let source: array<ref<IScriptable>> = wrappedMethod(player);
  let rows: array<ref<IScriptable>>;
  let row: ref<SpotifyRowData> = SpotifyRowData.Create(0, "Spotify", "", -1);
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
  FTLog("[NativeSpotifyRadio] station list built, rows: " + IntToString(ArraySize(rows)));
  return rows;
}

// ---------------------------------------------------------------- row widget

@wrapMethod(RadioStationListItemController)
protected cb func OnDataChanged(value: Variant) -> Bool {
  let result: Bool = wrappedMethod(value);
  let row: ref<SpotifyRowData> = this.m_stationData as SpotifyRowData;
  if IsDefined(row) {
    inkTextRef.SetText(this.m_label, row.GetLabel());
    if row.kind < 2 {
      FTLog("[NativeSpotifyRadio] row drawn: " + row.title);
    }
  }
  return result;
}

@wrapMethod(RadioStationListItemController)
private final func UpdateEquializer() -> Void {
  wrappedMethod();
  let row: ref<SpotifyRowData> = this.m_stationData as SpotifyRowData;
  if IsDefined(row) {
    inkWidgetRef.SetVisible(this.m_equilizerIcon, row.isPlaying);
    inkWidgetRef.SetVisible(this.m_codeTLicon, !row.isPlaying);
  }
}

// --------------------------------------------------------------------- popup

// 0 = station list, 1 = playlists, 2 = songs
@addField(VehicleRadioPopupGameController)
private let nsrLevel: Int32;

@addField(VehicleRadioPopupGameController)
private let nsrStations: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrPlaylists: array<ref<IScriptable>>;

@addField(VehicleRadioPopupGameController)
private let nsrStationsIndex: Uint32;

@addField(VehicleRadioPopupGameController)
private let nsrPlaylistsIndex: Uint32;

@addField(VehicleRadioPopupGameController)
private let nsrPlaying: ref<SpotifyRowData>;

@addField(VehicleRadioPopupGameController)
private let nsrListPending: Bool;

@addField(VehicleRadioPopupGameController)
private let nsrLastNavTime: Float;

@addField(VehicleRadioPopupGameController)
private let nsrSwallowRelease: Bool;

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
  this.nsrListPending = true;
  this.nsrLastNavTime = EngineTime.ToFloat(GameInstance.GetEngineTime(this.m_player.GetGame()));
  this.m_startupIndex = selectIndex;
  this.m_firstInit = true;
  this.m_dataSource.Reset(rows);
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrGoBack() -> Void {
  if this.nsrLevel == 2 {
    this.nsrLevel = 1;
    this.NsrShowRows(this.nsrPlaylists, this.nsrPlaylistsIndex);
  } else {
    this.nsrLevel = 0;
    this.NsrShowRows(this.nsrStations, this.nsrStationsIndex);
  }
}

@addMethod(VehicleRadioPopupGameController)
private final func NsrActivateRow(row: ref<SpotifyRowData>) -> Void {
  FTLog("[NativeSpotifyRadio] activated: " + row.title);
  if row.kind == 0 {
    this.nsrStations = this.m_dataSource.GetArray();
    this.nsrStationsIndex = this.m_listController.GetSelectedIndex();
    this.nsrPlaylists = SpotifyRadioLibrary.GetPlaylists();
    this.nsrLevel = 1;
    this.NsrShowRows(this.nsrPlaylists, 0u);
    return;
  }
  if row.kind == 1 {
    this.nsrPlaylistsIndex = this.m_listController.GetSelectedIndex();
    this.nsrLevel = 2;
    this.NsrShowRows(this.NsrLoadTracks(row.playlistIndex), 0u);
    return;
  }
  this.NsrFakePlay(row);
}

// Loads a playlist's rows and restores the "playing" marker if its song is among them.
@addMethod(VehicleRadioPopupGameController)
private final func NsrLoadTracks(playlistIndex: Int32) -> array<ref<IScriptable>> {
  let rows: array<ref<IScriptable>> = SpotifyRadioLibrary.GetTracks(playlistIndex);
  let i: Int32 = 0;
  while i < ArraySize(rows) {
    let row: ref<SpotifyRowData> = rows[i] as SpotifyRowData;
    if IsDefined(row) && row.IsSameTrack(this.nsrPlaying) {
      row.isPlaying = true;
      this.nsrPlaying = row;
    }
    i += 1;
  }
  return rows;
}

// Prototype only: shows the row as playing. No sound, no radio change.
@addMethod(VehicleRadioPopupGameController)
private final func NsrFakePlay(row: ref<SpotifyRowData>) -> Void {
  if IsDefined(this.nsrPlaying) {
    this.nsrPlaying.isPlaying = false;
  }
  row.isPlaying = true;
  this.nsrPlaying = row;
  inkTextRef.SetText(this.m_trackName, row.GetLabel());
  inkWidgetRef.SetVisible(this.m_trackName, true);
  let evt: ref<RadioStationChangedEvent> = new RadioStationChangedEvent();
  evt.m_radioIndex = this.m_currentRadioId;
  this.QueueEvent(evt);
}

@wrapMethod(VehicleRadioPopupGameController)
protected func VirtualListReady() -> Void {
  this.nsrListPending = false;
  FTLog("[NativeSpotifyRadio] list ready, level " + IntToString(this.nsrLevel) + ", rows: " + IntToString(Cast<Int32>(this.m_dataSource.GetArraySize())));
  wrappedMethod();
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

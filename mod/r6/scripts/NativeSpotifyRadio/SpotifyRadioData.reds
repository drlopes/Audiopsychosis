// Native Spotify Radio 0.3 - row data
module NativeSpotifyRadio

// Extends the game's own row data, so the game's own row widget can draw it.
public class SpotifyRowData extends RadioListItemData {
  // 0 = "Spotify" entry, 1 = playlist, 2 = song, 3 = load more, 4 = message, 5 = play whole playlist
  public let kind: Int32;
  public let id: String;
  public let title: String;
  public let subtitle: String;
  public let isPlaying: Bool;

  public static func Create(kind: Int32, id: String, title: String, subtitle: String) -> ref<SpotifyRowData> {
    let row: ref<SpotifyRowData> = new SpotifyRowData();
    // A valid vanilla record ("no station") keeps any code that reads m_record safe.
    row.m_record = TweakDBInterface.GetRadioStationRecord(t"RadioStation.NoStation");
    row.kind = kind;
    row.id = id;
    row.title = title;
    row.subtitle = subtitle;
    return row;
  }

  public func GetLabel() -> String {
    if this.kind == 2 && NotEquals(this.subtitle, "") {
      return this.title + " - " + this.subtitle;
    }
    return this.title;
  }
}

// Only runs while the popup is waiting for an answer; stops by itself when the popup is gone.
public class SpotifyRadioTick extends DelayCallback {
  public let popup: wref<VehicleRadioPopupGameController>;

  public func Call() -> Void {
    if IsDefined(this.popup) {
      this.popup.NsrTick();
    }
  }
}

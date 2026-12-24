// Audiopsychosis 0.5 - rows and songs
module Audiopsychosis

// Extends the game's own row data, so the "Spotify" entry can sit in the game's station list.
public class SpotifyRowData extends RadioListItemData {
  // 0 = "Spotify" entry, 1 = playlist, 2 = song, 3 = load more, 4 = message,
  // 5 = play whole playlist, 6 = search, 7 = section title
  public let kind: Int32;
  public let id: String;
  public let title: String;
  public let subtitle: String;
  public let extra: String;
  public let position: Int32;
  public let isPlaying: Bool;

  public static func Create(kind: Int32, id: String, title: String, subtitle: String, extra: String, position: Int32) -> ref<SpotifyRowData> {
    let row: ref<SpotifyRowData> = new SpotifyRowData();
    // A valid vanilla record ("no station") keeps any code that reads m_record safe.
    row.m_record = TweakDBInterface.GetRadioStationRecord(t"RadioStation.NoStation");
    row.kind = kind;
    row.id = id;
    row.title = title;
    row.subtitle = subtitle;
    row.extra = extra;
    row.position = position;
    return row;
  }
}

public class SpotifySong extends IScriptable {
  public let version: Int32;
  public let uri: String;
  public let title: String;
  public let artist: String;
  public let album: String;
  public let label: String; // full "title - artist", for the game's own radio notice
  public let code: String;
  public let duration: Float;
  public let position: Float; // at the moment `measured`
  public let measured: Float;
  public let running: Bool;
  public let glyph: String; // 32 x 32 digits, 0 = empty, otherwise an index into colors
  public let colors: array<HDRColor>;
  public let next: array<String>;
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

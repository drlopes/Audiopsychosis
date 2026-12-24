// Native Spotify Radio - prototype 0.2
// Row and library data. The library below is FAKE placeholder content;
// a later version replaces SpotifyRadioLibrary with real Spotify data.
module NativeSpotifyRadio

// Extends the game's own row data, so the game's own row widget can draw it.
public class SpotifyRowData extends RadioListItemData {
  // 0 = the "Spotify" entry, 1 = playlist, 2 = song
  public let kind: Int32;
  public let title: String;
  public let subtitle: String;
  public let playlistIndex: Int32;
  public let isPlaying: Bool;

  public static func Create(kind: Int32, title: String, subtitle: String, playlistIndex: Int32) -> ref<SpotifyRowData> {
    let row: ref<SpotifyRowData> = new SpotifyRowData();
    // A valid vanilla record ("no station") keeps any code that reads m_record safe.
    row.m_record = TweakDBInterface.GetRadioStationRecord(t"RadioStation.NoStation");
    row.kind = kind;
    row.title = title;
    row.subtitle = subtitle;
    row.playlistIndex = playlistIndex;
    return row;
  }

  public func IsSameTrack(other: ref<SpotifyRowData>) -> Bool {
    return IsDefined(other) && this.kind == other.kind && this.playlistIndex == other.playlistIndex && Equals(this.title, other.title);
  }

  public func GetLabel() -> String {
    if this.kind == 2 {
      return this.title + " - " + this.subtitle;
    }
    return this.title;
  }
}

public abstract class SpotifyRadioLibrary {
  public static func GetPlaylists() -> array<ref<IScriptable>> {
    let rows: array<ref<IScriptable>>;
    ArrayPush(rows, SpotifyRowData.Create(1, "Liked Songs", "", 0));
    ArrayPush(rows, SpotifyRowData.Create(1, "Test: Night Drive", "", 1));
    ArrayPush(rows, SpotifyRowData.Create(1, "Test: Short List", "", 2));
    ArrayPush(rows, SpotifyRowData.Create(1, "Test: Acentuação e Coração", "", 3));
    return rows;
  }

  public static func GetTracks(playlistIndex: Int32) -> array<ref<IScriptable>> {
    let rows: array<ref<IScriptable>>;
    let count: Int32 = 8;
    if playlistIndex == 0 {
      count = 30; // long enough to exercise scrolling
    }
    if playlistIndex == 2 {
      count = 2;
    }
    if playlistIndex == 3 {
      ArrayPush(rows, SpotifyRowData.Create(2, "A Deliberately Very Long Song Title To See How The Row Handles Overflow", "Placeholder Artist", playlistIndex));
    }
    let i: Int32 = 1;
    while i <= count {
      ArrayPush(rows, SpotifyRowData.Create(2, "Test Track " + IntToString(i), "Placeholder Artist", playlistIndex));
      i += 1;
    }
    return rows;
  }
}

// Audiopsychosis 0.9.1 - Spotify as a radio source
// Lives on the player while the game runs. None of these fields are saved.
module Audiopsychosis

@addField(PlayerPuppet)
private let nsrActive: Bool;

@addField(PlayerPuppet)
private let nsrPaused: Bool;

// The vehicle the music comes from, while mounted and (without radio sync) after leaving it.
@addField(PlayerPuppet)
private let nsrVehicle: wref<VehicleObject>;

@addField(PlayerPuppet)
private let nsrMounted: Bool;

@addField(PlayerPuppet)
private let nsrLeftInVehicle: Bool;

@addField(PlayerPuppet)
private let nsrOutOfRange: Bool;

@addField(PlayerPuppet)
private let nsrKnown: Bool;

@addField(PlayerPuppet)
private let nsrSong: ref<SpotifySong>;

@addField(PlayerPuppet)
private let nsrSongDraft: ref<SpotifySong>;

@addField(PlayerPuppet)
private let nsrSongVersion: Int32;

// Observed by the CET script, which passes the command to the companion.
@addMethod(PlayerPuppet)
public func NsrCommand(command: String) -> Void {}

@addMethod(PlayerPuppet)
public final func NsrIsActive() -> Bool {
  return this.nsrActive;
}

@addMethod(PlayerPuppet)
public final func NsrIsPaused() -> Bool {
  return this.nsrPaused;
}

// A new player object appears after loading or fast travel; the CET script hands the state over.
@addMethod(PlayerPuppet)
public final func NsrIsKnown() -> Bool {
  return this.nsrKnown;
}

@addMethod(PlayerPuppet)
public final func NsrRestore(active: Bool, paused: Bool) -> Void {
  this.nsrKnown = true;
  this.nsrActive = active;
  this.nsrPaused = paused;
}

@addMethod(PlayerPuppet)
public final func NsrStart() -> Void {
  this.nsrKnown = true;
  this.nsrActive = true;
  this.nsrPaused = false;
  this.nsrLeftInVehicle = false;
  this.nsrOutOfRange = false;
  this.nsrVehicle = this.NsrGetRadioVehicle();
  this.nsrMounted = IsDefined(this.nsrVehicle);
  this.NsrSilenceGameRadio();
}

@addMethod(PlayerPuppet)
public final func NsrStop() -> Void {
  this.nsrActive = false;
  this.nsrPaused = false;
  this.nsrLeftInVehicle = false;
}

@addMethod(PlayerPuppet)
public final func NsrTogglePause() -> Void {
  if IsDefined(this.nsrSong) {
    this.nsrSong.position = this.NsrGetSongPosition();
    this.nsrSong.measured = this.NsrTime();
    this.nsrSong.running = this.nsrPaused;
  }
  this.nsrPaused = !this.nsrPaused;
}

@addMethod(PlayerPuppet)
public final func NsrResume() -> Void {
  if this.nsrPaused {
    this.NsrTogglePause();
  }
}

// The menu's structure is logged once per game session.
@addField(PlayerPuppet)
private let nsrDescribed: Bool;

@addMethod(PlayerPuppet)
public final func NsrWasDescribed() -> Bool {
  let before: Bool = this.nsrDescribed;
  this.nsrDescribed = true;
  return before;
}

// ----------------------------------------------------------- the current song

@addMethod(PlayerPuppet)
private final func NsrTime() -> Float {
  return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGame()));
}

@addMethod(PlayerPuppet)
public final func NsrGetSong() -> ref<SpotifySong> {
  return this.nsrSong;
}

@addMethod(PlayerPuppet)
public final func NsrGetSongPosition() -> Float {
  if !IsDefined(this.nsrSong) {
    return 0.0;
  }
  let position: Float = this.nsrSong.position;
  if this.nsrSong.running {
    position += this.NsrTime() - this.nsrSong.measured;
  }
  return ClampF(position, 0.0, this.nsrSong.duration);
}

@addMethod(PlayerPuppet)
private final func NsrSetSong(song: ref<SpotifySong>) -> Void {
  this.nsrSongVersion += 1;
  song.version = this.nsrSongVersion;
  this.nsrSong = song;
}

// Shown between picking a song and Spotify confirming it.
@addMethod(PlayerPuppet)
public final func NsrExpect(uri: String, title: String, artist: String) -> Void {
  let song: ref<SpotifySong> = new SpotifySong();
  song.uri = uri;
  song.title = title;
  song.artist = artist;
  song.album = "Tuning in...";
  song.code = "--------";
  song.label = title + (Equals(artist, "") ? "" : " - " + artist);
  this.NsrSetSong(song);
}

@addMethod(PlayerPuppet)
public final func NsrFail(message: String) -> Void {
  let song: ref<SpotifySong> = new SpotifySong();
  song.title = "SIGNAL LOST";
  song.artist = message;
  song.code = "ERROR";
  song.label = message;
  ArrayPush(song.colors, SpotifyPanel.Red());
  this.NsrSetSong(song);
  this.nsrPaused = true;
}

// Delivered by the CET script whenever Spotify moves to another song.
@addMethod(PlayerPuppet)
public func NsrSongBegin(uri: String, title: String, artist: String, album: String, label: String, code: String) -> Void {
  let song: ref<SpotifySong> = new SpotifySong();
  song.uri = uri;
  song.title = title;
  song.artist = artist;
  song.album = album;
  song.label = label;
  song.code = code;
  this.nsrSongDraft = song;
}

@addMethod(PlayerPuppet)
public func NsrSongColor(r: Float, g: Float, b: Float) -> Void {
  if IsDefined(this.nsrSongDraft) {
    ArrayPush(this.nsrSongDraft.colors, new HDRColor(r, g, b, 1.0));
  }
}

@addMethod(PlayerPuppet)
public func NsrSongNext(text: String) -> Void {
  if IsDefined(this.nsrSongDraft) {
    ArrayPush(this.nsrSongDraft.next, text);
  }
}

@addMethod(PlayerPuppet)
public func NsrSongEnd(glyph: String, duration: Float, position: Float) -> Void {
  let song: ref<SpotifySong> = this.nsrSongDraft;
  if !IsDefined(song) || !this.nsrActive {
    return;
  }
  this.nsrSongDraft = null;
  song.glyph = glyph;
  song.duration = duration;
  song.position = position;
  song.measured = this.NsrTime();
  song.running = !this.nsrPaused;
  let same: Bool = IsDefined(this.nsrSong) && Equals(this.nsrSong.uri, song.uri) && Equals(this.nsrSong.glyph, glyph)
    && ArraySize(this.nsrSong.next) == ArraySize(song.next);
  if same {
    // Only the position changed: keep what is on screen.
    this.nsrSong.next = song.next;
    this.nsrSong.position = position;
    this.nsrSong.measured = song.measured;
    this.nsrSong.running = song.running;
    return;
  }
  this.NsrSetSong(song);
  // The game's own "song changed" notice in vehicles.
  if IsDefined(this.NsrGetRadioVehicle()) {
    GameInstance.GetUISystem(this.GetGame()).QueueEvent(new VehicleRadioSongChanged());
  }
}

// While a search is typed, the letter on the radio key must stay a letter.
@addField(PlayerPuppet)
private let nsrTyping: Bool;

@addMethod(PlayerPuppet)
public final func NsrSetTyping(typing: Bool) -> Void {
  this.nsrTyping = typing;
  this.nsrTypedAt = this.NsrTime();
}

// Includes the moment after, because menus open when their key is let go.
@addMethod(PlayerPuppet)
public final func NsrIsTyping() -> Bool {
  // While typing the panel keeps this fresh; if it ever vanished, the keys come back by themselves.
  return this.nsrTypedAt > 0.0 && this.NsrTime() - this.nsrTypedAt < (this.nsrTyping ? 2.0 : 0.4);
}

@addMethod(PlayerPuppet)
public final func NsrKeepTyping() -> Void {
  this.nsrTypedAt = this.NsrTime();
}

@addField(PlayerPuppet)
private let nsrTypedAt: Float;

@addMethod(PlayerPuppet)
public final func NsrOwnsRadioKey() -> Bool {
  return this.nsrActive || this.nsrTyping;
}

// The radio key: next song when "cycle stations" is on in the game's settings, otherwise pause/resume.
@addMethod(PlayerPuppet)
public final func NsrRadioKey(cycle: Bool) -> Void {
  if this.nsrTyping {
    return;
  }
  if cycle && !this.nsrPaused {
    this.NsrCommand("next");
  } else {
    this.NsrTogglePause();
  }
}

// The metro counts as being on foot, as it does for the game's own pocket radio.
@addMethod(PlayerPuppet)
private final func NsrGetRadioVehicle() -> wref<VehicleObject> {
  let vehicle: wref<VehicleObject>;
  if StatusEffectSystem.ObjectHasStatusEffectWithTag(this, n"MetroRide") {
    return null;
  }
  VehicleComponent.GetVehicle(this.GetGame(), this, vehicle);
  return vehicle;
}

// Same event the game sends for "no station". Only sent where a station is really on.
@addMethod(PlayerPuppet)
private final func NsrSilenceGameRadio() -> Void {
  let evt: ref<VehicleRadioEvent> = new VehicleRadioEvent();
  evt.toggle = false;
  evt.setStation = false;
  evt.station = -1;
  if IsDefined(this.nsrVehicle) && this.nsrVehicle.IsRadioReceiverActive() {
    this.nsrVehicle.QueueEvent(evt);
  }
  if IsDefined(this.m_pocketRadio) && this.m_pocketRadio.IsActive() {
    this.QueueEvent(evt);
  }
}

@addMethod(PlayerPuppet)
private final func NsrGetVolume(name: CName) -> Float {
  let settings: ref<UserSettings> = GameInstance.GetSettingsSystem(this.GetGame());
  if !settings.HasGroup(n"/audio/volume") {
    return 1.0;
  }
  let group: ref<ConfigGroup> = settings.GetGroup(n"/audio/volume");
  if !group.HasVar(name) {
    return 1.0;
  }
  let value: ref<ConfigVarInt> = group.GetVar(name) as ConfigVarInt;
  if !IsDefined(value) {
    return 1.0;
  }
  return ClampF(Cast<Float>(value.GetValue()) / 100.0, 0.0, 1.0);
}

@addMethod(PlayerPuppet)
private final func NsrIsGameSilent() -> Bool {
  let game: GameInstance = this.GetGame();
  let blackboards: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(game);
  if blackboards.Get(GetAllBlackboardDefs().UI_System).GetBool(GetAllBlackboardDefs().UI_System.IsInMenu) {
    return true;
  }
  if blackboards.Get(GetAllBlackboardDefs().PhotoMode).GetBool(GetAllBlackboardDefs().PhotoMode.IsActive) {
    return true;
  }
  return GameInstance.GetTimeSystem(game).IsPausedState();
}

// Called about ten times a second by the CET script.
// Returns "<active> <playing> <left> <right>", loudness in thousandths.
@addMethod(PlayerPuppet)
public final func NsrUpdate() -> String {
  if !this.nsrActive {
    return "0 0 0 0";
  }
  let vehicle: wref<VehicleObject> = this.NsrGetRadioVehicle();
  if IsDefined(vehicle) {
    this.nsrVehicle = vehicle;
    this.nsrMounted = true;
    this.nsrLeftInVehicle = false;
  } else {
    if this.nsrMounted {
      // Just got out, or was thrown out. With the game's "sync to car radio" setting the
      // music follows on the Radioport, without it the music stays with the vehicle.
      this.nsrMounted = false;
      this.nsrLeftInVehicle = !this.m_pocketRadio.GetNsrSync();
      this.nsrOutOfRange = false;
    }
  }
  // Whatever switched a station back on (mounting, crashes, quests): Spotify keeps the radio.
  this.NsrSilenceGameRadio();

  let playing: Bool = !this.nsrPaused && !this.NsrIsGameSilent();
  let left: Float = 1.0;
  let right: Float = 1.0;
  let volume: Float;
  if IsDefined(vehicle) {
    volume = this.NsrGetVolume(n"CarRadioVolume");
  } else {
    if this.nsrLeftInVehicle {
      volume = this.NsrGetVolume(n"CarRadioVolume");
      this.NsrGetVehiclePosition(left, right);
      if this.nsrOutOfRange {
        playing = false;
      }
    } else {
      volume = this.NsrGetVolume(n"RadioportVolume");
      // Calls, clubs, quest scenes: where the game silences the Radioport.
      if this.m_pocketRadio.IsRestricted() {
        playing = false;
      }
    }
  }
  if StatusEffectSystem.ObjectHasStatusEffectWithTag(this, n"PhoneCall") {
    volume *= 0.5;
  }
  volume = PowF(volume * this.NsrGetVolume(n"MasterVolume"), 1.5);
  return "1 " + (playing ? "1 " : "0 ") + IntToString(RoundMath(left * volume * 1000.0)) + " " + IntToString(RoundMath(right * volume * 1000.0));
}

// Loudness and direction of the vehicle's radio for someone standing outside.
@addMethod(PlayerPuppet)
private final func NsrGetVehiclePosition(out left: Float, out right: Float) -> Void {
  left = 0.0;
  right = 0.0;
  if !IsDefined(this.nsrVehicle) {
    this.nsrOutOfRange = true;
    return;
  }
  let here: Vector4 = this.GetWorldPosition();
  let there: Vector4 = this.nsrVehicle.GetWorldPosition();
  let distance: Float = Vector4.Distance(here, there);
  // Paused beyond 45 m, back on under 40 m.
  if distance > 45.0 {
    this.nsrOutOfRange = true;
  }
  if distance < 40.0 {
    this.nsrOutOfRange = false;
  }
  let gain: Float = 0.6 * PowF(3.0 / MaxF(distance, 3.0), 1.2);
  gain *= ClampF((40.0 - distance) / 10.0, 0.0, 1.0);
  let camera: Vector4 = GameInstance.GetCameraSystem(this.GetGame()).GetActiveCameraRight();
  let dx: Float = there.X - here.X;
  let dy: Float = there.Y - here.Y;
  let flat: Float = MaxF(SqrtF(dx * dx + dy * dy), 0.01);
  // -1 = fully left, 1 = fully right. Eases to the middle when standing next to it.
  let side: Float = ClampF((dx * camera.X + dy * camera.Y) / flat, -1.0, 1.0) * ClampF(flat / 3.0, 0.0, 1.0);
  left = gain * SqrtF(1.0 - 0.75 * MaxF(side, 0.0));
  right = gain * SqrtF(1.0 - 0.75 * MaxF(-side, 0.0));
}

// ------------------------------------------------------------- the radio key

@addMethod(PocketRadio)
public final func GetNsrSync() -> Bool {
  return IsDefined(this.m_settings) && this.m_settings.GetSyncToCarRadio();
}

// The player gets this event both on foot and in a vehicle, so the key is handled once, here.
@wrapMethod(PocketRadio)
public final func HandleRadioToggleEvent(evt: ref<RadioToggleEvent>) -> Void {
  if IsDefined(this.m_player) && this.m_player.NsrOwnsRadioKey() {
    this.m_player.NsrRadioKey(this.m_settings.GetCycleButtonPress());
    return;
  }
  wrappedMethod(evt);
}

// "Cycle stations" in a vehicle arrives as this event, without a station.
@wrapMethod(PocketRadio)
public final func HandleVehicleRadioEvent(evt: ref<VehicleRadioEvent>) -> Void {
  if evt.toggle && !evt.setStation && IsDefined(this.m_player) && this.m_player.NsrOwnsRadioKey() {
    this.m_player.NsrRadioKey(true);
    return;
  }
  wrappedMethod(evt);
}

@addMethod(VehicleComponent)
private final func NsrOwnsRadio() -> Bool {
  return IsDefined(this.m_mountedPlayer) && this.m_mountedPlayer.NsrOwnsRadioKey();
}

// The vehicle's half of the same key press: its own radio stays off while Spotify plays.
@wrapMethod(VehicleComponent)
protected cb func OnRadioToggleEvent(evt: ref<RadioToggleEvent>) -> Bool {
  if this.NsrOwnsRadio() {
    return false;
  }
  return wrappedMethod(evt);
}

@wrapMethod(VehicleComponent)
protected cb func OnVehicleRadioEvent(evt: ref<VehicleRadioEvent>) -> Bool {
  if evt.toggle && !evt.setStation && this.NsrOwnsRadio() {
    return false;
  }
  return wrappedMethod(evt);
}

// ----------------------------------------------------- the game's radio notice

@wrapMethod(VehicleSummonWidgetGameController)
private final func TryShowVehicleRadioNotification() -> Bool {
  if !IsDefined(this.m_player) || !this.m_player.NsrIsActive() {
    return wrappedMethod();
  }
  let song: ref<SpotifySong> = this.m_player.NsrGetSong();
  if !IsDefined(this.m_vehicle) || !IsDefined(song) || Equals(song.glyph, "") || this.m_player.NsrIsPaused() {
    return false;
  }
  this.m_rootWidget.SetVisible(true);
  inkWidgetRef.SetVisible(this.m_radioStationName, true);
  inkWidgetRef.SetVisible(this.m_subText, true);
  inkTextRef.SetText(this.m_radioStationName, "Audiopsychosis");
  inkTextRef.SetText(this.m_subText, song.label);
  let options: inkAnimOptions;
  this.PlayAnimation(n"OnSongChanged", options, n"OnTimeOut");
  return true;
}

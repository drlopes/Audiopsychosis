// Audiopsychosis 0.9.1 - the mod's own shortcuts
// With the Mod Settings mod installed they can be changed in the game's settings.
module Audiopsychosis

public class SpotifyKeys extends IScriptable {
  @runtimeProperty("ModSettings.mod", "Audiopsychosis")
  @runtimeProperty("ModSettings.category", "Shortcuts in the radio menu")
  @runtimeProperty("ModSettings.displayName", "Previous song")
  public let audiopsychosisPrevious: EInputKey = EInputKey.IK_Q;

  @runtimeProperty("ModSettings.mod", "Audiopsychosis")
  @runtimeProperty("ModSettings.category", "Shortcuts in the radio menu")
  @runtimeProperty("ModSettings.displayName", "Pause and resume")
  public let audiopsychosisPause: EInputKey = EInputKey.IK_X;

  @runtimeProperty("ModSettings.mod", "Audiopsychosis")
  @runtimeProperty("ModSettings.category", "Shortcuts in the radio menu")
  @runtimeProperty("ModSettings.displayName", "Next song")
  public let audiopsychosisNext: EInputKey = EInputKey.IK_E;

  @runtimeProperty("ModSettings.mod", "Audiopsychosis")
  @runtimeProperty("ModSettings.category", "Shortcuts in the radio menu")
  @runtimeProperty("ModSettings.displayName", "Search")
  public let audiopsychosisSearch: EInputKey = EInputKey.IK_Tab;

  @if(ModuleExists("ModSettingsModule"))
  public func Load() -> Void {
    ModSettings.RegisterListenerToClass(this);
  }

  @if(ModuleExists("ModSettingsModule"))
  public func Release() -> Void {
    ModSettings.UnregisterListenerToClass(this);
  }

  @if(!ModuleExists("ModSettingsModule"))
  public func Load() -> Void {}

  @if(!ModuleExists("ModSettingsModule"))
  public func Release() -> Void {}

  // "Q", "Tab", "Space"...
  public static func Name(key: EInputKey) -> String {
    return StrMid(EnumValueToString("EInputKey", Cast<Int64>(EnumInt(key))), 3);
  }
}

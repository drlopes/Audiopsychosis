// Audiopsychosis 0.9.1 - while a search is typed, keys are letters and nothing else.
// These look at what a key would do, never at which key it is, so any key binding works.
module Audiopsychosis

// Inventory, journal, map, crafting, perks, hub and pause menu, quick save and quick load.
@wrapMethod(gameuiInGameMenuGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if SpotifyTyping.IsOn() {
    return false;
  }
  return wrappedMethod(action, consumer);
}

// Phone
@wrapMethod(NewHudPhoneGameController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if SpotifyTyping.IsOn() {
    return false;
  }
  return wrappedMethod(action, consumer);
}

// Everything V does with a key press. Releases still pass, so nothing stays held down.
@wrapMethod(PlayerPuppet)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if this.NsrIsTyping() && NotEquals(ListenerAction.GetType(action), gameinputActionType.BUTTON_RELEASED) {
    return false;
  }
  return wrappedMethod(action, consumer);
}

// Horn, radio key and the like
@wrapMethod(VehicleComponent)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if IsDefined(this.m_mountedPlayer) && this.m_mountedPlayer.NsrIsTyping() && NotEquals(ListenerAction.GetType(action), gameinputActionType.BUTTON_RELEASED) {
    return false;
  }
  return wrappedMethod(action, consumer);
}

// Auto-drive
@wrapMethod(AutoDriveController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if SpotifyTyping.IsOn() {
    return false;
  }
  return wrappedMethod(action, consumer);
}

// Opening a message or quest from its notification
@wrapMethod(GenericNotificationController)
protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
  if SpotifyTyping.IsOn() {
    return false;
  }
  return wrappedMethod(action, consumer);
}

public abstract class SpotifyTyping {
  public static func IsOn() -> Bool {
    let player: ref<PlayerPuppet> = GetPlayer(GetGameInstance());
    return IsDefined(player) && player.NsrIsTyping();
  }
}

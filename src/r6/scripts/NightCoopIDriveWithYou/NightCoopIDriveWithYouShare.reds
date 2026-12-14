// NightCoop Driver Seat Share: redscript side.
//
// Direct mount into a partner's occupied driver seat. The vanilla driver-door
// prompt is refused while NightCoop sees a body in the seat, so this bypasses
// the interaction action and calls MountingFacility.Mount on the game thread.
//
// IDWY_ForceDriverMountPeer(peer) is direction-neutral: peer 0 is the host's
// seat, a guest peer is that guest's seat. The CET addon calls it only for a
// partner who is at the wheel and whose seat is offered.

@if(ModuleExists("NightCoop"))
private func IDWY_Log(text: String) -> Void {
  NightCoopSdk.Log("eulaliaworks.idrivewithyou", 1, text);
}

@if(ModuleExists("NightCoop"))
public func IDWY_ForceDriverMountPeer(peer: Int32) -> Bool {
  if !NightCoopSdk.InSession() {
    IDWY_Log("[IDWY][reds] force mount refused: not in a session");
    return false;
  }

  let localPeer = NightCoopSdk.LocalPeer();
  if peer == localPeer {
    IDWY_Log("[IDWY][reds] force mount refused: that is our own seat");
    return false;
  }
  if !NightCoopSdk.PeerInOurWorld(peer) {
    IDWY_Log("[IDWY][reds] force mount refused: peer is not in our world");
    return false;
  }

  // The host's own seat uses NightCoop shared state. A guest's seat is offered
  // on the mod channel; the CET addon already checked the offer and the flags.
  if peer == 0 {
    if !Equals(NightCoopSdk.GetState("eulaliaworks.idrivewithyou", "share_driver_seat"), "1") {
      IDWY_Log("[IDWY][reds] force mount refused: host share state is off");
      return false;
    }
  }

  let game = GetGameInstance();
  let player = GetPlayer(game);
  if !IsDefined(player) {
    return false;
  }

  let vehicleID = NightCoopSdk.EntityOfRef(NightCoopSdk.PartnerVehicle(peer));
  if !EntityID.IsDefined(vehicleID) {
    IDWY_Log("[IDWY][reds] force mount refused: peer vehicle is not here");
    return false;
  }
  if NightCoopSdk.EntityIsMine(vehicleID) == 1 {
    IDWY_Log("[IDWY][reds] force mount refused: vehicle is ours, not a partner's");
    return false;
  }

  let vehicle = GameInstance.FindEntityByID(game, vehicleID) as VehicleObject;
  if !IsDefined(vehicle) {
    IDWY_Log("[IDWY][reds] force mount refused: vehicle entity is not here");
    return false;
  }

  let info: MountingInfo;
  info.parentId = vehicle.GetEntityID();
  info.childId = player.GetEntityID();
  info.slotId.id = n"seat_front_left";

  let mountData = new MountEventData();
  mountData.isInstant = true;
  mountData.slotName = n"seat_front_left";
  mountData.mountParentEntityId = vehicle.GetEntityID();
  let options = new MountEventOptions();
  options.alive = true;
  mountData.mountEventOptions = options;

  let request = new MountingRequest();
  request.lowLevelMountingInfo = info;
  request.mountData = mountData;
  request.preservePositionAfterMounting = false;
  GameInstance.GetMountingFacility(game).Mount(request);
  IDWY_Log("[IDWY][reds] forced driver mount requested for peer " + IntToString(peer));
  return true;
}

@if(ModuleExists("NightCoop"))
public func IDWY_ForceDriverMount() -> Bool {
  return IDWY_ForceDriverMountPeer(0);
}

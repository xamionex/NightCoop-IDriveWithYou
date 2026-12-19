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
public func IDWY_ForceDriverMountPeer(peer: Int32) -> Bool {
  if !NightCoopSdk.InSession() {
    return false;
  }

  let localPeer = NightCoopSdk.LocalPeer();
  if peer == localPeer {
    return false;
  }
  if !NightCoopSdk.PeerInOurWorld(peer) {
    return false;
  }

  // The host's own seat uses NightCoop shared state. A guest's seat is offered
  // on the mod channel; the CET addon already checked the offer and the flags.
  if peer == 0 {
    if !Equals(NightCoopSdk.GetState("eulaliaworks.idrivewithyou", "share_driver_seat"), "1") {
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
    return false;
  }
  if NightCoopSdk.EntityIsMine(vehicleID) == 1 {
    return false;
  }

  let vehicle = GameInstance.FindEntityByID(game, vehicleID) as VehicleObject;
  if !IsDefined(vehicle) {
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
  return true;
}

@if(ModuleExists("NightCoop"))
public func IDWY_ForceDriverMount() -> Bool {
  return IDWY_ForceDriverMountPeer(0);
}

open RaidTrigger

let snakingKick = behind =>
  onCast(
    ~id="snaking-kick",
    ~abilityId="B527",
    ~source="Lindwurm",
    ~suppressMs=9_999_000.0,
    ~timing=After(100.0),
    ({event, world}) => Show(behind(world, event.sourceId)),
  )

let esotericFinisher = (
  playerRole: 'world => option<role>,
  callout: (string, calloutOptions) => 'alert,
) => {
  let decide = ({world}) =>
    switch playerRole(world) {
    | None => MissingEvidence
    | Some(Tank) => Show(callout("finisherTankCleaves", {severity: Alert}))
    | Some(Healer) => Show(callout("finisherTankCleaves", {severity: Info}))
    | Some(Dps) => Show(callout("global.avoidTankCleave", {severity: Info}))
    }

  onCast(~id="esoteric-finisher", ~abilityId="B525", ~source="Lindwurm", ~timing=CastEnd, decide)
}

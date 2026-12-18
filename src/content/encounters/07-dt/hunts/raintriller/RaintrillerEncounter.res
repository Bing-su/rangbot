open EncounterDefinition

type state = {safe: Null.t<(string, string, string)>}
type yell = {npcYellId: string}
type ability = {abilityId: string}
type context<'event> = {event: 'event, state: state}

let source = "The Raintriller"
let initialState = () => {safe: Null.null}
let songs = Map.fromArray([
  ("4538", ("in", "out", "behind")),
  ("4539", ("out", "in", "behind")),
  ("453A", ("behind", "in", "out")),
  ("453B", ("in", "behind", "out")),
  ("453C", ("behind", "out", "in")),
  ("453D", ("out", "behind", "in")),
  ("4546", ("out", "behind", "out")),
  ("4581", ("in", "in", "out")),
])

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-raintriller",
  ~zones=Zone("4A4"),
  ~rootActor=HuntCasts.identifyYellOrCaster,
  ~initialState,
  [
    castFrom(source)("drop-of-venom", One("9B4A"), stack()),
    bindYell({
      id: "collect-song",
      eventKind: NpcYell,
      match: {npcNameId: "3482", npcYellId: Many(songs->Map.keys->Array.fromIterator)},
      updateState: ({event}: context<yell>) => {
        safe: songs->Map.get(event.npcYellId)->Null.fromOption,
      },
    }),
    bindAbility({
      id: "short-song",
      eventKind: StartsUsing,
      match: {abilityId: Many(["9B4E", "9B47"]), source},
      postRun: ({event}: context<ability>) => {
        let (key, durationMs) =
          event.abilityId == "9B47" ? ("outThenIn", 11000.0) : ("global.getOut", 7000.0)
        {state: initialState(), alerts: [authoredAlert(key, ~options={durationMs: durationMs})]}
      },
    }),
    bindAbility({
      id: "full-song",
      eventKind: StartsUsing,
      match: {abilityId: One("9B45"), source},
      delayMs: Fixed(500.0),
      postRun: ({state}: context<ability>) =>
        switch state.safe->Null.toOption {
        | None => {
            diagnostic: InsufficientEvidence,
            alerts: [authoredAlert("songUnknown", ~options={durationMs: 14500.0})],
          }
        | Some((first, second, third)) => {
            state: initialState(),
            alerts: [
              authoredAlert(
                "songSequence",
                ~options={
                  durationMs: 14500.0,
                  values: dict{"first": first, "second": second, "third": third},
                },
              ),
            ],
          }
        },
    }),
  ],
)

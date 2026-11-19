import {
  type Direction8,
  type EncounterDefinition,
  bearingRadians,
  beforeCastEnds,
  callout,
  defineEncounter,
  direction8,
  rotate8,
} from "$src/content/api";

const leafman = "Ornamental Leafman";
const center = { x: -300, y: -300 };
const info = { severity: "info" } as const;
const hedgeMazing = { ...info, durationMs: 13200 };

type State = { shrubDirections: Direction8[] };

function largeSafeSpot(directions: readonly Direction8[]): Direction8 | undefined {
  const axis = directions.find((direction) => directions.includes(rotate8(direction, 4)));
  if (axis === undefined) {
    return undefined;
  }
  const third = directions.find(
    (direction) => direction !== axis && direction !== rotate8(axis, 4),
  );
  if (third === undefined || third === rotate8(axis, 2) || third === rotate8(axis, -2)) {
    return undefined;
  }
  // The larger safe sector is the midpoint of the semicircle without the third shrub.
  return third === rotate8(axis, 1) || third === rotate8(axis, 3)
    ? rotate8(axis, -2)
    : rotate8(axis, 2);
}

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-01-10",
  zoneId: "501",
  initialState: (): State => ({ shrubDirections: [] }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "hedge-mazing",
      eventKind: "StartsUsingExtra",
      match: { id: "AF37" },
      postRun: ({ event, state }) => {
        const bearing = bearingRadians(center, event);
        if (bearing === undefined || state.shrubDirections.length >= 3) {
          return {};
        }
        const direction = direction8(bearing);
        if (state.shrubDirections.includes(direction)) {
          return {};
        }
        const shrubDirections = [...state.shrubDirections, direction];
        const next = { ...state, shrubDirections };
        if (shrubDirections.length < 3) {
          return { state: next };
        }
        const safe = largeSafeSpot(shrubDirections);
        const alert =
          safe === undefined
            ? callout("avoidShrubs", hedgeMazing)
            : callout("hedgeSafe", { ...hedgeMazing, values: { safe } });
        return { state: next, alerts: [alert] };
      },
    },
    {
      id: "hedge-cleanup",
      eventKind: "ActionEffect",
      match: { abilityId: "AF36", source: leafman },
      updateState: () => ({ shrubDirections: [] }),
    },
    {
      id: "leafmash",
      eventKind: "StartsUsing",
      match: { abilityId: "AC17", source: leafman },
      delayMs: beforeCastEnds(5000),
      alert: callout("awayFromJumps", info),
    },
  ],
} satisfies EncounterDefinition<State>);

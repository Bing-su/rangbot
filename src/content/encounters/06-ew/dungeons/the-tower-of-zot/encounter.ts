import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

type State = {
  orbCount: number;
  fireOrb: number | null;
  bioOrb: number | null;
};

const initialState = (): State => ({ orbCount: 0, fireOrb: null, bioOrb: null });

function manusyaElement({ state, event }: RuleContext<"StartsUsing", State>) {
  const { fireOrb, bioOrb } = state;
  const durationMs = fireOrb !== null || bioOrb !== null ? 12000 : 3000;
  if (event.abilityId === "6291") {
    const alert =
      bioOrb === null
        ? callout("global.getUnder", { durationMs })
        : callout("fireThenBio", { durationMs, values: { num: bioOrb } });
    return { alerts: [alert] };
  }
  if (event.abilityId === "6294") {
    const alert =
      fireOrb === null
        ? callout("global.getBehind", { durationMs })
        : callout("bioThenFire", { durationMs, values: { num: fireOrb } });
    return { alerts: [alert] };
  }
  if (fireOrb !== null) {
    return { alerts: [callout("fireOrb", { durationMs, values: { num: fireOrb } })] };
  }
  if (bioOrb !== null) {
    return { alerts: [callout("bioOrb", { durationMs, values: { num: bioOrb } })] };
  }
  return {};
}

export const encounter = defineEncounter({
  id: "ew-dungeon-the-tower-of-zot",
  zoneId: "3B8",
  initialState,
  triggers: [
    onCast(
      "minduruva-bio",
      { abilityId: ["62A9", "62CA"], source: "Minduruva" },
      responses.tankBuster(),
    ),
    {
      id: "count-transmutes",
      eventKind: "StartsUsing",
      match: { abilityId: ["629A", "631B", "631C", "631D"], source: "Minduruva" },
      updateState: ({ state, event }) => {
        const orbCount = state.orbCount + 1;
        return {
          orbCount,
          fireOrb: event.abilityId === "629A" ? orbCount : state.fireOrb,
          bioOrb: event.abilityId === "631D" ? orbCount : state.bioOrb,
        };
      },
    },
    {
      id: "manusya-element",
      eventKind: "StartsUsing",
      match: { abilityId: ["6291", "6292", "6293", "6294"], source: "Minduruva" },
      postRun: manusyaElement,
    },
    {
      id: "dhrupad-reset",
      eventKind: "StartsUsing",
      match: { abilityId: "629C", source: "Minduruva" },
      updateState: initialState,
    },
    onCast(
      "sanduruva-isitva",
      { abilityId: ["62A9", "62C0"], source: "Sanduruva" },
      responses.tankBuster(),
    ),
    {
      id: "manusya-berserk",
      eventKind: "ActionEffect",
      match: { abilityId: ["62A1", "62BC"], source: "Sanduruva", targetIndex: 0 },
      alert: callout("emptySpot", { severity: "info" }),
    },
    {
      id: "manusya-confuse",
      eventKind: "StartsUsing",
      match: { abilityId: "62A5", source: "Sanduruva" },
      alert: callout("stillClone", { severity: "info" }),
    },
    onCast("samsara", { abilityId: "62B9", source: "Cinduruva" }, responses.aoe()),
    onCast("cinduruva-isitva", { abilityId: "62A9", source: "Cinduruva" }, responses.tankBuster()),
    onCast("delta-thunder-stack", { abilityId: "62B8", source: "Cinduruva" }, responses.stack()),
  ],
} satisfies EncounterDefinition<State>);

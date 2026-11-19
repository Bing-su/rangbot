import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

type Safe = "in" | "out" | "behind";
type Sequence = readonly [Safe, Safe, Safe];
type State = { safe: Sequence | null };
const boss = "The Raintriller";
const songs: Readonly<Partial<Record<string, Sequence>>> = {
  "4538": ["in", "out", "behind"],
  "4539": ["out", "in", "behind"],
  "453A": ["behind", "in", "out"],
  "453B": ["in", "behind", "out"],
  "453C": ["behind", "out", "in"],
  "453D": ["out", "behind", "in"],
  "4546": ["out", "behind", "out"],
  "4581": ["in", "in", "out"],
};

export const encounter = defineEncounter({
  id: "dt-hunt-raintriller",
  zoneId: "4A4",
  initialState: (): State => ({ safe: null }),
  rootActor: (event) => {
    if (event.kind === "NpcYell") {
      return event.npcId;
    }
    return event.kind === "StartsUsing" ? event.sourceId : undefined;
  },
  triggers: [
    {
      id: "drop-of-venom",
      eventKind: "StartsUsing",
      match: { abilityId: "9B4A", source: boss },
      response: responses.stack(),
    },
    {
      id: "collect-song",
      eventKind: "NpcYell",
      match: {
        npcNameId: "3482",
        npcYellId: ["4538", "4539", "453A", "453B", "453C", "453D", "4546", "4581"],
      },
      updateState: ({ event }) => ({ safe: songs[event.npcYellId] ?? null }),
    },
    {
      id: "short-song",
      eventKind: "StartsUsing",
      match: { abilityId: ["9B4E", "9B47"], source: boss },
      postRun: ({ event }) => {
        const combo = event.abilityId === "9B47";
        return {
          state: { safe: null },
          alerts: [
            callout(combo ? "outThenIn" : "global.getOut", { durationMs: combo ? 11000 : 7000 }),
          ],
        };
      },
    },
    {
      id: "full-song",
      eventKind: "StartsUsing",
      match: { abilityId: "9B45", source: boss },
      delayMs: 500,
      postRun: ({ state }) => {
        if (state.safe === null) {
          return {
            diagnostic: "insufficientEvidence",
            alerts: [callout("songUnknown", { durationMs: 14500 })],
          };
        }
        const [first, second, third] = state.safe;
        return {
          state: { safe: null },
          alerts: [
            callout("songSequence", { durationMs: 14500, values: { first, second, third } }),
          ],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);

import { type EncounterDefinition, callout, responses } from "$src/content/api";

import { electronStream } from "./electron-stream";
import { electrope } from "./electrope";
import { fulminousField } from "./fulminous-field";
import { rainingSwords } from "./raining-swords";
import { sabbaths } from "./sabbaths";
import { r4sSettings } from "./settings";
import { type State, initialState } from "./state";
import { sunrise } from "./sunrise";
import { wallBoss } from "./wall-boss";
import { witchHunt } from "./witch-hunt";

export const encounter = {
  id: "dt-raid-r4s",
  zoneId: "4D0",
  initialState,
  settings: r4sSettings,
  triggers: [
    ...wallBoss,
    ...sabbaths,
    ...sunrise,
    ...rainingSwords,
    ...witchHunt,
    ...electrope,
    ...electronStream,
    ...fulminousField,
    {
      id: "wrath-of-zeus",
      eventKind: "StartsUsing",
      match: { abilityId: "95EF", source: "Wicked Thunder" },
      response: responses.bigAoe(),
    },
    {
      id: "wicked-bolt",
      eventKind: "headMarker",
      match: { markerId: "013C" },
      condition: ({ state }) => state.phase === "door",
      response: responses.stack(),
    },
    {
      id: "soulshock",
      on: { kind: "timelineCue", eventId: "fight/main/soulshock-3752", beforeMs: 4000 },
      alert: callout("global.bigAoe", { severity: "info", durationMs: 13000 }),
    },
  ],
} satisfies EncounterDefinition<State>;

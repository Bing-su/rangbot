import type { EncounterDefinition } from "$src/content/authoring";

// Use the real authoring API so changes to cue syntax also check this public example.
const bindings = [
  {
    id: "opening-roar-warning",
    on: { kind: "timelineCue", eventId: "opening/main/opening-roar", beforeMs: 3000 },
    alert: { messageKey: "raidwideSoon", severity: "alert" },
  },
  {
    id: "pulse-warning",
    on: { kind: "timelineCue", eventId: "cycle/main/loop/pulse-cycle/loop-pulse", beforeMs: 1000 },
    alert: { messageKey: "pulseSoon", severity: "info" },
  },
  {
    id: "hidden-checkpoint-warning",
    on: { kind: "timelineCue", eventId: "opening/main/opening-anchor", beforeMs: 0 },
    alert: { messageKey: "checkpointDue", severity: "info" },
  },
  {
    id: "cleave-warning",
    on: {
      kind: "timelineCue",
      eventId: [
        "opening/main/cleave-order/left-first/left-cleave",
        "opening/main/cleave-order/right-first/right-cleave",
      ],
      beforeMs: 1000,
    },
    alert: { messageKey: "cleaveSoon", severity: "alert" },
  },
] as const satisfies NonNullable<EncounterDefinition["triggers"]>;

export { bindings };

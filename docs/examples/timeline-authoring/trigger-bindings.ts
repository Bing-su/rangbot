// Proposed authoring types only: the live registry does not load this fragment or execute its resolver.
type OneOrMany<Value> = Value | readonly [Value, ...Value[]];
type Alert = Readonly<{
  messageKey: string;
  severity: "info" | "alert" | "alarm";
  values?: Readonly<Record<string, string | number>>;
}>;
type CueContext = Readonly<{
  event: Readonly<{ eventId: string; kind: "timelineCue" }>;
  player: Readonly<{ id: string; name: string }> | undefined;
}>;
type Resolution = Readonly<{ alerts: readonly Alert[]; kind: "resolved" }>;
type CueRule = Readonly<{
  beforeMs: number;
  id: string;
  on: Readonly<{ eventId: OneOrMany<string>; kind: OneOrMany<"timelineCue"> }>;
}> &
  (
    | Readonly<{ alert: Alert; messages?: never; resolve?: never }>
    | Readonly<{
        alert?: never;
        messages: readonly [string, ...string[]];
        resolve: (context: CueContext) => Resolution;
      }>
  );

const bindings = [
  {
    alert: { messageKey: "raidwideSoon", severity: "alert" },
    beforeMs: 3000,
    id: "opening-roar-warning",
    on: { eventId: "opening-roar", kind: "timelineCue" },
  },
  {
    alert: { messageKey: "pulseSoon", severity: "info" },
    beforeMs: 1000,
    id: "pulse-warning",
    on: { eventId: "loop-pulse", kind: "timelineCue" },
  },
  {
    alert: { messageKey: "checkpointDue", severity: "info" },
    beforeMs: 0,
    id: "hidden-checkpoint-warning",
    on: { eventId: "opening-anchor", kind: "timelineCue" },
  },
  {
    beforeMs: 1000,
    id: "cleave-warning",
    messages: ["cleaveForPlayer", "cleaveSoon"],
    on: { eventId: ["left-cleave", "right-cleave"], kind: ["timelineCue"] },
    resolve: ({ player }): Resolution => {
      // Preserve unknown identity rather than inventing a player for the translated placeholder.
      if (player === undefined) {
        return { alerts: [{ messageKey: "cleaveSoon", severity: "alert" }], kind: "resolved" };
      }
      return {
        alerts: [
          { messageKey: "cleaveForPlayer", severity: "alert", values: { player: player.name } },
        ],
        kind: "resolved",
      };
    },
  },
] as const satisfies readonly CueRule[];

export default bindings;

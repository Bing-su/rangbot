import type { Observation } from "./replay-fixtures";

// Small synthetic inputs document one decision each, not a complete captured fight.
const examples = [
  {
    expected: {
      id: "hello-world/timeline",
      messageKey: "helloWorld",
      severity: "info",
      values: {},
    },
    input: [{ atMs: 0, event: { eventId: "helloWorld", kind: "timelineCue" } }],
    name: "timeline label",
  },
  {
    expected: {
      id: "hello-world/color",
      messageKey: "defamation",
      severity: "info",
      values: { color: "Red" },
    },
    input: [
      { atMs: 0, event: { durationMs: 20_000, id: "D6D", kind: "GainsEffect", targetId: "P1" } },
      { atMs: 0, event: { durationMs: 20_000, id: "D6E", kind: "GainsEffect", targetId: "P1" } },
      { atMs: 0, event: { durationMs: 20_000, id: "D6D", kind: "GainsEffect", targetId: "P2" } },
      { atMs: 0, event: { durationMs: 20_000, id: "D6E", kind: "GainsEffect", targetId: "P2" } },
      { atMs: 500, event: { kind: "tick" } },
    ],
    name: "collected color after delay",
  },
] as const satisfies readonly {
  name: string;
  input: readonly Observation[];
  expected: {
    id: string;
    messageKey: string;
    severity: string;
    values: Readonly<Record<string, string>>;
  };
}[];

export default examples;

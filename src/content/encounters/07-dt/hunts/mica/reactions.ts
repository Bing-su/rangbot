import { type EncounterTriggers, callout, responses } from "$src/content/api";

export const reactions = [
  {
    id: "spark-of-imagination",
    eventKind: "StartsUsing",
    match: { abilityId: "9732", source: "Mica the Magical Mu" },
    response: responses.aoe(),
  },
  {
    id: "shimmerstorm-cleave",
    eventKind: "StartsUsing",
    match: { abilityId: "9731", source: "Mica the Magical Mu" },
    suppressMs: 1000,
    response: responses.tankCleave(),
  },
  {
    id: "shimmerstorm",
    eventKind: "StartsUsing",
    match: { abilityId: "972F", source: "Mica the Magical Mu" },
    suppressMs: 1000,
    alert: callout("dodgePuddles"),
  },
  {
    id: "round-of-applause",
    eventKind: "StartsUsing",
    match: { abilityId: "972B", source: "Mica the Magical Mu" },
    alert: callout("inThenOut", { severity: "info" }),
  },
  {
    id: "twinkling-ring",
    eventKind: "ActionEffect",
    match: { abilityId: "972D", source: "Mica the Magical Mu" },
    suppressMs: 1000,
    alert: callout("global.getOut"),
  },
  {
    id: "flourishing-bow",
    eventKind: "StartsUsing",
    match: { abilityId: "9728", source: "Mica the Magical Mu" },
    alert: callout("outThenIn", { severity: "info" }),
  },
  {
    id: "twinkling-flourish",
    eventKind: "ActionEffect",
    match: { abilityId: "972A", source: "Mica the Magical Mu" },
    suppressMs: 1000,
    alert: callout("global.getIn"),
  },
  {
    id: "double-misdirect",
    eventKind: "StartsUsing",
    match: { abilityId: "9725", source: "Mica the Magical Mu" },
    alert: callout("proteanTwice", { severity: "info" }),
  },
  {
    id: "double-misdirect-move",
    eventKind: "ActionEffect",
    match: { abilityId: "9727", source: "Mica the Magical Mu" },
    suppressMs: 1000,
    alert: callout("global.move"),
  },
] satisfies EncounterTriggers;

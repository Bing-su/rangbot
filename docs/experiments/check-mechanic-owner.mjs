import assert from "node:assert/strict";

import { compile } from "./compile-probe.mjs";
const names = {
  cast: "abilityId",
  hit: "abilityId",
  execution: "abilityId",
  castExtra: "id",
  hitExtra: "id",
  system: "id",
  tether: "id",
  marker: "markerId",
  gain: "effectId",
  loss: "effectId",
  executionSources: "abilityId,sources",
  countedGain: "effectId,count",
};
function probe(kind, fields, expected, shadow = false) {
  const match = names[kind]
    .split(",")
    .map((name) => name + ':One("123")')
    .join(",");
  const source = `open EncounterDefinition
    type duration = {remaining:float}
    let initial = () => {remaining:0.0}
    type other = {${shadow ? "remaining" : "stacks"}: int}
    let probe = MechanicOwner_test.withState(~id="probe", ~initial, m => [
      m.on(Mechanic.${kind}, {match:{${match}}, ${fields}})
    ])`;
  const stderr = compile(source, expected);
  if (!expected) {
    assert.match(stderr, /does not belong to type|expected to have type|record field/i);
  }
}

for (const kind of Object.keys(names)) {
  probe(kind, "condition:({localState})=>localState.remaining>0.0,postRun:_=>{}", true);
  probe(kind, "condition:({localState})=>localState.stacks>0,postRun:_=>{}", false);
  probe(kind, "postRun:({localState})=>{let _:float=localState.remaining;{}}", true, true);
}
for (const field of [
  "preRun:_=>{stacks:1}",
  "collect:_=>{stacks:1}",
  "postRun:_=>{localState:{stacks:1}}",
  "postRun:({localState})=>{let _=localState.stacks;{}}",
  "delayMs:Computed(({localState})=>localState.stacks->Int.toFloat)",
  "task:{key:({localState})=>localState.stacks->Int.toString}",
]) {
  probe("gain", field, false);
}

import assert from "node:assert/strict";

import { compile } from "./compile-probe.mjs";

function check(expression, expected) {
  const error = compile(
    `open EncounterDefinition
    module S = EncounterScope
    type fight = {phase:int}
    type local = {remaining:float}
    let start = ():fight => {phase:1}
    let empty = ():local => {remaining:0.0}
    type wrong = {stacks:int}
    let fromOther = (f:S.scope<wrong>) => f.boss("X").cast("foreign", ["1234"], aoe())
    let fromLocal = (m:S.mechanic<fight,wrong>) => m.on(S.gain,{match:{effectId:One("123")},condition:({localState})=>localState.stacks>0})
    let probe = (compatible:S.item<fight>, foreign:S.item<wrong>, other:S.part<wrong,local>, localPart:S.part<fight,wrong>) => S.define(~id="probe", ~zoneId=Zone("123"), ~initialState=start, f => {
      let boss = f.boss("X")
      [${expression}]
    })`,
    expected,
  );
  if (!expected) {
    assert.match(
      error,
      /does not belong|expected to have type|array item|record field|incompatible|expected an expression/i,
    );
  }
}

check('boss.cast("cast",["1234"],aoe())', true);
for (const [condition, ok] of [
  ["state.phase > 0 && event.castTimeMs > 0.0", true],
  ["state.stacks > 0", false],
  ["event.durationMs > 0.0", false],
]) {
  check(`boss.cast("cast",["1234"],aoe(),~condition=({state,event})=>${condition})`, ok);
}
check('boss.cast("cast",["1234"],aoe(),~updateState=_=>{stacks:0})', false);
check('boss.decideCast("cast",["1234"],_=>{state:{stacks:0}})', false);
check("fromOther(f)", false);
check('enemy("X").cast("raw",["1234"],aoe())', false);
check('f.mechanic(~id="m",~initial=empty,m=>[fromLocal(m)])', false);

function on(event, match, fields, ok) {
  check(
    `f.mechanic(~id="m",~initial=empty,m=>[m.on(S.${event},{match:{${match}:One("123")},${fields}})])`,
    ok,
  );
}

for (const [kind, match, field] of [
  ["cast", "abilityId", "castTimeMs"],
  ["hit", "abilityId", "targetId"],
  ["execution", "abilityId", "actionSequence"],
  ["tether", "id", "sourceId"],
  ["gain", "effectId", "durationMs"],
  ["loss", "effectId", "targetId"],
]) {
  on(
    kind,
    match,
    `condition:({state,localState,event})=>{let _=event.${field}; state.phase>0 && localState.remaining==0.0}`,
    true,
  );
}
on("execution", "abilityId", 'condition:({event})=>event.targetId!=""', false);
on("loss", "effectId", "condition:({event})=>event.durationMs>0.0", false);
on("gain", "abilityId", "condition:_=>true", false);
for (const field of [
  "condition:({state})=>state.stacks>0",
  "guard:({state})=>state.stacks>0",
  "postRun:({state})=>{let _=state.stacks;{}}",
  "condition:({localState})=>localState.stacks>0",
  "preRun:({state})=>state",
  "updateState:({localState})=>localState",
  "postRun:({localState})=>{state:localState}",
  "postRun:({state})=>{localState:state}",
]) {
  on("gain", "effectId", field, false);
}

check("foreign", false);
check('f.mechanic(~id="m",~initial=empty,_=>[other])', false);
check('f.mechanic(~id="m",~initial=empty,_=>[localPart])', false);
check('boss.execute("exec",["1234"],aoe(),~condition=({state})=>state.phase>0)', true);
check('boss.execute("exec",["1234"],aoe(),~condition=({event})=>event.targetId!="")', false);
check('boss.hit("hit",["1234"],aoe(),~condition=({event})=>event.targetId!="")', true);
check('boss.decideExecution("exec",["1234"],({state})=>{state:state})', true);
check('boss.decideExecution("exec",["1234"],_=>{state:{stacks:0}})', false);
check("compatible", true);
on("gain", "effectId", "capture:({state})=>state,guard:({capture})=>capture.phase>0", true);
on("gain", "effectId", "capture:({state})=>state,guard:({capture})=>capture.stacks>0", false);
on("gain", "effectId", "guard:({capture})=>capture.stacks>0", true);

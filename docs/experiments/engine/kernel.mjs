import { z } from "zod";

import { compare } from "#src/engine/session/RuleSchedule.res.js";

const record = z.record(z.string().min(1), z.json());
const value = z.json().optional();
export function compile(definitions) {
  const plan = [];
  for (const { id, initial, rules, relation } of definitions) {
    const owner = {
      id,
      initial: initial ?? (() => ({})),
      schema: initial ? value : record,
      relation,
    };
    for (const rule of rules) {
      plan.push({ ...rule, owner, order: plan.length });
    }
  }
  return plan;
}

export function runner(create, plan, base) {
  let store = create(base?.data);
  let zone = base?.zone,
    player = base?.player,
    serial = base?.serial ?? 0;
  function nextId() {
    serial += 1;
    return serial;
  }
  function write(key, owner, next) {
    // Preserve absence of a row separately from an explicit undefined value.
    const parsed = owner.schema.parse(next);
    store.write(key, { value: parsed }, owner.relation);
  }
  function execute(rule, key, event, at, sequence) {
    const { owner } = rule;
    const prior = store.read(key);
    const local = prior ? prior.value : owner.initial();
    const result = rule.run({ local, event, at, player, position: store.position }) ?? {};
    if (Object.hasOwn(result, "value") || !prior) {
      write(key, owner, Object.hasOwn(result, "value") ? result.value : local);
    }
    if (result.after !== undefined) {
      store.schedule({
        id: nextId(),
        key,
        order: rule.order,
        dueMs: at + result.after,
        sequence,
        event,
      });
    }
    for (const alert of result.alerts ?? []) {
      store.emit({ id: nextId(), dueMs: at, ...alert });
    }
  }
  function drain(ms, equal) {
    const due = store
      .tasks()
      .filter((t) => (equal ? t.dueMs === ms : t.dueMs < ms))
      .toSorted(compare);
    for (const task of due) {
      store.cancel(task);
      const rule = plan[task.order];
      execute({ ...rule, run: rule.deliver }, task.key, task.event, task.dueMs, task.sequence);
    }
  }
  function step({ sequence, ms, kind, event, zone: nextZone }) {
    store.clearOutputs();
    if (nextZone !== zone) {
      zone = nextZone;
      store = create();
      player = undefined;
    }
    drain(ms, false);
    if (event?.kind === "player") {
      player = event.playerId;
    }
    if (event?.kind === "ActorSetPos") {
      store.move(event.id, { x: event.x, y: event.y });
    }
    for (const rule of plan) {
      if (event?.kind !== rule.kind || !rule.matches(event)) {
        continue;
      }
      const key = JSON.stringify([rule.owner.id, rule.instance?.(event) ?? null]);
      if (rule.close) {
        store.close(key);
      } else {
        execute(rule, key, event, ms, sequence);
      }
    }
    if (kind === "tick") {
      drain(ms, true);
    }
    return Object.freeze({ zone, player, serial, data: store.save() });
  }
  return {
    step,
    read: (id, instance = null) => store.read(JSON.stringify([id, instance]))?.value,
    tasks: () => store.tasks().toSorted(compare),
    outputs: () => store.outputs().toSorted((a, b) => a.id - b.id),
  };
}

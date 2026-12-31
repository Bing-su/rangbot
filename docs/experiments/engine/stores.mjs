// The mutable world is private to a writer. Only immutable data crosses a frame boundary.
import { createRequire } from "node:module";

import * as Belt from "@rescript/runtime/lib/es6/Belt_MapString.js";
import { freeze } from "immer";

import * as Actors from "#src/engine/world/ActorStore.res.js";
const load = createRequire(new URL("../../../.cache/ecs/package.json", import.meta.url));
const { World } = load("miniplex");
const { Map: Persistent } = load("immutable");
const publish = (value) => freeze(value, true);

function ecs(snapshot = []) {
  const world = new World();
  const index = new Map();
  const put = (key, components) => {
    const prior = index.get(key);
    if (prior) {
      world.remove(prior);
    }
    const entity = publish({ key, ...components });
    index.set(key, entity);
    world.add(entity);
  };
  for (const row of snapshot) {
    index.set(row.key, row);
    world.add(row);
  }
  const tasks = world.with("task");
  const outputs = world.with("output");
  const remove = (row) => {
    world.remove(row);
    index.delete(row.key);
  };
  return {
    move: (id, position) => put("actor:" + id, { position }),
    position: (id) => index.get("actor:" + id)?.position,
    read(key) {
      const entity = index.get("local:" + key);
      if (!entity) {
        return;
      }
      if (!entity.links) {
        return entity.row;
      }
      const values = entity.links.map((link) => index.get(link).assignment);
      return { value: publish({ ...entity.row.value, [entity.relation]: values }) };
    },
    write(key, row, relation) {
      const id = "local:" + key;
      const previous = index.get(id);
      if (previous?.links) {
        for (const link of previous.links) {
          remove(index.get(link));
        }
      }
      if (!relation || !Array.isArray(row.value[relation])) {
        put(id, { row });
        return;
      }
      const { [relation]: members, ...remaining } = row.value;
      const links = members.map((assignment, i) => {
        const link = id + ":" + i;
        put(link, { assignment });
        return link;
      });
      put(id, { row: { value: remaining }, relation, links });
    },
    close(key) {
      const entity = index.get("local:" + key);
      if (entity?.links) {
        for (const link of entity.links) {
          remove(index.get(link));
        }
      }
      if (entity) {
        remove(entity);
      }
      const owned = Array.from(tasks).filter((row) => row.task.key === key);
      for (const row of owned) {
        remove(row);
      }
    },
    schedule: (task) => put("task:" + task.id, { task }),
    tasks: () => Array.from(tasks, (r) => r.task),
    cancel: (task) => remove(index.get("task:" + task.id)),
    emit: (output) => put("output:" + output.id, { output }),
    outputs: () => Array.from(outputs, (r) => r.output),
    clearOutputs() {
      // Removing an entity changes the query being iterated.
      const active = [...outputs];
      for (const row of active) {
        remove(row);
      }
    },
    save: () => Object.freeze([...world]),
  };
}

// B keeps value and deadline components indexed by occurrence. C keeps a
// single record per occurrence and an independent ordered list of work.
const plain = {
  empty: Object.freeze({}),
  get: (t, k) => t[k],
  set: (t, k, v) => Object.freeze({ ...t, [k]: v }),
  remove(t, k) {
    const next = { ...t };
    delete next[k];
    return Object.freeze(next);
  },
};
const persistent = {
  empty: Persistent(),
  get: (t, k) => t.get(k),
  set: (t, k, v) => t.set(k, v),
  remove: (t, k) => t.delete(k),
};
const belt = {
  empty: Belt.empty,
  get: Belt.get,
  set: (t, k, v) => publish(Belt.set(t, k, v)),
  remove: (t, k) => publish(Belt.remove(t, k)),
};
function records(components, snapshot, index) {
  let actors = snapshot?.actors ?? Actors.empty;
  let locals = snapshot?.locals ?? index.empty;
  let pending = snapshot?.pending ?? (components ? Persistent() : []);
  let outputs = snapshot?.outputs ?? [];
  return {
    move(id, position) {
      actors = Actors.move(actors, id, position);
    },
    position: (id) => Actors.position(actors, id),
    read: (key) => index.get(locals, key),
    write(key, row) {
      locals = index.set(locals, key, publish(row));
    },
    close(key) {
      locals = index.remove(locals, key);
      pending = components ? pending.delete(key) : pending.filter((t) => t.key !== key);
    },
    schedule(task) {
      if (components) {
        const group = pending.get(task.key, []);
        pending = pending.set(task.key, Object.freeze([...group, publish(task)]));
      } else {
        pending = [...pending, publish(task)];
      }
    },
    tasks: () => (components ? pending.valueSeq().toArray().flat() : pending),
    cancel(task) {
      if (components) {
        const rest = pending.get(task.key).filter((t) => t.id !== task.id);
        pending = rest.length
          ? pending.set(task.key, Object.freeze(rest))
          : pending.delete(task.key);
      } else {
        pending = pending.filter((t) => t.id !== task.id);
      }
    },
    emit(output) {
      outputs = [...outputs, publish(output)];
    },
    outputs: () => outputs,
    clearOutputs() {
      outputs = [];
    },
    save: () =>
      Object.freeze({
        actors,
        locals,
        pending: Object.freeze(pending),
        outputs: Object.freeze(outputs),
      }),
  };
}

export const stores = {
  A: ecs,
  B: (snapshot) => records(true, snapshot, persistent),
  C: (snapshot) => records(false, snapshot, plain),
  Cbelt: (snapshot) => records(false, snapshot, belt),
  Cmap: (snapshot) => records(false, snapshot, persistent),
};

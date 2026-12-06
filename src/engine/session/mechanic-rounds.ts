import type { sessionState } from "./session-state";

type Session = ReturnType<typeof sessionState.create>;
type Task = Session["logRuleTasks"][number];
type RoundDefinition = Session["encounter"]["mechanicRounds"][number];
type Transition = Readonly<{ group: string; opens: boolean }>;
type Rounds = Readonly<{
  groups: ReadonlySet<string>;
  transitions: ReadonlyMap<string, readonly Transition[]>;
  active: ReadonlyMap<string, ReadonlySet<string>>;
}>;
type RoundWork = Pick<Session, "rounds" | "logRuleState" | "logRuleTasks">;

function create(definitions: readonly RoundDefinition[]): Rounds {
  const transitions = new Map<string, Transition[]>();
  function add(id: string, transition: Transition) {
    const existing = transitions.get(id);
    if (existing === undefined) {
      transitions.set(id, [transition]);
    } else {
      existing.push(transition);
    }
  }
  for (const { groupId, startOn, endOn } of definitions) {
    for (const id of startOn) {
      add(id, { group: groupId, opens: true });
    }
    for (const id of endOn) {
      add(id, { group: groupId, opens: false });
    }
  }
  return {
    groups: new Set(definitions.map(({ groupId }) => groupId)),
    transitions,
    active: new Map(),
  };
}

// An undeclared round leaves ordinary rule ownership unchanged. A closed round rejects receipt.
function admit(rounds: Rounds, group: string | undefined): string | undefined | null {
  if (group === undefined || !rounds.groups.has(group)) {
    return undefined;
  }
  return rounds.active.has(group) ? group : null;
}

function reserveTask(
  rounds: Rounds,
  group: string,
  task: Pick<Task, "stateKey" | "taskKey">,
): { kind: "closed" } | { kind: "alreadyScheduled" } | { kind: "reserved"; rounds: Rounds } {
  const scheduled = rounds.active.get(group);
  if (scheduled === undefined) {
    return { kind: "closed" };
  }
  const key = JSON.stringify([task.stateKey, task.taskKey]);
  if (scheduled.has(key)) {
    return { kind: "alreadyScheduled" };
  }
  return {
    kind: "reserved",
    rounds: { ...rounds, active: new Map(rounds.active).set(group, new Set(scheduled).add(key)) },
  };
}

function clear(rounds: Rounds): Rounds {
  return rounds.active.size === 0 ? rounds : { ...rounds, active: new Map() };
}

function discardWork(target: RoundWork, closed: ReadonlySet<string>): readonly Task[] {
  for (const [key, state] of target.logRuleState) {
    if (state.roundGroup !== undefined && closed.has(state.roundGroup)) {
      target.logRuleState.delete(key);
    }
  }
  const cancelledByRound = new Map<string, Task[]>();
  const pending: Task[] = [];
  for (const task of target.logRuleTasks) {
    const group = task.roundGroup;
    if (group === undefined || !closed.has(group)) {
      pending.push(task);
      continue;
    }
    const cancelled = cancelledByRound.get(group);
    if (cancelled === undefined) {
      cancelledByRound.set(group, [task]);
    } else {
      cancelled.push(task);
    }
  }
  target.logRuleTasks = pending;
  return [...closed].flatMap((group) => cancelledByRound.get(group) ?? []);
}

function accept(target: RoundWork, trigger: string): readonly Task[] {
  const transitions = target.rounds.transitions.get(trigger);
  if (transitions === undefined) {
    return [];
  }
  const active = new Map(target.rounds.active);
  for (const { group, opens } of transitions) {
    if (opens) {
      active.set(group, new Set());
    } else {
      active.delete(group);
    }
  }
  target.rounds = { ...target.rounds, active };
  return discardWork(target, new Set(transitions.map(({ group }) => group)));
}

export const mechanicRounds = { accept, admit, clear, create, reserveTask };

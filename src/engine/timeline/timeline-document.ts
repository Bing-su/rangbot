import { iconSchema } from "$src/engine/icon";
// Keep syntax types separate so importing the contract has no parser side effects.
import type { Node, Primitive } from "@bgotink/kdl";
import { freeze } from "immer";
import { z } from "zod";

import { timelineExpansion } from "./timeline-expansion";

interface BranchOption {
  readonly syncs: readonly ScheduleSync[];
  readonly fallback: boolean;
  readonly id: string;
  readonly when: readonly Signal[];
  readonly requires: readonly (readonly [string, string])[];
  readonly events: readonly TimelineEvent[];
  readonly loops: readonly Loop[];
}
interface Branch {
  readonly id: string;
  readonly openMs: number;
  readonly closeMs: number;
  readonly options: readonly BranchOption[];
  readonly merge:
    | {
        readonly when: readonly Signal[];
        readonly events: readonly TimelineEvent[];
        readonly syncs: readonly ScheduleSync[];
      }
    | undefined;
}
interface Loop {
  readonly syncs: readonly ScheduleSync[];
  readonly count: number | undefined;
  readonly sourceOffset: number;
  readonly id: string;
  readonly startMs: number;
  readonly everyMs: number;
  readonly until: readonly Signal[];
  readonly events: readonly TimelineEvent[];
  readonly branches: readonly Branch[];
}
type Signal = z.infer<typeof signalSchema>;
type ScheduleSync = { sourceOffset: number; signal: Signal };
type TimelineEvent = z.infer<typeof eventSchema>;
type ScheduledPhase = { phaseIndex: number; afterMs: number; entrySyncs: readonly Signal[] };

const millisecondsPerSecond = 1000,
  ticksPerSecond = 10,
  precisionTolerance = 1e-7,
  maximumSeconds = 10_000_000_000,
  defaultWindowMs = 2500,
  text = z.string().nonempty(),
  seconds = z
    .number()
    .finite()
    .nonnegative()
    .max(maximumSeconds)
    .refine(
      (value) =>
        Math.abs(value * ticksPerSecond - Math.round(value * ticksPerSecond)) <= precisionTolerance,
      "Time must use 0.1-second units, for example 42.5",
    )
    .transform(
      (value) => Math.round(value * ticksPerSecond) * (millisecondsPerSecond / ticksPerSecond),
    ),
  milliseconds = z
    .number()
    .int()
    .nonnegative()
    .max(maximumSeconds * millisecondsPerSecond),
  valuesSchema = z.array(z.string()).nonempty(),
  conditionSchema = z.discriminatedUnion("kind", [
    z.strictObject({ kind: z.literal("literal"), values: valuesSchema }),
    z.strictObject({
      kind: z.literal("regex"),
      values: valuesSchema,
      ignoreCase: z.boolean().optional(),
    }),
  ]),
  signalSchema = z.strictObject({
    afterMs: milliseconds.optional(),
    atMs: milliseconds.optional(),
    beforeMs: milliseconds,
    // Validate as a map so fields such as __proto__ cannot be silently discarded.
    fields: z.map(text, conditionSchema).transform((value) => Object.fromEntries(value)),
    from: text.optional(),
    kind: text,
    resumeAtMs: milliseconds.optional(),
  }),
  eventSchema = z.strictObject({
    icon: iconSchema.optional(),
    atMs: milliseconds,
    authoredAtMs: milliseconds,
    durationMs: milliseconds,
    id: text,
    name: text,
    sourceOffset: z.number().int().nonnegative(),
    sourceSpan: z.object({
      file: text,
      start: z.number().int().nonnegative(),
      end: z.number().int().nonnegative(),
    }),
    declarationOrder: z.number().int().nonnegative(),
    shared: z.boolean(),
    selected: z.boolean(),
    selectionEndMs: milliseconds.optional(),
    syncs: z.array(signalSchema),
    visible: z.boolean(),
  }),
  children = (node: Node) => node.children?.nodes ?? [],
  assert = (valid: boolean, message: string): void => {
    if (!valid) {
      throw new Error(message);
    }
  },
  properties = (node: Node) => {
    const names = node.getPropertyEntries().map((entry) => entry.getName());
    assert(new Set(names).size === names.length, `Duplicate property in ${node.getName()}`);
    assert(
      node.getTag() === null && node.entries.every((entry) => entry.getTag() === null),
      `Annotations are unsupported in ${node.getName()}`,
    );
    return Object.fromEntries(node.getProperties());
  },
  shape = (node: Node, args: z.ZodType, fields: z.ZodType) => {
    args.parse(node.getArguments());
    return fields.parse(properties(node));
  },
  empty = z.strictObject({}),
  noArgs = z.tuple([]),
  idArgs = z.tuple([text]),
  only = (node: Node, allowed: readonly string[]) => {
    for (const child of children(node)) {
      assert(
        allowed.includes(child.getName()),
        `Unknown ${node.getName()} child: ${child.getName()}`,
      );
    }
  },
  named = (node: Node, name: string) => children(node).filter((child) => child.getName() === name),
  id = (node: Node) => text.parse(node.getArguments()[0]),
  sourceOffset = (node: Node) =>
    z.number().int().nonnegative().parse(timelineExpansion.location(node)?.start.offset),
  reservedFields: Readonly<Record<string, readonly string[]>> = {
    "boss-complete": ["from"],
    enter: ["at", "before", "after", "from", "resume-at"],
    "merge-when": ["at", "before", "after"],
    sync: ["before", "after"],
    until: ["at", "before", "after"],
    when: ["at", "before", "after", "resume-at"],
  },
  signalFields = (
    node: Node,
    props: ReturnType<typeof properties>,
    reserved: readonly string[],
  ) => {
    const fields = new Map<string, z.infer<typeof conditionSchema>>();
    for (const [key, value] of Object.entries(props)) {
      if (!reserved.includes(key)) {
        fields.set(key, { kind: "literal", values: [z.string().parse(value)] });
      }
    }
    only(node, node.getName() === "enter" ? ["field", "regex", "from"] : ["field", "regex"]);
    for (const child of children(node)) {
      if (child.getName() === "from") {
        continue;
      }
      shape(
        child,
        z.array(z.string()).min(2),
        child.getName() === "regex"
          ? z.strictObject({ "ignore-case": z.boolean().optional() })
          : empty,
      );
      assert(children(child).length === 0, "Signal fields cannot have children");
      const [key, ...values] = z.array(z.string()).parse(child.getArguments()),
        fieldName = text.parse(key);
      assert(!fields.has(fieldName), `Duplicate signal field: ${fieldName}`);
      if (child.getName() === "regex") {
        for (const value of values) {
          // Validate before wrapping, e.g. an unfinished character class must fail.
          RegExp(value).test("");
          RegExp(`^(?:${value})(?![\\s\\S])`).test("");
        }
        fields.set(
          fieldName,
          child.getProperty("ignore-case") === true
            ? { kind: "regex", values, ignoreCase: true }
            : { kind: "regex", values },
        );
      } else {
        fields.set(fieldName, { kind: "literal", values });
      }
    }
    return fields;
  },
  signalTiming = (
    role: string,
    props: ReturnType<typeof properties>,
    authoredAt: Primitive | undefined,
  ) => {
    const timed = ["sync", "enter", "merge-when", "until", "when"].includes(role),
      reserved = reservedFields[role] ?? [],
      atMs = timed && authoredAt !== undefined ? seconds.parse(authoredAt) : undefined,
      beforeMs = timed && props.before !== undefined ? seconds.parse(props.before) : undefined,
      afterMs = timed && props.after !== undefined ? seconds.parse(props.after) : undefined,
      from =
        reserved.includes("from") && props.from !== undefined ? text.parse(props.from) : undefined,
      resumeAtMs =
        reserved.includes("resume-at") && props["resume-at"] !== undefined
          ? seconds.parse(props["resume-at"])
          : undefined;
    assert(
      afterMs === undefined || (beforeMs ?? (role === "until" ? 0 : defaultWindowMs)) + afterMs > 0,
      "Window must have positive width",
    );
    if (role === "until") {
      assert(atMs !== undefined, "until requires at");
    } else {
      assert(
        (beforeMs === undefined) === (afterMs === undefined),
        "Specify both before and after, or omit both",
      );
      assert(atMs !== undefined || beforeMs === undefined, "Window requires at");
    }
    assert(
      role !== "enter" || atMs === undefined || from !== undefined,
      "enter with at requires from",
    );
    return { afterMs, atMs, beforeMs, from, resumeAtMs };
  },
  signal = (node: Node, role = node.getName(), from?: string): Signal => {
    const sync = role === "sync",
      args = node.getArguments(),
      props = from === undefined ? properties(node) : { ...properties(node), from };
    (sync ? z.tuple([seconds, text]) : idArgs).parse(args);
    const fields = signalFields(node, props, reservedFields[role] ?? []),
      timing = signalTiming(role, props, sync ? args[0] : props.at);
    return signalSchema.parse({
      afterMs: role === "until" ? timing.afterMs : (timing.afterMs ?? defaultWindowMs),
      atMs: timing.atMs,
      beforeMs: timing.beforeMs ?? (role === "until" ? 0 : defaultWindowMs),
      fields,
      from: timing.from,
      kind: args[sync ? 1 : 0],
      resumeAtMs: timing.resumeAtMs,
    });
  },
  enterSignals = (node: Node): Signal[] => {
    const lists = named(node, "from");
    assert(lists.length <= 1, "enter permits one from list");
    const [list] = lists;
    if (list === undefined) {
      return [signal(node)];
    }
    assert(!node.hasProperty("from"), "Specify from as a property or a list, not both");
    shape(list, z.array(text).nonempty(), empty);
    only(list, []);
    const sources = z.array(text).nonempty().parse(list.getArguments());
    assert(new Set(sources).size === sources.length, "Duplicate phase in from list");
    // Expand authoring shorthand once; runtime entry and late-sync rules stay identical.
    return sources.map((from) => signal(node, "enter", from));
  },
  event = (node: Node): TimelineEvent => {
    const [eventId, atMs] = z.tuple([text, seconds]).parse(node.getArguments()),
      props = z
        .strictObject({
          duration: seconds.default(0),
          icon: iconSchema.optional(),
          name: text,
          visible: z.boolean().default(true),
        })
        .parse(properties(node));
    only(node, ["sync"]);
    return {
      atMs,
      authoredAtMs: timelineExpansion.authoring(node)?.relativeMs ?? atMs,
      durationMs: props.duration,
      id: eventId,
      ...(props.icon === undefined ? {} : { icon: props.icon }),
      name: props.name,
      sourceOffset: sourceOffset(node),
      sourceSpan: {
        file: timelineExpansion.authoring(node)?.file ?? "<timeline>",
        start: sourceOffset(node),
        end: timelineExpansion.location(node)?.end.offset ?? sourceOffset(node),
      },
      declarationOrder: timelineExpansion.authoring(node)?.declarationOrder ?? sourceOffset(node),
      shared: timelineExpansion.authoring(node)?.shared ?? false,
      selected: timelineExpansion.authoring(node)?.selected ?? false,
      selectionEndMs:
        timelineExpansion.authoring(node)?.selectionEnd === undefined
          ? undefined
          : Math.round(
              (timelineExpansion.authoring(node)?.selectionEnd ?? 0) * millisecondsPerSecond,
            ),
      syncs: named(node, "sync").map((child) => signal(child)),
      visible: props.visible,
    };
  },
  events = (node: Node) => named(node, "event").map(event),
  scheduleSyncs = (node: Node): ScheduleSync[] =>
    named(node, "sync").map((child) => ({
      sourceOffset: sourceOffset(child),
      signal: signal(child),
    })),
  merge = (node: Node, inLoop: boolean) => {
    shape(node, noArgs, empty);
    only(node, ["when", "event", "sync"]);
    const when = named(node, "when").map((child) => {
      if (inLoop) {
        // Loop bounds must use authored windows, e.g. at=2 before=1 after=1.
        assert(
          ["at", "before", "after"].every((key) => child.getProperty(key) !== undefined),
          "Loop merge requires explicit at, before and after",
        );
      }
      return signal(child, "merge-when");
    });
    assert(when.length > 0, "merge requires a when signal");
    return { events: events(node), syncs: scheduleSyncs(node), when };
  },
  option = (node: Node, readLoop: (child: Node) => Loop): BranchOption => {
    const props = z
        .strictObject({ fallback: z.boolean().default(false) })
        .parse(shape(node, idArgs, z.unknown())),
      when = named(node, "when").map((child) => signal(child)),
      loops = named(node, "loop").map(readLoop);
    only(node, ["when", "requires", "event", "sync", "loop"]);
    assert(when.length > 0, "option requires a when signal");
    assert(
      loops.length === 0 || when.every((item) => item.resumeAtMs === undefined),
      "resume-at is unsupported for an option owning a loop",
    );
    return {
      events: events(node),
      fallback: props.fallback,
      syncs: scheduleSyncs(node),
      id: id(node),
      loops,
      requires: named(node, "requires").map((child) => {
        shape(child, z.tuple([text, text]), empty);
        assert(children(child).length === 0, "requires cannot have children");
        return z.tuple([text, text]).parse(child.getArguments());
      }),
      when,
    };
  },
  branch = (node: Node, inLoop: boolean, readLoop: (child: Node) => Loop): Branch => {
    const props = z
        .strictObject({ close: seconds, open: seconds })
        .parse(shape(node, idArgs, z.unknown())),
      merges = named(node, "merge"),
      options = named(node, "option").map((child) => option(child, readLoop));
    only(node, ["option", "merge"]);
    assert(props.open < props.close, "branch requires open < close");
    assert(options.length >= 2, "branch requires at least two options");
    assert(new Set(options.map((item) => item.id)).size === options.length, "Duplicate option ID");
    assert(merges.length <= 1, "branch permits at most one merge");
    return {
      closeMs: props.close,
      id: id(node),
      merge: merges[0] === undefined ? undefined : merge(merges[0], inLoop),
      openMs: props.open,
      options,
    };
  },
  loop = (node: Node): Loop => {
    const props = z
        .strictObject({
          count: z.int().positive().optional(),
          every: seconds.refine((value) => value > 0),
          start: seconds,
        })
        .parse(shape(node, idArgs, z.unknown())),
      until = named(node, "until").map((child) => signal(child));
    only(node, ["until", "event", "sync", "branch"]);
    return {
      branches: named(node, "branch").map((child) => branch(child, true, loop)),
      count: props.count,
      syncs: scheduleSyncs(node),
      events: events(node),
      everyMs: props.every,
      id: id(node),
      sourceOffset: sourceOffset(node),
      startMs: props.start,
      until,
    };
  },
  sequence = (node: Node) => {
    shape(node, idArgs, empty);
    only(node, ["on", "event", "sync"]);
    const on = named(node, "on").map((child) => {
        for (const field of ["at", "before", "after", "from", "resume-at"]) {
          assert(!child.hasProperty(field), `sequence on does not support ${field}`);
        }
        return signal(child);
      }),
      body = events(node);
    assert(on.length > 0 && body.length > 0, "sequence requires on and event");
    return {
      events: body,
      id: id(node),
      on,
      syncs: named(node, "sync").map((child) => ({
        sourceOffset: sourceOffset(child),
        signal: signal(child),
      })),
    };
  },
  phaseAfter = (node: Node) => {
    const [atMs] = z
      .tuple([seconds.refine((value) => value > 0, "Phase delay must be positive")])
      .parse(node.getArguments());
    const { from } = z.strictObject({ from: text }).parse(properties(node));
    only(node, []);
    return { atMs, from };
  },
  shiftProperty = (node: Node, key: string, offsetMs: number) => {
    const value = node.getProperty(key);
    if (value !== undefined) {
      node.setProperty(key, (seconds.parse(value) + offsetMs) / millisecondsPerSecond);
    }
  },
  shiftArgument = (node: Node, index: number, offsetMs: number) => {
    const entry = node.getArgumentEntries()[index];
    assert(entry !== undefined, `Missing time in ${node.getName()}`);
    if (entry !== undefined) {
      entry.setValue((seconds.parse(entry.getValue()) + offsetMs) / millisecondsPerSecond);
    }
  },
  shiftScheduledNode = (node: Node, offsetMs: number) => {
    switch (node.getName()) {
      case "event": {
        shiftArgument(node, 1, offsetMs);
        for (const sync of named(node, "sync")) {
          shiftArgument(sync, 0, offsetMs);
        }
        break;
      }
      case "sync": {
        shiftArgument(node, 0, offsetMs);
        break;
      }
      case "branch": {
        shiftProperty(node, "open", offsetMs);
        shiftProperty(node, "close", offsetMs);
        for (const choice of [...named(node, "option"), ...named(node, "merge")]) {
          for (const when of named(choice, "when")) {
            shiftProperty(when, "at", offsetMs);
          }
        }
        break;
      }
      case "loop": {
        shiftProperty(node, "start", offsetMs);
        for (const until of named(node, "until")) {
          shiftProperty(until, "at", offsetMs);
        }
        break;
      }
      default: {
        throw new Error(`Unsupported scheduled sequence child: ${node.getName()}`);
      }
    }
    return node;
  },
  expandScheduledSequences = (node: Node) => {
    const sequences = named(node, "sequence");
    assert(
      new Set(sequences.map(id)).size === sequences.length,
      `Duplicate sequence ID in phase ${id(node)}`,
    );
    if (node.children === null) {
      return;
    }
    // These parser-owned nodes retain their source locations for mixed sync precedence.
    node.children.nodes = children(node).flatMap((child) => {
      if (child.getName() !== "sequence" || !child.hasProperty("at")) {
        return [child];
      }
      const { at } = z.strictObject({ at: seconds }).parse(shape(child, idArgs, z.unknown()));
      assert(children(child).length > 0, "Scheduled sequence requires a body");
      return children(child).map((part) => shiftScheduledNode(part, at));
    });
  },
  phase = (node: Node) => {
    shape(node, idArgs, empty);
    expandScheduledSequences(node);
    only(node, ["enter", "after", "sync", "event", "branch", "loop", "sequence"]);
    const enter = named(node, "enter").flatMap(enterSignals),
      after = named(node, "after").map(phaseAfter),
      sequences = named(node, "sequence").map(sequence);
    assert(
      enter.length > 0 || after.length > 0,
      "phase requires an enter signal or after transition",
    );
    assert(
      new Set(sequences.map((item) => item.id)).size === sequences.length,
      `Duplicate sequence ID in phase ${id(node)}`,
    );
    return {
      after,
      branches: named(node, "branch").map((child) => branch(child, false, loop)),
      enter,
      events: events(node),
      id: id(node),
      loops: named(node, "loop").map(loop),
      sequences,
      syncs: named(node, "sync").map((child) => ({
        sourceOffset: sourceOffset(child),
        signal: signal(child),
      })),
    };
  },
  literalOverlap = (left: Signal, right: Signal) => {
    if (
      left.kind !== right.kind ||
      [...Object.values(left.fields), ...Object.values(right.fields)].some(
        (field) => field.kind === "regex",
      )
    ) {
      return false;
    }
    return Object.entries(left.fields).every(([key, field]) => {
      const other = Object.hasOwn(right.fields, key) ? right.fields[key] : undefined;
      return other === undefined || field.values.some((value) => other.values.includes(value));
    });
  },
  fieldAccepts = (field: Signal["fields"][string], value: string) =>
    field.kind === "literal"
      ? field.values.includes(value)
      : field.values.some((pattern) =>
          new RegExp(`^(?:${pattern})(?![\\s\\S])`, field.ignoreCase === true ? "i" : "").test(
            value,
          ),
        ),
  signalsMayOverlap = (left: Signal, right: Signal) =>
    left.kind === right.kind &&
    Object.entries(left.fields).every(([key, field]) => {
      const other = Object.hasOwn(right.fields, key) ? right.fields[key] : undefined;
      if (other === undefined) {
        return true;
      }
      if (field.kind === "literal") {
        return field.values.some((value) => fieldAccepts(other, value));
      }
      if (other.kind === "literal") {
        return other.values.some((value) => fieldAccepts(field, value));
      }
      // Two regexes may intersect; a different literal field can still prove the signals disjoint.
      return true;
    }),
  optionOverlap = (left: Signal, right: Signal, item?: Branch) => {
    const lower = (value: Signal) => (value.atMs ?? 0) - value.beforeMs,
      upper = (value: Signal) => {
        if (value.atMs === undefined) {
          return Number.POSITIVE_INFINITY;
        }
        return value.atMs + (value.afterMs ?? Number.POSITIVE_INFINITY);
      };
    return (
      Math.max(item?.openMs ?? 0, lower(left), lower(right)) <
        Math.min(item?.closeMs ?? Number.POSITIVE_INFINITY, upper(left), upper(right)) &&
      literalOverlap(left, right)
    );
  },
  checkOptionCollisions = (item: Branch) => {
    for (const [index, left] of item.options.entries()) {
      for (const [signalIndex, entry] of left.when.entries()) {
        assert(
          !left.when
            .slice(signalIndex + 1)
            .some(
              (other) => entry.resumeAtMs !== other.resumeAtMs && optionOverlap(entry, other, item),
            ),
          `Conflicting entry offsets for option ${left.id}`,
        );
      }
      for (const right of item.options.slice(index + 1)) {
        // As in btimeline, equally gated options need distinct discriminators even outside the branch window.
        const leftRequires = new Set(left.requires.map((pair) => JSON.stringify(pair))),
          rightRequires = new Set(right.requires.map((pair) => JSON.stringify(pair))),
          sameRequires =
            leftRequires.size === rightRequires.size &&
            [...leftRequires].every((key) => rightRequires.has(key));
        assert(
          !sameRequires ||
            !left.when.some((leftSignal) =>
              right.when.some((rightSignal) => optionOverlap(leftSignal, rightSignal)),
            ),
          `Conflicting options in ${item.id}: ${left.id}/${right.id}`,
        );
      }
    }
  },
  lifecycleRoles = ["start", "wipe", "boss-complete", "finish", "zone-exit"] as const,
  checkPhaseReentry = (item: ReturnType<typeof phase>, lateSyncs: readonly Signal[]) => {
    const repeats = item.enter.filter((entry) => entry.from === item.id);
    for (const entry of repeats) {
      assert(
        entry.atMs !== undefined && entry.atMs > entry.beforeMs,
        "Self entry requires a window strictly after the new execution origin",
      );
    }
    for (const entry of item.enter) {
      const checkpoint = entry.resumeAtMs;
      if (checkpoint !== undefined) {
        assert(
          !repeats.some(
            (next) =>
              next.atMs !== undefined &&
              checkpoint >= next.atMs - next.beforeMs &&
              (next.afterMs === undefined || checkpoint < next.atMs + next.afterMs) &&
              signalsMayOverlap(entry, next),
          ),
          "Entry checkpoint overlaps a matching reentry window",
        );
      }
    }
    for (const anchor of lateSyncs) {
      const firstOpening = Math.min(
        ...repeats
          .filter((entry) => signalsMayOverlap(anchor, entry))
          .map((entry) => (entry.atMs ?? 0) - entry.beforeMs),
      );
      assert(
        anchor.afterMs !== undefined && anchor.afterMs <= firstOpening,
        "Late self entry correction overlaps the next execution entry window",
      );
    }
  },
  compileTimedPhases = (phases: readonly ReturnType<typeof phase>[]) => {
    const ids = new Set(phases.map((item) => item.id));
    const transitions = new Map<string, ScheduledPhase>();
    for (const [phaseIndex, item] of phases.entries()) {
      for (const transition of item.after) {
        assert(ids.has(transition.from), `Unknown phase: ${transition.from}`);
        assert(
          !transitions.has(transition.from),
          `Duplicate timed transition from phase: ${transition.from}`,
        );
        const entrySyncs = item.enter
          .filter(
            (entry) =>
              entry.from === transition.from &&
              entry.atMs === transition.atMs &&
              (entry.resumeAtMs ?? 0) === 0,
          )
          .map((entry) => Object.assign({}, entry, { atMs: 0, beforeMs: 0 }));
        transitions.set(transition.from, { phaseIndex, afterMs: transition.atMs, entrySyncs });
      }
      const timer = transitions.get(item.id);
      checkPhaseReentry(item, timer?.phaseIndex === phaseIndex ? timer.entrySyncs : []);
    }
    return Object.fromEntries(transitions);
  },
  // Keep document-wide identity and reference validation in a single local pass.
  checkSyncs = (
    items: readonly ScheduleSync[],
    latestMs: number,
    everyMs: number | undefined,
    exclusiveLatest = false,
  ) => {
    if (everyMs === undefined) {
      return;
    }
    for (const { signal: anchor } of items) {
      assert(
        anchor.atMs !== undefined &&
          (exclusiveLatest ? latestMs + anchor.atMs <= everyMs : latestMs + anchor.atMs < everyMs),
        "Sync crosses the iteration boundary",
      );
    }
  },
  validate = (document: {
    readonly events: readonly TimelineEvent[];
    readonly lifecycle: Readonly<Record<string, readonly Signal[]>>;
    readonly phases: readonly ReturnType<typeof phase>[];
  }) => {
    const sharedDefinitions = new Map<string, number>(),
      ids = new Map<string, Set<string>>(),
      branches = new Map<string, Branch>(),
      phaseIds = new Set(document.phases.map((item) => item.id)),
      resolvedBranches = new Set<string>(),
      unique = (kind: string, value: string) => {
        const seen = ids.get(kind) ?? new Set<string>();
        assert(!seen.has(value), `Duplicate ${kind} ID: ${value}`);
        seen.add(value);
        ids.set(kind, seen);
      },
      checkEvents = (
        items: readonly TimelineEvent[],
        latestMs = 0,
        everyMs?: number,
        exclusiveLatest = false,
      ) => {
        for (const item of items) {
          if (item.shared && sharedDefinitions.get(item.id) === item.sourceOffset) {
            continue;
          }
          unique("event", item.id);
          if (item.shared) {
            sharedDefinitions.set(item.id, item.sourceOffset);
          }
          if (everyMs !== undefined) {
            assert(
              exclusiveLatest ? latestMs + item.atMs <= everyMs : latestMs + item.atMs < everyMs,
              `Event ${item.id} crosses the iteration boundary`,
            );
            for (const sync of item.syncs) {
              assert(
                sync.atMs !== undefined &&
                  (exclusiveLatest
                    ? latestMs + sync.atMs <= everyMs
                    : latestMs + sync.atMs < everyMs),
                `Sync in ${item.id} crosses the iteration boundary`,
              );
            }
          }
        }
      },
      // Include the latest possible selection when proving loop bounds.
      checkBranch = (item: Branch, visitLoop: (loop: Loop) => void, everyMs?: number) => {
        unique("branch", item.id);
        branches.set(item.id, item);
        checkOptionCollisions(item);
        assert(
          everyMs === undefined || item.closeMs <= everyMs,
          `Branch ${item.id} crosses the iteration boundary`,
        );
        for (const choice of item.options) {
          // Selection can approach close at input precision; validate against that exclusive supremum.
          checkEvents(choice.events, item.closeMs, everyMs, true);
          checkSyncs(choice.syncs, item.closeMs, everyMs, true);
          assert(
            everyMs === undefined || choice.loops.length === 0,
            "Nested loops are unsupported",
          );
          for (const child of choice.loops) {
            visitLoop(child);
          }
        }
        if (item.merge !== undefined) {
          let latestMs = 0;
          if (everyMs !== undefined) {
            for (const when of item.merge.when) {
              assert(
                when.atMs !== undefined && when.afterMs !== undefined,
                "Loop merge requires a finite window",
              );
              latestMs = Math.max(latestMs, (when.atMs ?? 0) + (when.afterMs ?? 0));
            }
          }
          checkEvents(item.merge.events, latestMs, everyMs, true);
          checkSyncs(item.merge.syncs, latestMs, everyMs, true);
        }
      },
      checkLoop = (item: Loop) => {
        unique("loop", item.id);
        checkEvents(item.events, 0, item.everyMs);
        checkSyncs(item.syncs, 0, item.everyMs);
        for (const child of item.branches) {
          checkBranch(child, checkLoop, item.everyMs);
        }
      };
    checkEvents(document.events);
    for (const completion of document.lifecycle["boss-complete"] ?? []) {
      assert(
        completion.from === undefined || phaseIds.has(completion.from),
        `Unknown phase: ${completion.from ?? ""}`,
      );
    }
    const scheduledPhases = compileTimedPhases(document.phases);
    for (const item of document.phases) {
      unique("phase", item.id);
      for (const enter of item.enter) {
        assert(
          enter.from === undefined || phaseIds.has(enter.from),
          `Unknown phase: ${enter.from ?? ""}`,
        );
      }
      checkEvents(item.events);
      for (const child of item.sequences) {
        checkEvents(child.events);
      }
      for (const child of item.branches) {
        checkBranch(child, checkLoop);
      }
      for (const child of item.loops) {
        checkLoop(child);
      }
    }
    // Resolve after collecting all IDs so forward references also work.
    const visit = (branchId: string, path: ReadonlySet<string>) => {
      assert(!path.has(branchId), `Cyclic requires: ${branchId}`);
      if (resolvedBranches.has(branchId)) {
        return;
      }
      const item = branches.get(branchId);
      if (item === undefined) {
        throw new Error(`Unknown branch: ${branchId}`);
      }
      for (const choice of item.options) {
        const required = new Map<string, string>();
        for (const [requiredBranch, requiredOption] of choice.requires) {
          assert(requiredBranch !== branchId, "An option cannot require its own branch");
          assert(
            branches
              .get(requiredBranch)
              ?.options.some((candidate) => candidate.id === requiredOption) === true,
            `Unknown requires: ${requiredBranch}/${requiredOption}`,
          );
          assert(
            !required.has(requiredBranch) || required.get(requiredBranch) === requiredOption,
            "Contradictory requires",
          );
          required.set(requiredBranch, requiredOption);
          visit(requiredBranch, new Set([...path, branchId]));
        }
      }
      resolvedBranches.add(branchId);
    };
    for (const branchId of branches.keys()) {
      visit(branchId, new Set());
    }
    return scheduledPhases;
  },
  unchecked = [
    "Static signal collisions outside same-prerequisite literal options, and simultaneous loop bodies",
    "Observation-dependent bounds, transitions, clocks and occurrence execution",
    "ACT signal availability and ECMAScript regex equivalence with btimeline's regress engine",
  ] as const,
  read = (source: string, transform?: (root: Node) => void, file?: string) => {
    const roots = timelineExpansion.read(source, transform, file).nodes,
      [root] = roots;
    assert(roots.length === 1 && root?.getName() === "timeline", "Expected one timeline root");
    if (root === undefined) {
      throw new Error("Expected one timeline root");
    }
    shape(root, z.tuple([z.literal(2), text]), empty);
    only(root, [...lifecycleRoles, "event", "sync", "phase"]);
    // Construct the document only after validating the versioned root.
    const document = {
      choices: timelineExpansion.choices(root),
      events: events(root),
      syncs: named(root, "sync").map((child) => ({
        sourceOffset: sourceOffset(child),
        signal: signal(child),
      })),
      lifecycle: Object.fromEntries(
        lifecycleRoles.map((role) => [role, named(root, role).map((child) => signal(child))]),
      ),
      name: text.parse(root.getArguments()[1]),
      phases: named(root, "phase").map(phase),
      version: 2 as const,
    };
    return { ...document, scheduledPhases: validate(document) };
  };

class CompiledTimeline {
  public readonly plan: ReturnType<typeof read>;
  public constructor(
    public readonly source: string,
    transform?: (root: Node) => void,
    file?: string,
  ) {
    this.plan = freeze(read(source, transform, file), true);
    Object.freeze(this);
  }
}

function readTimeline(source: string | CompiledTimeline): ReturnType<typeof read> {
  return typeof source === "string" ? read(source) : source.plan;
}

const timelineDocument = { defaultWindowMs, read: readTimeline, unchecked };

export { timelineDocument, CompiledTimeline };

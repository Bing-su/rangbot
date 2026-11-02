/* oxlint-disable no-ternary -- Zero/one counts and conditional defaults mirror the KDL grammar. */
import { getLocation, parse } from "@bgotink/kdl";
// Keep syntax types separate so importing the contract has no parser side effects.
import type { Node } from "@bgotink/kdl";
import { z } from "zod";

interface BranchOption {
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
    | { readonly when: readonly Signal[]; readonly events: readonly TimelineEvent[] }
    | undefined;
}
interface Loop {
  readonly sourceOffset: number;
  readonly id: string;
  readonly startMs: number;
  readonly everyMs: number;
  readonly until: readonly Signal[];
  readonly events: readonly TimelineEvent[];
  readonly branches: readonly Branch[];
  readonly onExit: readonly TimelineEvent[];
}
type Signal = z.infer<typeof signalSchema>;
type TimelineEvent = z.infer<typeof eventSchema>;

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
    z.strictObject({ kind: z.literal("regex"), values: valuesSchema }),
  ]),
  signalSchema = z.strictObject({
    afterMs: milliseconds.optional(),
    atMs: milliseconds.optional(),
    beforeMs: milliseconds,
    // Validate as a map so fields such as __proto__ cannot be silently discarded.
    // oxlint-disable-next-line unicorn/no-array-method-this-argument
    fields: z.map(text, conditionSchema).transform((value) => Object.fromEntries(value)),
    from: text.optional(),
    kind: text,
  }),
  eventSchema = z.strictObject({
    atMs: milliseconds,
    durationMs: milliseconds,
    id: text,
    name: text,
    sourceOffset: z.number().int().nonnegative(),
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
    z.number().int().nonnegative().parse(getLocation(node)?.start.offset),
  reservedFields: Readonly<Record<string, readonly string[]>> = {
    enter: ["at", "before", "after", "from"],
    "merge-when": ["at", "before", "after"],
    sync: ["before", "after"],
    until: ["at", "before", "after"],
  },
  // Validate a signal as one grammar production to keep its role-specific defaults together.
  // oxlint-disable-next-line max-statements
  signal = (node: Node, role = node.getName()): Signal => {
    const sync = role === "sync",
      timed = ["sync", "enter", "merge-when", "until"].includes(role),
      reserved = reservedFields[role] ?? [],
      args = node.getArguments(),
      props = properties(node),
      fields = new Map<string, z.infer<typeof conditionSchema>>();
    (sync ? z.tuple([seconds, text]) : idArgs).parse(args);
    for (const [key, value] of Object.entries(props)) {
      if (!reserved.includes(key)) {
        fields.set(key, { kind: "literal", values: [z.string().parse(value)] });
      }
    }
    only(node, ["field", "regex"]);
    for (const child of children(node)) {
      shape(child, z.array(z.string()).min(2), empty);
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
        fields.set(fieldName, { kind: "regex", values });
      } else {
        fields.set(fieldName, { kind: "literal", values });
      }
    }
    // Read timing only after checking duplicate field names.
    // oxlint-disable-next-line one-var
    const authoredAt = sync ? args[0] : props.at,
      atMs = timed && authoredAt !== undefined ? seconds.parse(authoredAt) : undefined,
      beforeMs = timed && props.before !== undefined ? seconds.parse(props.before) : undefined,
      afterMs = timed && props.after !== undefined ? seconds.parse(props.after) : undefined,
      from = role === "enter" && props.from !== undefined ? text.parse(props.from) : undefined;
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
    return signalSchema.parse({
      afterMs: role === "until" ? afterMs : (afterMs ?? defaultWindowMs),
      atMs,
      beforeMs: beforeMs ?? (role === "until" ? 0 : defaultWindowMs),
      fields,
      from,
      kind: args[sync ? 1 : 0],
    });
  },
  event = (node: Node): TimelineEvent => {
    const [eventId, atMs] = z.tuple([text, seconds]).parse(node.getArguments()),
      props = z
        .strictObject({
          duration: seconds.default(0),
          name: text,
          visible: z.boolean().default(true),
        })
        .parse(properties(node));
    only(node, ["sync"]);
    return {
      atMs,
      durationMs: props.duration,
      id: eventId,
      name: props.name,
      sourceOffset: sourceOffset(node),
      syncs: named(node, "sync").map((child) => signal(child)),
      visible: props.visible,
    };
  },
  events = (node: Node) => named(node, "event").map(event),
  merge = (node: Node, inLoop: boolean) => {
    shape(node, noArgs, empty);
    only(node, ["when", "event"]);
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
    return { events: events(node), when };
  },
  option = (node: Node): BranchOption => {
    shape(node, idArgs, empty);
    only(node, ["when", "requires", "event", "loop"]);
    const when = named(node, "when").map((child) => signal(child));
    assert(when.length > 0, "option requires a when signal");
    return {
      events: events(node),
      id: id(node),
      loops: named(node, "loop").map(loop),
      requires: named(node, "requires").map((child) => {
        shape(child, z.tuple([text, text]), empty);
        assert(children(child).length === 0, "requires cannot have children");
        return z.tuple([text, text]).parse(child.getArguments());
      }),
      when,
    };
  },
  branch = (node: Node, inLoop: boolean): Branch => {
    const props = z
        .strictObject({ close: seconds, open: seconds })
        .parse(shape(node, idArgs, z.unknown())),
      merges = named(node, "merge"),
      options = named(node, "option").map(option);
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
        .strictObject({ every: seconds.refine((value) => value > 0), start: seconds })
        .parse(shape(node, idArgs, z.unknown())),
      exits = named(node, "on-exit"),
      until = named(node, "until").map((child) => signal(child));
    only(node, ["until", "event", "branch", "on-exit"]);
    assert(exits.length <= 1, "loop permits at most one on-exit");
    assert(exits.length === 0 || until.length > 0, "on-exit requires until");
    for (const exit of exits) {
      shape(exit, noArgs, empty);
      only(exit, ["event"]);
    }
    return {
      branches: named(node, "branch").map((child) => branch(child, true)),
      events: events(node),
      everyMs: props.every,
      id: id(node),
      onExit: exits.flatMap(events),
      sourceOffset: sourceOffset(node),
      startMs: props.start,
      until,
    };
  },
  phase = (node: Node) => {
    shape(node, idArgs, empty);
    only(node, ["enter", "event", "branch", "loop"]);
    const enter = named(node, "enter").map((child) => signal(child));
    assert(enter.length > 0, "phase requires an enter signal");
    return {
      branches: named(node, "branch").map((child) => branch(child, false)),
      enter,
      events: events(node),
      id: id(node),
      loops: named(node, "loop").map(loop),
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
  checkOptionCollisions = (item: Branch) => {
    for (const [index, left] of item.options.entries()) {
      for (const right of item.options.slice(index + 1)) {
        const leftRequires = new Set(left.requires.map((pair) => JSON.stringify(pair))),
          rightRequires = new Set(right.requires.map((pair) => JSON.stringify(pair))),
          sameRequires =
            leftRequires.size === rightRequires.size &&
            [...leftRequires].every((key) => rightRequires.has(key));
        assert(
          !sameRequires ||
            !left.when.some((leftSignal) =>
              right.when.some((rightSignal) => literalOverlap(leftSignal, rightSignal)),
            ),
          `Conflicting options in ${item.id}: ${left.id}/${right.id}`,
        );
      }
    }
  },
  lifecycleRoles = ["start", "wipe", "boss-complete", "finish", "zone-exit"] as const,
  read = (source: string) => {
    const roots = parse(source, { storeLocations: true }).nodes,
      [root] = roots;
    assert(roots.length === 1 && root?.getName() === "timeline", "Expected one timeline root");
    if (root === undefined) {
      throw new Error("Expected one timeline root");
    }
    shape(root, z.tuple([z.literal(1), text]), empty);
    only(root, [...lifecycleRoles, "event", "phase"]);
    // Construct the document only after validating the versioned root.
    // oxlint-disable-next-line one-var
    const document = {
      events: events(root),
      lifecycle: Object.fromEntries(
        lifecycleRoles.map((role) => [role, named(root, role).map((child) => signal(child))]),
      ),
      name: text.parse(root.getArguments()[1]),
      phases: named(root, "phase").map(phase),
      version: 1 as const,
    };
    validate(document);
    return document;
  },
  // Keep document-wide identity and reference validation in a single local pass.
  // oxlint-disable-next-line max-statements
  validate = (document: {
    readonly events: readonly TimelineEvent[];
    readonly phases: readonly ReturnType<typeof phase>[];
  }) => {
    const ids = new Map<string, Set<string>>(),
      branches = new Map<string, Branch>(),
      phaseIds = new Set(document.phases.map((item) => item.id)),
      resolvedBranches = new Set<string>(),
      unique = (kind: string, value: string) => {
        const seen = ids.get(kind) ?? new Set<string>();
        assert(!seen.has(value), `Duplicate ${kind} ID: ${value}`);
        seen.add(value);
        ids.set(kind, seen);
      },
      checkEvents = (items: readonly TimelineEvent[], latestMs = 0, everyMs?: number) => {
        for (const item of items) {
          unique("event", item.id);
          if (everyMs !== undefined) {
            assert(
              latestMs + item.atMs < everyMs,
              `Event ${item.id} crosses the iteration boundary`,
            );
            for (const sync of item.syncs) {
              assert(
                sync.atMs !== undefined && latestMs + sync.atMs < everyMs,
                `Sync in ${item.id} crosses the iteration boundary`,
              );
            }
          }
        }
      },
      // Include the latest possible selection when proving loop bounds.
      // oxlint-disable-next-line max-statements
      checkBranch = (item: Branch, everyMs?: number) => {
        unique("branch", item.id);
        branches.set(item.id, item);
        checkOptionCollisions(item);
        assert(
          everyMs === undefined || item.closeMs <= everyMs,
          `Branch ${item.id} crosses the iteration boundary`,
        );
        for (const choice of item.options) {
          // Selection is half-open: e.g. close=2.0 permits a latest selection at 1.9.
          checkEvents(
            choice.events,
            item.closeMs - millisecondsPerSecond / ticksPerSecond,
            everyMs,
          );
          assert(
            everyMs === undefined || choice.loops.length === 0,
            "Nested loops are unsupported",
          );
          choice.loops.forEach(checkLoop);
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
          checkEvents(item.merge.events, latestMs, everyMs);
        }
      },
      checkLoop = (item: Loop) => {
        unique("loop", item.id);
        checkEvents(item.events, 0, item.everyMs);
        item.branches.forEach((child) => checkBranch(child, item.everyMs));
        checkEvents(item.onExit);
      };
    checkEvents(document.events);
    for (const item of document.phases) {
      unique("phase", item.id);
      for (const enter of item.enter) {
        assert(
          enter.from === undefined || phaseIds.has(enter.from),
          `Unknown phase: ${enter.from ?? ""}`,
        );
      }
      checkEvents(item.events);
      item.branches.forEach((child) => checkBranch(child));
      item.loops.forEach(checkLoop);
    }
    // Resolve after collecting all IDs so forward references also work.
    // oxlint-disable-next-line one-var, max-statements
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
  },
  unchecked = [
    "Static signal collisions outside same-prerequisite literal options, and simultaneous loop bodies",
    "Observation-dependent bounds, transitions, clocks and occurrence execution",
    "ACT signal availability and ECMAScript regex equivalence with btimeline's regress engine",
  ] as const,
  timelineDocument = { read, unchecked };

export default timelineDocument;

import { hexLiteralSchema } from "$src/engine/log/hex-field";
import { logEvent } from "$src/engine/log/log-event";

/* oxlint-disable anti-slop/no-shape-in-symbol-names -- Reuse the Zod fields used by log matching. */
const fields = {
  abilityId: logEvent.cast.shape.abilityId,
  count: logEvent.gainsEffect.shape.count,
  flags: logEvent.mapEffect.shape.flags,
  location: logEvent.mapEffect.shape.location,
  markerId: logEvent.headMarker.shape.markerId,
};
/* oxlint-enable anti-slop/no-shape-in-symbol-names */
type Entry<Value> = readonly [string, Value];
type MatchTable<Value> = {
  readonly keys: readonly [string, ...string[]];
  get(key: string): Value | undefined;
};

export function matchTable<const Value>(
  field: keyof typeof fields,
  [first, ...rest]: readonly [Entry<Value>, ...Entry<Value>[]],
): MatchTable<Value> {
  const schema = hexLiteralSchema(fields[field]);
  const prepare = ([key, value]: Entry<Value>) => [schema.parse(key), value] as const;
  const initial = prepare(first);
  const others = rest.map(prepare);
  const values = new Map([initial]);
  for (const [key, value] of others) {
    if (values.has(key)) {
      throw new Error(`Duplicate ${field} in matchTable: ${key}`);
    }
    values.set(key, value);
  }
  return {
    keys: [initial[0], ...others.map(([key]) => key)] as const,
    get(key: string): Value | undefined {
      const parsed = schema.safeParse(key);
      return parsed.success ? values.get(parsed.data) : undefined;
    },
  };
}

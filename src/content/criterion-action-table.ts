import { matchTable } from "./match-table";

type Entry<Value> = readonly [ids: readonly [normal: string, savage: string], value: Value];

export function criterionActionMap<const Id extends string>(
  pairs: Readonly<Record<Id, string>>,
): (savage: boolean) => (normal: Id) => string {
  return (savage) => (normal) => {
    if (!Object.hasOwn(pairs, normal)) {
      throw new Error(`Missing Criterion action pair for ${normal}`);
    }
    return savage ? pairs[normal] : normal;
  };
}

export function criterionActionTable<const Value>(
  savage: boolean,
  [first, ...others]: readonly [Entry<Value>, ...Entry<Value>[]],
): ReturnType<typeof matchTable<Value>> {
  const select = ([ids, value]: Entry<Value>) => [ids[savage ? 1 : 0], value] as const;
  return matchTable("abilityId", [select(first), ...others.map(select)]);
}

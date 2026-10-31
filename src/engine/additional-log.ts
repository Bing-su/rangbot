/* oxlint-disable no-magic-numbers -- Numeric positions are defined by the ACT network record format. */
import { z } from "zod";

const id = z.string().regex(/^[0-9a-f]+$/i),
  checksum = z.string().regex(/^(?:[0-9a-f]{16}|[0-9a-f]{32})$/i),
  count = z.string().regex(/^\d+$/).transform(Number).pipe(z.number().int().nonnegative()),
  base = { time: z.iso.datetime({ offset: true }) },
  player = z.strictObject({
    ...base,
    kind: z.literal("player"),
    name: z.string().max(128),
    playerId: id,
  }),
  parsedPlayer = player.extend({
    time: z.string().regex(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/),
  }),
  playerStats = z.strictObject({
    ...base,
    job: count.pipe(z.number().max(255)),
    kind: z.literal("playerStats"),
  }),
  parsedPlayerStats = playerStats.extend({
    time: z.string().regex(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/),
  }),
  gameLog = z.strictObject({ ...base, code: id, kind: z.literal("gameLog"), text: z.string() }),
  marker = z.strictObject({
    ...base,
    kind: z.literal("headMarker"),
    markerId: id,
    target: z.string(),
    targetId: id,
  }),
  parsedMarker = marker.extend({
    time: z.string().regex(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/),
  }),
  ability = z.strictObject({
    ...base,
    ability: z.string(),
    abilityId: id,
    actionSequence: id,
    kind: z.literal("ability"),
    source: z.string(),
    sourceId: id,
    target: z.string(),
    targetCount: count,
    targetId: id,
    targetIndex: count,
  }),
  parsedAbility = ability.extend({
    time: z.string().regex(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/),
  }),
  event = z.discriminatedUnion("kind", [player, playerStats, marker, ability, gameLog]);

type AdditionalResult = { kind: "event"; event: z.output<typeof event> } | { kind: "invalid" };

// Parse the supported record variants before validating their shared boundary.
// oxlint-disable-next-line one-var, max-statements
const parse = (line: string): AdditionalResult => {
    const fields = line.split("|"),
      [type, time] = fields,
      validChecksum = checksum.safeParse(fields.at(-1)).success;
    if (!validChecksum) {
      return { kind: "invalid" };
    }
    let raw: unknown = undefined;
    if (type === "00" && fields.length === 6) {
      raw = { code: fields[2], kind: "gameLog", text: fields[4], time };
    } else if (type === "02" && fields.length === 5) {
      raw = { kind: "player", name: fields[3], playerId: fields[2], time };
    } else if (type === "12" && fields.length === 21) {
      raw = { job: fields[2], kind: "playerStats", time };
    } else if (type === "27" && fields.length >= 9) {
      raw = {
        kind: "headMarker",
        markerId: fields[6],
        target: fields[3],
        targetId: fields[2],
        time,
      };
    } else if ((type === "21" || type === "22") && fields.length >= 48) {
      raw = {
        ability: fields[5],
        abilityId: fields[4],
        actionSequence: fields[44],
        kind: "ability",
        source: fields[3],
        sourceId: fields[2],
        target: fields[7],
        targetCount: fields[46],
        targetId: fields[6],
        targetIndex: fields[45],
        time,
      };
    }
    // The variant must be selected before schema validation.
    // oxlint-disable-next-line one-var
    const parsed = event.safeParse(raw);
    if (!parsed.success) {
      return { kind: "invalid" };
    }
    return { event: parsed.data, kind: "event" };
  },
  parseAbility = (input: unknown): AdditionalResult => {
    const result = parsedAbility.safeParse(input);
    if (!result.success) {
      return { kind: "invalid" };
    }
    return { event: result.data, kind: "event" };
  },
  parsePlayerStats = (input: unknown) => {
    const result = parsedPlayerStats.safeParse(input);
    if (!result.success) {
      return { kind: "invalid" as const };
    }
    return { event: result.data, kind: "event" as const };
  },
  parsePlayer = (input: unknown) => {
    const result = parsedPlayer.safeParse(input);
    if (!result.success) {
      return { kind: "invalid" as const };
    }
    return { event: result.data, kind: "event" as const };
  },
  parseMarker = (input: unknown) => {
    const result = parsedMarker.safeParse(input);
    if (!result.success) {
      return { kind: "invalid" as const };
    }
    return { event: result.data, kind: "event" as const };
  },
  additionalLog = { parse, parseAbility, parseMarker, parsePlayer, parsePlayerStats };

export default additionalLog;

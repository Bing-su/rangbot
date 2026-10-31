import { z } from "zod";

import additionalLog from "./additional-log";
import partyLog from "./party-log";

const timestamp = String.raw`\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]`,
  zonePattern = new RegExp(
    `^(?<time>${timestamp}) Territory 01:(?<zoneId>[0-9a-fA-F]+):(?<name>.*)$`,
  ),
  castPattern = new RegExp(
    `^(?<time>${timestamp}) StartsCasting 14:(?<sourceId>[0-9a-fA-F]+):(?<source>[^:]*):(?<abilityId>[0-9a-fA-F]+):(?<ability>(?:[^:]|: )*?):(?<targetId>[0-9a-fA-F]+):(?<target>[^:]*):(?<castSeconds>[^:]+):[^:]*:[^:]*:[^:]*:[^:]*(?:$|:)`,
  ),
  echoPattern = new RegExp(
    `^(?<time>${timestamp}) ChatLog 00:(?<code>[0-9a-fA-F]+):[^:]*:(?<text>.*)$`,
  ),
  playerStatsPattern = new RegExp(
    `^(?<time>${timestamp}) PlayerStats 0C:(?<job>[^:]+)(?::[^:]*){17}(?:$|:)`,
  ),
  playerPattern = new RegExp(
    `^(?<time>${timestamp}) ChangePrimaryPlayer 02:(?<playerId>[0-9a-fA-F]+):(?<name>[^:]*)(?:$|:)`,
  ),
  markerPattern = new RegExp(
    `^(?<time>${timestamp}) TargetIcon 1B:(?<targetId>[0-9a-fA-F]+):(?<target>[^:]*):[^:]*:[^:]*:(?<markerId>[0-9a-fA-F]+)(?::[^:]*){3}(?:$|:)`,
  ),
  abilityPattern = new RegExp(
    `^(?<time>${timestamp}) (?:ActionEffect 15|AOEActionEffect 16):(?<sourceId>[0-9a-fA-F]+):(?<source>[^:]*):(?<abilityId>[0-9a-fA-F]+):(?<ability>(?:[^:]|: )*?):(?<targetId>[0-9a-fA-F]+):(?<target>[^:]*)(?::[^:]*){36}:(?<actionSequence>[^:]*):(?<targetIndex>[^:]*):(?<targetCount>[^:]*)(?:$|:)`,
  ),
  duration = z
    .string()
    .regex(/^\d+(?:\.\d+)?$/)
    .transform(Number)
    .pipe(z.number().finite()),
  networkTimestamp = z.iso.datetime({ offset: true }),
  networkId = z.string().regex(/^[0-9a-f]+$/i),
  networkChecksum = z.string().regex(/^(?:[0-9a-f]{16}|[0-9a-f]{32})$/i),
  networkZone = z.tuple([
    z.literal("01"),
    networkTimestamp,
    networkId,
    z.string(),
    networkChecksum,
  ]),
  networkCast = z.tuple([
    z.literal("20"),
    networkTimestamp,
    networkId,
    z.string(),
    networkId,
    z.string(),
    networkId,
    z.string(),
    z.string(),
    z.string(),
    z.string(),
    z.string(),
    z.string(),
    networkChecksum,
  ]),
  eventSchema = z.discriminatedUnion("kind", [
    z.object({ kind: z.literal("zone"), name: z.string(), time: z.string(), zoneId: z.string() }),
    z.object({
      ability: z.string(),
      abilityId: z.string(),
      castSeconds: duration,
      kind: z.literal("cast"),
      source: z.string(),
      sourceId: z.string(),
      target: z.string(),
      targetId: z.string(),
      time: z.string(),
    }),
  ]);

type ParsedEvent = z.output<typeof eventSchema>;
type ParseResult =
  | { kind: "event"; event: ParsedEvent }
  | { kind: "ignored" }
  | { kind: "invalid" };

// Keep the parser separate from the declarative patterns and schema.
// oxlint-disable-next-line one-var
const toResult = (input: unknown): ParseResult => {
    const event = eventSchema.safeParse(input);
    if (!event.success) {
      return { kind: "invalid" };
    }
    return { event: event.data, kind: "event" };
  },
  parseNetworkZone = (line: string): ParseResult => {
    const result = networkZone.safeParse(line.split("|"));
    if (!result.success) {
      return { kind: "invalid" };
    }
    // Destructure only after the input has passed validation.
    // oxlint-disable-next-line one-var
    const [, time, zoneId, name] = result.data;
    return toResult({ kind: "zone", name, time, zoneId });
  },
  parseNetworkCast = (line: string): ParseResult => {
    const result = networkCast.safeParse(line.split("|"));
    if (!result.success) {
      return { kind: "invalid" };
    }
    // Destructure only after the input has passed validation.
    // oxlint-disable-next-line one-var
    const [, time, sourceId, source, abilityId, ability, targetId, target, castSeconds] =
      result.data;
    return toResult({
      ability,
      abilityId,
      castSeconds,
      kind: "cast",
      source,
      sourceId,
      target,
      targetId,
      time,
    });
  },
  // Parsed variants share the timestamp envelope but have separate fields.
  // oxlint-disable-next-line max-statements
  parseParsedLine = (
    line: string,
  ): ParseResult | ReturnType<typeof additionalLog.parse> | ReturnType<typeof partyLog.parse> => {
    const zone = zonePattern.exec(line),
      cast = castPattern.exec(line),
      echo = echoPattern.exec(line),
      playerStats = playerStatsPattern.exec(line),
      player = playerPattern.exec(line),
      marker = markerPattern.exec(line),
      ability = abilityPattern.exec(line);
    if (zone !== null) {
      return toResult({ ...zone.groups, kind: "zone" });
    }
    if (cast !== null) {
      return toResult({ ...cast.groups, kind: "cast" });
    }
    if (ability !== null) {
      return additionalLog.parseAbility({ ...ability.groups, kind: "ability" });
    }
    if (playerStats !== null) {
      return additionalLog.parsePlayerStats({ ...playerStats.groups, kind: "playerStats" });
    }
    if (player !== null) {
      return additionalLog.parsePlayer({ ...player.groups, kind: "player" });
    }
    if (marker !== null) {
      return additionalLog.parseMarker({ ...marker.groups, kind: "headMarker" });
    }
    if (echo !== null && echo.groups !== undefined) {
      const code = z
          .string()
          .regex(/^[0-9a-f]+$/i)
          .parse(echo.groups.code),
        time = z.string().parse(echo.groups.time),
        text = z.string().parse(echo.groups.text);
      return { event: { code, kind: "gameLog", text, time }, kind: "event" };
    }
    if (
      /^\[[^\]]*\] (?:Territory 01|StartsCasting 14|ActionEffect 15|AOEActionEffect 16|PlayerStats 0C|ChangePrimaryPlayer 02|TargetIcon 1B):/.test(
        line,
      )
    ) {
      return { kind: "invalid" };
    }
    return { kind: "ignored" };
  },
  parseLine = (
    line: string,
  ): ParseResult | ReturnType<typeof additionalLog.parse> | ReturnType<typeof partyLog.parse> => {
    if (line.startsWith("11|") || /^\[[^\]]*\] PartyList 0B:/.test(line)) {
      return partyLog.parse(line);
    }
    if (line.startsWith("01|")) {
      return parseNetworkZone(line);
    }
    if (line.startsWith("20|")) {
      return parseNetworkCast(line);
    }
    if (["00|", "02|", "12|", "21|", "22|", "27|"].some((prefix) => line.startsWith(prefix))) {
      return additionalLog.parse(line);
    }
    return parseParsedLine(line);
  };

export default parseLine;

import { type EncounterTrigger, callout, isYou, onCast, responses } from "$src/content/api";
import { sortBy } from "es-toolkit";

import type { ActionId } from "./actions";
import type { State } from "./state";

type Color = "blue" | "orange";
export type ShadowState = {
  round: number;
  fonts: number;
  brand: number | null;
  brands: Readonly<Record<string, string>>;
  nextSecondColor: Color | null;
  lastPersonalCut: number | null;
  fifthColor: Color | null;
  fifthCuts: number;
  fifthWaves: number;
};

export function initialShadow(): ShadowState {
  return {
    round: 0,
    fonts: 0,
    brand: null,
    brands: {},
    nextSecondColor: null,
    lastPersonalCut: null,
    fifthColor: null,
    fifthCuts: 0,
    fifthWaves: 0,
  };
}

const shadowcaster = "Shadowcaster Zeless Gah";
const infernBrand = "Infern Brand";
const brandNumbers = ["CC4", "CC5", "CC6", "CC7"] as const;
const orangeCounts = ["1C2", "1C3", "1C4", "1C5"] as const;
const blueCounts = ["1C6", "1C7", "1C8", "1C9"] as const;
const lineCounts = [...orangeCounts, ...blueCounts] as const;
const portalMessages = new Map([
  ["1CD", "blueEast"],
  ["1CE", "orangeWest"],
  ["1D2", "orangeEast"],
  ["1D3", "blueWest"],
]);

function brandColor(fonts: number): Color | null {
  if (fonts === 3) {
    return "blue";
  }
  return fonts === 2 ? "orange" : null;
}

function otherColor(color: Color): Color {
  return color === "blue" ? "orange" : "blue";
}

function startCorner(brands: Readonly<Record<string, string>>, n: number) {
  const effects = sortBy(Object.entries(brands), [([id]) => -Number.parseInt(id, 16)]).map(
    ([, count]) => count,
  );
  if (effects.length !== 8 || new Set(effects).size !== 8) {
    return undefined;
  }
  const blue = effects.slice(0, 4).indexOf(blueCounts[n - 1] ?? "");
  const orange = effects.slice(4).indexOf(orangeCounts[n - 1] ?? "");
  if (blue < 0 || orange < 0) {
    return undefined;
  }
  return (orange < 2 ? "S" : "N") + (blue < 2 ? "E" : "W");
}

function cut(color: Color | null, num: number, prepare = false) {
  if (color === null) {
    return callout(prepare ? "prepareCut" : "cutBrand", {
      severity: prepare ? "info" : "alert",
      values: { num },
    });
  }
  const [moveKey, cutKey] =
    color === "blue" ? (["moveBlue", "cutBlue"] as const) : (["moveOrange", "cutOrange"] as const);
  const key = prepare ? moveKey : cutKey;
  return callout(key, { severity: prepare ? "info" : "alert", values: { num } });
}

function cutAfterWard(shadow: ShadowState) {
  const { fifthWaves, fifthCuts, fifthColor, brand } = shadow;
  if ((fifthWaves === 1 && fifthCuts === 1) || fifthWaves === 3) {
    if (brand === 3 || brand === 4) {
      return cut(fifthColor, brand, brand === 4);
    }
  }
  if (fifthWaves === 2 && brand === 1) {
    return cut(fifthColor, brand);
  }
  return undefined;
}

function fifthCut(shadow: ShadowState) {
  const { fifthCuts, fifthWaves, fifthColor, brand } = shadow;
  if (brand === 2 && (fifthCuts === 1 || fifthCuts === 6)) {
    return cut(fifthColor, brand);
  }
  if ((brand === 3 || brand === 4) && fifthCuts === 2 && fifthWaves === 1) {
    return cut(fifthColor, brand, brand === 4);
  }
  if (brand === 4 && (fifthCuts === 3 || fifthCuts === 7)) {
    return cut(fifthColor, brand);
  }
  if (fifthCuts === 4) {
    return brand === 1 || brand === 2
      ? callout("baitWardTwo")
      : callout("global.baitPuddles", { severity: "info" });
  }
  if (fifthCuts === 6 && (brand === 3 || brand === 4)) {
    return callout("baitWardThree");
  }
  return undefined;
}

export function shadowcasterTriggers(action: ActionId): readonly EncounterTrigger<State>[] {
  return [
    onCast(
      "show-of-strength",
      { abilityId: action("74AF"), source: shadowcaster },
      responses.aoe(),
    ),
    onCast(
      "firesteel-fracture",
      { abilityId: action("74AD"), source: shadowcaster },
      responses.tankCleave(),
    ),
    {
      id: "infern-brand-round",
      eventKind: "StartsUsing",
      match: { abilityId: "7491", source: shadowcaster },
      updateState: ({ state }) => ({
        ...state,
        shadow: { ...initialShadow(), round: state.shadow.round + 1 },
      }),
    },
    {
      id: "arcane-font",
      eventKind: "AddedCombatant",
      match: { name: "Arcane Font" },
      condition: ({ state }) => state.shadow.round === 2 && state.shadow.brand === null,
      updateState: ({ state }) => ({
        ...state,
        shadow: { ...state.shadow, fonts: state.shadow.fonts + 1 },
      }),
    },
    {
      id: "infern-brand-color",
      eventKind: "GainsEffect",
      match: { effectId: "95D", target: infernBrand, count: lineCounts },
      condition: ({ state }) => state.shadow.round === 2,
      updateState: ({ state, event }) => ({
        ...state,
        shadow: {
          ...state.shadow,
          brands: { ...state.shadow.brands, [event.targetId]: event.count },
        },
      }),
    },
    {
      id: "second-brand-start",
      eventKind: "GainsEffect",
      match: { effectId: brandNumbers },
      condition: (context) => context.state.shadow.round === 2 && isYou(context),
      guard: ({ state }) => state.shadow.round === 2,
      delayMs: 200,
      postRun: ({ state, event }) => {
        const num = brandNumbers.findIndex((id) => id === event.effectId) + 1;
        const color = brandColor(state.shadow.fonts) ?? "unknown";
        const corner = startCorner(state.shadow.brands, num);
        const durationMs = Math.max(event.durationMs - 100, 0);
        return {
          state: { ...state, shadow: { ...state.shadow, brand: num, brands: {} } },
          alerts:
            corner === undefined
              ? [callout("brandNumber", { severity: "info", durationMs, values: { color, num } })]
              : [
                  callout("brandNumberCorner", {
                    severity: "info",
                    durationMs,
                    values: { color, num, corner },
                  }),
                ],
        };
      },
    },
    {
      id: "second-brand-first-cut",
      eventKind: "GainsEffect",
      match: { effectId: "CC8" },
      condition: (context) => context.state.shadow.round === 2 && isYou(context),
      postRun: ({ state }) => {
        const color = brandColor(state.shadow.fonts);
        return {
          state: {
            ...state,
            shadow: { ...state.shadow, nextSecondColor: color === null ? null : otherColor(color) },
          },
          alerts: [color === null ? callout("firstCut") : cut(color, 1)],
        };
      },
    },
    {
      id: "second-brand-next-cut",
      eventKind: "LosesEffect",
      match: { effectId: "95D", target: infernBrand, count: lineCounts },
      condition: ({ state, event }) =>
        state.shadow.round === 2 &&
        state.shadow.brand ===
          ((lineCounts.findIndex((count) => count === event.count) + 1) % 4) + 1,
      guard: ({ state }) => state.shadow.round === 2,
      delayMs: ({ state, nowMs }) =>
        state.shadow.lastPersonalCut === null
          ? 0
          : Math.max(0, state.shadow.lastPersonalCut + 7960 - nowMs),
      postRun: ({ state, event }) => {
        const { brand, nextSecondColor, fonts } = state.shadow;
        const color = nextSecondColor ?? brandColor(fonts);
        if (brand === null || color === null) {
          return undefined;
        }
        const priorColor = blueCounts.some((count) => count === event.count) ? "blue" : "orange";
        const follows = brand === 1 ? priorColor !== color : priorColor === color;
        if (!follows) {
          return undefined;
        }
        return {
          state: {
            ...state,
            shadow: {
              ...state.shadow,
              nextSecondColor: brand === 1 ? color : otherColor(color),
            },
          },
          alerts: [cut(color, brand)],
        };
      },
    },
    {
      id: "personal-cryptic-flame",
      eventKind: "ActionEffect",
      match: { abilityId: action("74B7"), source: infernBrand },
      condition: isYou,
      updateState: ({ state, nowMs }) => ({
        ...state,
        shadow: { ...state.shadow, lastPersonalCut: nowMs },
      }),
    },
    {
      id: "banishment",
      eventKind: "GainsEffect",
      match: { effectId: "B9A" },
      condition: isYou,
      postRun: ({ event }) => {
        const key = portalMessages.get(event.count);
        return key === undefined ? undefined : { alerts: [callout(key, { severity: "info" })] };
      },
    },
    {
      id: "banishment-first-ward",
      eventKind: "LosesEffect",
      match: { effectId: "CCC" },
      condition: isYou,
      delayMs: 750,
      alert: callout("baitFirstWard", { severity: "info" }),
    },
    {
      id: "banishment-second-ward",
      eventKind: "LosesEffect",
      match: { effectId: "CCD" },
      condition: isYou,
      delayMs: 2000,
      alert: callout("baitSecondWard", { severity: "info" }),
    },
    {
      id: "fifth-brand-start",
      eventKind: "GainsEffect",
      match: { effectId: brandNumbers },
      condition: (context) => context.state.shadow.round === 5 && isYou(context),
      guard: ({ state }) => state.shadow.round === 5,
      delayMs: 100,
      postRun: ({ state, event }) => {
        const num = brandNumbers.findIndex((id) => id === event.effectId) + 1;
        return {
          state: { ...state, shadow: { ...state.shadow, brand: num } },
          alerts: [
            callout(num <= 2 ? "brandMiddle" : "brandOutBait", {
              severity: "info",
              values: { num },
            }),
          ],
        };
      },
    },
    {
      id: "fifth-brand-first-cut",
      eventKind: "GainsEffect",
      match: { effectId: "CC8" },
      condition: (context) => context.state.shadow.round === 5 && isYou(context),
      alert: callout("firstCut"),
    },
    {
      id: "fifth-brand-wave",
      eventKind: "ActionEffect",
      match: { abilityId: action("74BB"), source: infernBrand },
      condition: ({ state }) => state.shadow.round === 5,
      suppressMs: 1000,
      updateState: ({ state }) => ({
        ...state,
        shadow: { ...state.shadow, fifthWaves: state.shadow.fifthWaves + 1 },
      }),
    },
    {
      id: "fifth-brand-cut-after-bait",
      eventKind: "GainsEffect",
      match: { effectId: "B7D" },
      condition: (context) =>
        context.state.shadow.round === 5 && context.event.durationMs <= 2000 && isYou(context),
      guard: ({ state }) => state.shadow.round === 5,
      delayMs: ({ event }) => event.durationMs,
      postRun: ({ state }) => {
        const warning = cutAfterWard(state.shadow);
        return warning === undefined ? undefined : { alerts: [warning] };
      },
    },
    {
      id: "fifth-brand-next-cut",
      eventKind: "LosesEffect",
      match: { effectId: "95D", target: infernBrand, count: lineCounts },
      condition: ({ state }) => state.shadow.round === 5,
      postRun: ({ state, event }) => {
        const fifthCuts = state.shadow.fifthCuts + 1;
        let fifthColor = state.shadow.fifthColor;
        if (fifthCuts === 1) {
          if (event.count === "1C2") {
            fifthColor = "orange";
          }
          if (event.count === "1C6") {
            fifthColor = "blue";
          }
        } else if (fifthCuts === 4 && fifthColor !== null) {
          fifthColor = otherColor(fifthColor);
        }
        const shadow = { ...state.shadow, fifthCuts, fifthColor };
        const warning = fifthCut(shadow);
        return { state: { ...state, shadow }, alerts: warning === undefined ? [] : [warning] };
      },
    },
  ] satisfies readonly EncounterTrigger<State>[];
}

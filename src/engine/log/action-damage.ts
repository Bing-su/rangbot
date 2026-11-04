import type { Immutable } from "immer";

import type { LogEvent } from "./log-event";

type Action = Immutable<Extract<LogEvent, { kind: "Ability" | "NetworkAOEAbility" }>>;

import { unsignedBits } from "$src/engine/unsigned-bits";

const shiftedFlags = new Set(["3E", "113", "213", "313"]),
  damageFlags = new Set(["03", "05", "06"]),
  decodeWord = (word: number): number => {
    if (unsignedBits(word, 12, 1) === 1) {
      return 0;
    }
    const lowDamage = unsignedBits(word, 16, 16);
    // Extended damage replaces the low word's added high byte with its real contribution.
    if (unsignedBits(word, 14, 1) === 1) {
      const highDamage = unsignedBits(word, 0, 8);
      return lowDamage + highDamage * 65_535;
    }
    return lowDamage;
  },
  actionDamage = (action: Action): number | undefined => {
    // The pinned ACT consumer shifts past one leading metadata slot for these marker flags.
    const [first, second] = action.effects;
    let slot = first;
    if (first !== undefined && shiftedFlags.has(first.flags.toUpperCase().replace(/^0+/u, ""))) {
      slot = second;
    }
    if (slot === undefined || !damageFlags.has(slot.flags.padStart(2, "0").slice(-2))) {
      return undefined;
    }
    if (slot.value === "" || slot.value.length > 8) {
      return undefined;
    }
    return decodeWord(Number.parseInt(slot.value, 16));
  };

export { actionDamage };

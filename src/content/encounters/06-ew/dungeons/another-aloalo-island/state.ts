import type { RelativeDirection } from "$src/content/api";

export type Member = { id: string; name: string };
export type Status = Member & { effectId: string; count: string };
export type Crystal = { id: string; x: number; y: number; horizontal: boolean };
export type Direction = "cw" | "ccw";
export type Turns = { direction: Direction | null; count: 3 | 5 | null };
export type Grouping = "spread" | "stack";
export type Range = "in" | "out";
export type Buff = "fetters" | "bubble";
export type Ketuduke = {
  crystalRound: number;
  crystals: readonly Crystal[];
  net: readonly Status[];
  buff: Buff | null;
  buffPartner: Member | null;
  hydroRound: number;
  hydroCast: { abilityId: string; expiresAtMs: number } | null;
  hydroEffect: string | null;
  first: Grouping | null;
  roleStacks: boolean;
  stackTargets: readonly Member[];
  twintide: Range | null;
};
export type Lala = {
  boss: Turns;
  player: Turns;
  unseen: RelativeDirection | null;
  planar: readonly Status[];
  planarResolved: boolean;
  spatialResolved: boolean;
};
export type Statice = {
  bullets: readonly { action: string; dud: boolean }[] | null;
  trapshooting: readonly Grouping[];
  chamber: number | null;
  popChamber: number | null;
  darts: readonly Member[];
  missiles: readonly Member[];
  claws: readonly Member[];
  pinwheeling: boolean;
  tethers: readonly Member[];
};
export type State = { ketuduke: Ketuduke; lala: Lala; statice: Statice };

export const initialState = (): State => ({
  ketuduke: {
    crystalRound: 0,
    crystals: [],
    net: [],
    buff: null,
    buffPartner: null,
    hydroRound: 0,
    hydroCast: null,
    hydroEffect: null,
    first: null,
    roleStacks: false,
    stackTargets: [],
    twintide: null,
  },
  lala: {
    boss: { direction: null, count: null },
    player: { direction: null, count: null },
    unseen: null,
    planar: [],
    planarResolved: false,
    spatialResolved: false,
  },
  statice: {
    bullets: [],
    trapshooting: [],
    chamber: null,
    popChamber: null,
    darts: [],
    missiles: [],
    claws: [],
    pinwheeling: false,
    tethers: [],
  },
});

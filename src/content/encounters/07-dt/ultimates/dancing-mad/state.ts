import type { ActorReference, Direction16, Direction8 } from "$src/content/api";

export type Phase = "p1" | "p2" | "p3" | "p4" | "p5";
export type ImageTether = "pulse" | "gravitas" | "vitrophyre" | "indulgent" | "idyllic" | "unknown";
export type TrapWave = "first" | "second" | "third";
export type MagicElement = "fire" | "ice" | "thunder";
export type TowerKind = "blue" | "purple" | "yellow" | "eye" | "fakeEye";
export type PortentArrow = "up" | "down" | "right" | "left";
export type Element = "fire" | "water";
export type Wind = "head" | "tail";
export type Bowels = {
  hero: "chaos" | "exdeath" | null;
  wind: Wind | null;
  afterShockwave: boolean;
  players: Readonly<Record<string, { element: Element; name: string }>>;
  durations: { fire?: number; water?: number };
  directions: { fire?: Direction8; water?: Direction8; wind?: Direction8 };
};
export type InLine = { number: 1 | 2 | 3; name: string };
export type Accretion = {
  lines: Readonly<Record<string, InLine>>;
  active: Readonly<Record<string, string>>;
  observedTargets: readonly string[];
};
export type Blaster = {
  jumpAtMs: number | null;
  first: Direction8 | null;
  rotation: "clockwise" | "counterclockwise" | null;
};
export type HoleDirection = "N" | "E" | "S" | "W";
export type BlackHoles = {
  maxAtMs: number | null;
  nextRound: number;
  announced: number;
  positions: Readonly<Record<string, { actor: ActorReference; direction: HoleDirection }>>;
  tethers: Readonly<Record<string, number>>;
  kefka: ActorReference | null;
  kefkaSide: Direction8 | null;
  whiteHoleAnnounced: boolean;
};
export type CrossSet = "first" | "third";
export type CrossTruth = CrossSet | "second" | "fourth";
export type CrossDuration = "short" | "long";
export type CrossPersonal = {
  shriek?: boolean;
  fork?: CrossDuration;
  water?: CrossDuration;
  bomb?: CrossDuration;
};
export type GrandCross = {
  openedAtMs: number | null;
  truth: Partial<Record<CrossTruth, boolean>>;
  recentNeo: { atMs: number; real: boolean } | null;
  recentChaos: { atMs: number; real: boolean } | null;
  personal: { first: CrossPersonal; third: CrossPersonal };
  shrieks: { first: Readonly<Record<string, string>>; third: Readonly<Record<string, string>> };
  wound: "purple" | "blue" | null;
  deathOrField: "death" | "field" | null;
  woundAnnounced: boolean;
  elements: { entropy?: boolean; fluid?: boolean };
  mana: {
    started: boolean;
    releasedAfterMs: number | null;
    charged: {
      ice?: { real: boolean; observedAtMs: number };
      thunder?: { real: boolean; observedAtMs: number };
    };
  };
};
export type PathMarker = "stack" | "cone" | "spread";
export type PathOfLight = {
  forsakenAtMs: number | null;
  nextRound: number;
  marks: Readonly<Record<string, { marker: PathMarker; name: string }>>;
  firstMarks: readonly string[];
  secondMarks: readonly string[];
};
export type Magic = {
  tells: Readonly<Record<string, boolean>>;
  tellTimes: Readonly<Record<string, number>>;
  fireMarker: "spread" | "stack" | null;
};

export function initialMagic(): Magic {
  return { tells: {}, tellTimes: {}, fireMarker: null };
}

export function hasOnlyIceTell({ tells }: Magic): boolean {
  return tells.ice !== undefined && tells.fire === undefined && tells.thunder === undefined;
}

export type State = {
  phase: Phase;
  magic: Magic;
  portents: { first?: PortentArrow; second?: PortentArrow };
  bowels: Bowels;
  accretion: Accretion;
  blaster: Blaster;
  blackHoles: BlackHoles;
  grandCross: GrandCross;
  knockDown: {
    target: string | null;
    firstPuddleSeen: boolean;
    secondStack: boolean;
    blizzardStarted: boolean;
  };
  path: PathOfLight;
  trines: {
    startedAtMs: number | null;
    first: Readonly<Record<string, Direction16>>;
    facing: "east" | "west" | null;
  };
  towers: {
    actors: Readonly<Record<string, TowerKind>>;
    highestId: number | null;
    pulseAtMs: number | null;
    cannonWarningDone: boolean;
    gaze: "away" | "towards" | null;
  };
  image: {
    count: number;
    tether: ImageTether | null;
    placements: Readonly<Record<string, { actor: ActorReference; x: number }>>;
    cannonTargets: readonly string[];
  };
  traps: Readonly<Record<string, { name: string; wave: TrapWave }>>;
};

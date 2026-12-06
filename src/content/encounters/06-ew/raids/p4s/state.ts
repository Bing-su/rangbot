export const source = "Hesperos";

export type Group = "supports" | "dps";
export type Act = "one" | "two" | "three" | "four" | "finale" | "curtain";
type Bloodrake = { execution: string; resolved: boolean };

export type State = {
  bloodrakes: number;
  secondBloodrakeEndsAt: number | null;
  bloodrakeActions: Readonly<Partial<Record<"tethers" | "debuffs", Bloodrake>>>;
  beloneCoilsTwo: boolean;
  tetherRole: Group | null;
  debuffRole: Group | null;
  hasRoleCall: boolean;
  ignoreChlamys: boolean;
  pinaxCount: number;
  wellShiftKnockback: boolean;
  act: Act | null;
  markerOffset: number | null;
  markers: Readonly<Record<string, number>>;
  hesperosIds: readonly string[];
  thornIds: readonly string[];
  safeSpotAct: Act | null;
  jumpSide: "E" | "W" | null;
  actFourCalled: boolean;
  impulse: { action: string | null; ordinal: number; called: boolean };
  curtainGroup: number;
  curtainBreaks: number;
};

export type State = {
  dragonBreathDirection: string | null;
  spikeTargets: string[];
  splitterTargets: string[];
  rageTargets: string[];
  burningBattlements: boolean;
  burningKeep: boolean;
  pastFirstNebula: boolean;
};

export const initialState = (): State => ({
  dragonBreathDirection: null,
  spikeTargets: [],
  splitterTargets: [],
  rageTargets: [],
  burningBattlements: false,
  burningKeep: false,
  pastFirstNebula: false,
});

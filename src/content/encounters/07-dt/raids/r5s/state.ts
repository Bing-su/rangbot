export type Cleave = { id: string; heading: number | "" };

export type State = {
  firstDeepCut: string | null;
  record: "roleGroup" | "lightParty" | null;
  nextAlphaMerge: "first" | "second" | null;
  fever: string[];
  hustle: Cleave[];
  hustleWave: number | null;
};

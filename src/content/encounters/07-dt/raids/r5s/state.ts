export type Cleave = { id: string; heading: number | "" };

export type State = {
  firstDeepCut: string | null;
  record: "roleGroup" | "lightParty" | null;
  disco: number;
  alpha: number;
  beta: number;
  fever: string[];
  hustle: Cleave[];
  hustleWave: number;
};

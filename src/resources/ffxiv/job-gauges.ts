import { jobIds } from "./job-ids";

// Layouts adapted from FFXIVClientStructs b69073ae (MIT); offsets exclude the eight-byte gauge vtable.
// Preserve source spelling, including PalleteGauge; see docs/licenses/third-party-attributions.md for attribution.
const definitions = [
  {
    Job: jobIds.PLD,
    name: "Paladin",
    fields: {
      OathGauge: ["u8", 0],
      ConfiteorComboTimer: ["u16", 2],
      ConfiteorComboStep: ["u8", 4],
    },
  },
  {
    Job: jobIds.MNK,
    name: "Monk",
    fields: {
      Chakra: ["u8", 0],
      BeastChakra1: ["u8", 1],
      BeastChakra2: ["u8", 2],
      BeastChakra3: ["u8", 3],
      BeastChakraStacks: ["u8", 4],
      OpoOpoStacks: ["bits", 4, 0, 2],
      RaptorStacks: ["bits", 4, 2, 2],
      CoeurlStacks: ["bits", 4, 4, 2],
      Nadi: ["u8", 5],
      BlitzTimeRemaining: ["u16", 6],
    },
  },
  { Job: jobIds.WAR, name: "Warrior", fields: { BeastGauge: ["u8", 0] } },
  {
    Job: jobIds.DRG,
    name: "Dragoon",
    fields: {
      LotdTimer: ["i16", 0],
      LotdState: ["u8", 2],
      EyeCount: ["u8", 3],
      FirstmindsFocusCount: ["u8", 4],
    },
  },
  {
    Job: jobIds.BRD,
    name: "Bard",
    fields: {
      SongTimer: ["u16", 0],
      Repertoire: ["u8", 4],
      SoulVoice: ["u8", 5],
      RadiantFinaleCoda: ["u8", 6],
      SongFlags: ["u8", 7],
    },
  },
  {
    Job: jobIds.WHM,
    name: "WhiteMage",
    fields: { LilyTimer: ["i16", 2], Lily: ["u8", 4], BloodLily: ["u8", 5] },
  },
  {
    Job: jobIds.BLM,
    name: "BlackMage",
    fields: {
      EnochianTimer: ["i16", 0],
      ElementStance: ["i8", 2],
      UmbralHearts: ["u8", 3],
      PolyglotStacks: ["u8", 4],
      EnochianActive: ["bool", 5, 0],
      ParadoxActive: ["bool", 5, 1],
      AstralSoulStacks: ["bits", 5, 2, 3],
    },
  },
  {
    Job: jobIds.SMN,
    name: "Summoner",
    fields: {
      SummonTimer: ["u16", 0],
      AttunementTimer: ["u16", 2],
      ReturnSummon: ["u8", 4],
      ReturnSummonGlam: ["u8", 5],
      AttunementType: ["bits", 6, 0, 2],
      AttunementCount: ["bits", 6, 2, 6],
      AetherFlags: ["u8", 7],
    },
  },
  {
    Job: jobIds.SCH,
    name: "Scholar",
    fields: {
      Aetherflow: ["u8", 0],
      FairyGauge: ["u8", 1],
      SeraphTimer: ["i16", 2],
      DismissedFairy: ["u8", 4],
    },
  },
  { Job: jobIds.NIN, name: "Ninja", fields: { Ninki: ["u8", 0], Kazematoi: ["u8", 2] } },
  {
    Job: jobIds.MCH,
    name: "Machinist",
    fields: {
      OverheatTimeRemaining: ["i16", 0],
      SummonTimeRemaining: ["i16", 2],
      Heat: ["u8", 4],
      Battery: ["u8", 5],
      LastSummonBatteryPower: ["u8", 6],
      TimerActive: ["u8", 7],
    },
  },
  {
    Job: jobIds.DRK,
    name: "DarkKnight",
    fields: {
      Blood: ["u8", 0],
      DarkArtsState: ["u8", 1],
      DarksideTimer: ["u16", 2],
      ShadowTimer: ["u16", 4],
      DeliriumStep: ["u16", 8],
    },
  },
  {
    Job: jobIds.AST,
    name: "Astrologian",
    fields: {
      Cards: ["i16", 0],
      Card1: ["bits16", 0, 0, 4],
      Card2: ["bits16", 0, 4, 4],
      Card3: ["bits16", 0, 8, 4],
      CurrentArcana: ["bits16", 0, 12, 4],
      CurrentDraw: ["u8", 2],
    },
  },
  {
    Job: jobIds.SAM,
    name: "Samurai",
    fields: {
      Kaeshi: ["u8", 2],
      Kenki: ["u8", 3],
      MeditationStacks: ["u8", 4],
      SenFlags: ["u8", 5],
    },
  },
  {
    Job: jobIds.RDM,
    name: "RedMage",
    fields: { WhiteMana: ["u8", 0], BlackMana: ["u8", 1], ManaStacks: ["u8", 2] },
  },
  {
    Job: jobIds.GNB,
    name: "Gunbreaker",
    fields: { Ammo: ["u8", 0], MaxTimerDuration: ["i16", 2], AmmoComboStep: ["u8", 4] },
  },
  {
    Job: jobIds.DNC,
    name: "Dancer",
    fields: {
      Feathers: ["u8", 0],
      Esprit: ["u8", 1],
      DanceSteps: ["bytes", 2, 4],
      StepIndex: ["u8", 6],
    },
  },
  {
    Job: jobIds.RPR,
    name: "Reaper",
    fields: {
      Soul: ["u8", 0],
      Shroud: ["u8", 1],
      EnshroudedTimeRemaining: ["u16", 2],
      LemureShroud: ["u8", 4],
      VoidShroud: ["u8", 5],
    },
  },
  {
    Job: jobIds.SGE,
    name: "Sage",
    fields: {
      AddersgallTimer: ["i16", 0],
      Addersgall: ["u8", 2],
      Addersting: ["u8", 3],
      Eukrasia: ["u8", 4],
    },
  },
  {
    Job: jobIds.VPR,
    name: "Viper",
    fields: {
      RattlingCoilStacks: ["u8", 0],
      AnguineTribute: ["u8", 1],
      SerpentOffering: ["u8", 2],
      DreadCombo: ["u8", 3],
      ReawakenedTimer: ["u16", 6],
      SerpentComboState: ["u8", 8],
      SerpentCombo: ["bits", 8, 2, 6],
    },
  },
  {
    Job: jobIds.PCT,
    name: "Pictomancer",
    fields: {
      PalleteGauge: ["u8", 0],
      Paint: ["u8", 2],
      CanvasFlags: ["u8", 3],
      CreatureFlags: ["u8", 4],
    },
  },
  {
    Job: jobIds.BST,
    name: "Beastmaster",
    fields: {
      TPGauge: ["u8", 0],
      PetTPGauge: ["u8", 1],
      PetTPAtLastUse: ["u8", 2],
      ActiveBattlehorn: ["u8", 3],
      InstinctualComboState: ["u8", 4],
      CurrentAffinity: ["u8", 5],
      ChainCount: ["u8", 6],
      KinshipState: ["u8", 7],
      KinshipBattlehorn: ["bits", 7, 0, 4],
      KinshipClassification: ["bits", 7, 4, 4],
      InstinctState: ["u8", 8],
      NaturalInstinct: ["bits", 8, 0, 2],
      MasteredInstinct: ["bits", 8, 2, 2],
    },
  },
] as const;

export { definitions };

type field =
  | Unsigned8(int)
  | Signed8(int)
  | Unsigned16(int)
  | Signed16(int)
  | Bits8(int, int, int)
  | Bits16(int, int, int)
  | Flag(int, int)
  | Bytes(int, int)

type definition = {@as("Job") job: int, name: string, fields: dict<field>}

// Layouts adapted from FFXIVClientStructs b69073ae (MIT); offsets exclude the eight-byte gauge vtable.
// Preserve source spelling, including PalleteGauge; see docs/licenses/third-party-attributions.md.
let definitions: array<definition> = [
  {
    job: JobIds.jobIds.pld,
    name: "Paladin",
    fields: dict{
      "OathGauge": Unsigned8(0),
      "ConfiteorComboTimer": Unsigned16(2),
      "ConfiteorComboStep": Unsigned8(4),
    },
  },
  {
    job: JobIds.jobIds.mnk,
    name: "Monk",
    fields: dict{
      "Chakra": Unsigned8(0),
      "BeastChakra1": Unsigned8(1),
      "BeastChakra2": Unsigned8(2),
      "BeastChakra3": Unsigned8(3),
      "BeastChakraStacks": Unsigned8(4),
      "OpoOpoStacks": Bits8(4, 0, 2),
      "RaptorStacks": Bits8(4, 2, 2),
      "CoeurlStacks": Bits8(4, 4, 2),
      "Nadi": Unsigned8(5),
      "BlitzTimeRemaining": Unsigned16(6),
    },
  },
  {
    job: JobIds.jobIds.war,
    name: "Warrior",
    fields: dict{
      "BeastGauge": Unsigned8(0),
    },
  },
  {
    job: JobIds.jobIds.drg,
    name: "Dragoon",
    fields: dict{
      "LotdTimer": Signed16(0),
      "LotdState": Unsigned8(2),
      "EyeCount": Unsigned8(3),
      "FirstmindsFocusCount": Unsigned8(4),
    },
  },
  {
    job: JobIds.jobIds.brd,
    name: "Bard",
    fields: dict{
      "SongTimer": Unsigned16(0),
      "Repertoire": Unsigned8(4),
      "SoulVoice": Unsigned8(5),
      "RadiantFinaleCoda": Unsigned8(6),
      "SongFlags": Unsigned8(7),
    },
  },
  {
    job: JobIds.jobIds.whm,
    name: "WhiteMage",
    fields: dict{
      "LilyTimer": Signed16(2),
      "Lily": Unsigned8(4),
      "BloodLily": Unsigned8(5),
    },
  },
  {
    job: JobIds.jobIds.blm,
    name: "BlackMage",
    fields: dict{
      "EnochianTimer": Signed16(0),
      "ElementStance": Signed8(2),
      "UmbralHearts": Unsigned8(3),
      "PolyglotStacks": Unsigned8(4),
      "EnochianActive": Flag(5, 0),
      "ParadoxActive": Flag(5, 1),
      "AstralSoulStacks": Bits8(5, 2, 3),
    },
  },
  {
    job: JobIds.jobIds.smn,
    name: "Summoner",
    fields: dict{
      "SummonTimer": Unsigned16(0),
      "AttunementTimer": Unsigned16(2),
      "ReturnSummon": Unsigned8(4),
      "ReturnSummonGlam": Unsigned8(5),
      "AttunementType": Bits8(6, 0, 2),
      "AttunementCount": Bits8(6, 2, 6),
      "AetherFlags": Unsigned8(7),
    },
  },
  {
    job: JobIds.jobIds.sch,
    name: "Scholar",
    fields: dict{
      "Aetherflow": Unsigned8(0),
      "FairyGauge": Unsigned8(1),
      "SeraphTimer": Signed16(2),
      "DismissedFairy": Unsigned8(4),
    },
  },
  {
    job: JobIds.jobIds.nin,
    name: "Ninja",
    fields: dict{
      "Ninki": Unsigned8(0),
      "Kazematoi": Unsigned8(2),
    },
  },
  {
    job: JobIds.jobIds.mch,
    name: "Machinist",
    fields: dict{
      "OverheatTimeRemaining": Signed16(0),
      "SummonTimeRemaining": Signed16(2),
      "Heat": Unsigned8(4),
      "Battery": Unsigned8(5),
      "LastSummonBatteryPower": Unsigned8(6),
      "TimerActive": Unsigned8(7),
    },
  },
  {
    job: JobIds.jobIds.drk,
    name: "DarkKnight",
    fields: dict{
      "Blood": Unsigned8(0),
      "DarkArtsState": Unsigned8(1),
      "DarksideTimer": Unsigned16(2),
      "ShadowTimer": Unsigned16(4),
      "DeliriumStep": Unsigned16(8),
    },
  },
  {
    job: JobIds.jobIds.ast,
    name: "Astrologian",
    fields: dict{
      "Cards": Signed16(0),
      "Card1": Bits16(0, 0, 4),
      "Card2": Bits16(0, 4, 4),
      "Card3": Bits16(0, 8, 4),
      "CurrentArcana": Bits16(0, 12, 4),
      "CurrentDraw": Unsigned8(2),
    },
  },
  {
    job: JobIds.jobIds.sam,
    name: "Samurai",
    fields: dict{
      "Kaeshi": Unsigned8(2),
      "Kenki": Unsigned8(3),
      "MeditationStacks": Unsigned8(4),
      "SenFlags": Unsigned8(5),
    },
  },
  {
    job: JobIds.jobIds.rdm,
    name: "RedMage",
    fields: dict{
      "WhiteMana": Unsigned8(0),
      "BlackMana": Unsigned8(1),
      "ManaStacks": Unsigned8(2),
    },
  },
  {
    job: JobIds.jobIds.gnb,
    name: "Gunbreaker",
    fields: dict{
      "Ammo": Unsigned8(0),
      "MaxTimerDuration": Signed16(2),
      "AmmoComboStep": Unsigned8(4),
    },
  },
  {
    job: JobIds.jobIds.dnc,
    name: "Dancer",
    fields: dict{
      "Feathers": Unsigned8(0),
      "Esprit": Unsigned8(1),
      "DanceSteps": Bytes(2, 4),
      "StepIndex": Unsigned8(6),
    },
  },
  {
    job: JobIds.jobIds.rpr,
    name: "Reaper",
    fields: dict{
      "Soul": Unsigned8(0),
      "Shroud": Unsigned8(1),
      "EnshroudedTimeRemaining": Unsigned16(2),
      "LemureShroud": Unsigned8(4),
      "VoidShroud": Unsigned8(5),
    },
  },
  {
    job: JobIds.jobIds.sge,
    name: "Sage",
    fields: dict{
      "AddersgallTimer": Signed16(0),
      "Addersgall": Unsigned8(2),
      "Addersting": Unsigned8(3),
      "Eukrasia": Unsigned8(4),
    },
  },
  {
    job: JobIds.jobIds.vpr,
    name: "Viper",
    fields: dict{
      "RattlingCoilStacks": Unsigned8(0),
      "AnguineTribute": Unsigned8(1),
      "SerpentOffering": Unsigned8(2),
      "DreadCombo": Unsigned8(3),
      "ReawakenedTimer": Unsigned16(6),
      "SerpentComboState": Unsigned8(8),
      "SerpentCombo": Bits8(8, 2, 6),
    },
  },
  {
    job: JobIds.jobIds.pct,
    name: "Pictomancer",
    fields: dict{
      "PalleteGauge": Unsigned8(0),
      "Paint": Unsigned8(2),
      "CanvasFlags": Unsigned8(3),
      "CreatureFlags": Unsigned8(4),
    },
  },
  {
    job: JobIds.jobIds.bst,
    name: "Beastmaster",
    fields: dict{
      "TPGauge": Unsigned8(0),
      "PetTPGauge": Unsigned8(1),
      "PetTPAtLastUse": Unsigned8(2),
      "ActiveBattlehorn": Unsigned8(3),
      "InstinctualComboState": Unsigned8(4),
      "CurrentAffinity": Unsigned8(5),
      "ChainCount": Unsigned8(6),
      "KinshipState": Unsigned8(7),
      "KinshipBattlehorn": Bits8(7, 0, 4),
      "KinshipClassification": Bits8(7, 4, 4),
      "InstinctState": Unsigned8(8),
      "NaturalInstinct": Bits8(8, 0, 2),
      "MasteredInstinct": Bits8(8, 2, 2),
    },
  },
]

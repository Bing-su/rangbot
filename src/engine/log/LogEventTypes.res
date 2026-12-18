// Typed observations shared by live input, matching and replay.
@unboxed
type optionalNumber = Observed(float) | @as("") Unavailable
@unboxed
type dataFlag = | @as(0) HeadingOnly | @as(1) Positioned
type memoryEvidence = {entries: array<(string, string)>}

type effectSlot = {
  flags: string,
  value: string,
}

type metadata = {
  actionAnimationId: string,
  actionId: string,
  animationLockTime: string,
  effectDisplayType: string,
  ownerId: string,
  ownerName: string,
  rotationHex: string,
}

type actionSnapshot = {
  currentHp: optionalNumber,
  currentMp: optionalNumber,
  heading: optionalNumber,
  maxHp: optionalNumber,
  maxMp: optionalNumber,
  x: optionalNumber,
  y: optionalNumber,
  z: optionalNumber,
}

// Numbered lines use string discriminators in both producer formats.
type line03 = | @as("03") Line03
type line04 = | @as("04") Line04
type line21 = | @as("21") Line21
type line22 = | @as("22") Line22
type line23 = | @as("23") Line23
type line24 = | @as("24") Line24
type line25 = | @as("25") Line25
type line28 = | @as("28") Line28
type line29 = | @as("29") Line29
type line31 = | @as("31") Line31
type line33 = | @as("33") Line33
type line34 = | @as("34") Line34
type line35 = | @as("35") Line35
type line36 = | @as("36") Line36
type line37 = | @as("37") Line37
type line38 = | @as("38") Line38
type line39 = | @as("39") Line39
type line40 = | @as("40") Line40
type line41 = | @as("41") Line41
type line42 = | @as("42") Line42
type line43 = | @as("43") Line43
type line256 = | @as("256") Line256
type line257 = | @as("257") Line257
type line258 = | @as("258") Line258
type line259 = | @as("259") Line259
type line260 = | @as("260") Line260
type line261 = | @as("261") Line261
type line262 = | @as("262") Line262
type line263 = | @as("263") Line263
type line264 = | @as("264") Line264
type line265 = | @as("265") Line265
type line266 = | @as("266") Line266
type line267 = | @as("267") Line267
type line268 = | @as("268") Line268
type line269 = | @as("269") Line269
type line270 = | @as("270") Line270
type line271 = | @as("271") Line271
type line272 = | @as("272") Line272
type line273 = | @as("273") Line273
type line274 = | @as("274") Line274

@tag("kind")
type statusApplication =
  | @as("GainsEffect")
  GainsEffect({
      time: string,
      count: string,
      effect: string,
      effectId: string,
      source: string,
      sourceId: string,
      target: string,
      targetId: string,
      durationMs: float,
      sourceMaxHp: Null.t<float>,
      targetMaxHp: float,
    })
  | @as("LosesEffect")
  LosesEffect({
      time: string,
      count: string,
      effect: string,
      effectId: string,
      source: string,
      sourceId: string,
      target: string,
      targetId: string,
    })

@tag("kind")
type statusSnapshot =
  | @as("StatusEffect")
  StatusEffect({
      time: string,
      currentShield: optionalNumber,
      data0: string,
      data1: string,
      data2: string,
      heading: optionalNumber,
      hp: optionalNumber,
      jobLevelData: string,
      lineType: line38,
      maxHp: optionalNumber,
      maxMp: optionalNumber,
      messageType: [#StatusList],
      mp: optionalNumber,
      statusWords: array<string>,
      target: string,
      targetId: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
    })
  | @as("StatusList3")
  StatusList3({
      time: string,
      id: string,
      lineType: line42,
      messageType: [#StatusList3],
      name: string,
      statusWords: array<string>,
    })
  | @as("StatusEffectListForay3")
  StatusEffectListForay3({
      time: string,
      currentHp: optionalNumber,
      currentMp: optionalNumber,
      currentShield: optionalNumber,
      heading: optionalNumber,
      id: string,
      jobLevelData: string,
      lineType: line43,
      maxHp: optionalNumber,
      maxMp: optionalNumber,
      messageType: [#StatusEffectListForay3],
      name: string,
      statusWords: array<string>,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
    })

@tag("kind")
type event =
  | ...statusApplication
  | ...statusSnapshot
  | @as("NetworkEffectResult")
  NetworkEffectResult({
      time: string,
      currentHp: optionalNumber,
      currentMp: optionalNumber,
      currentShield: optionalNumber,
      heading: optionalNumber,
      id: string,
      lineType: line37,
      maxHp: optionalNumber,
      maxMp: optionalNumber,
      messageType: [#EffectResult],
      name: string,
      sequenceId: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
    })
  | @as("NetworkUpdateHP")
  NetworkUpdateHP({
      time: string,
      currentHp: optionalNumber,
      currentMp: optionalNumber,
      heading: optionalNumber,
      id: string,
      lineType: line39,
      maxHp: optionalNumber,
      maxMp: optionalNumber,
      messageType: [#UpdateHp],
      name: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
    })
  | @as("NetworkDoT")
  NetworkDoT({
      time: string,
      currentHp: optionalNumber,
      currentMp: optionalNumber,
      damage: string,
      damageType: string,
      effectId: string,
      heading: optionalNumber,
      id: string,
      lineType: line24,
      maxHp: optionalNumber,
      maxMp: optionalNumber,
      messageType: [#DoTHoT],
      name: string,
      source: string,
      sourceCurrentHp: optionalNumber,
      sourceCurrentMp: optionalNumber,
      sourceHeading: optionalNumber,
      sourceId: string,
      sourceMaxHp: optionalNumber,
      sourceMaxMp: optionalNumber,
      sourceX: optionalNumber,
      sourceY: optionalNumber,
      sourceZ: optionalNumber,
      which: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
    })
  | @as("NetworkGauge")
  NetworkGauge({
      time: string,
      data0: string,
      data1: string,
      data2: string,
      data3: string,
      id: string,
      lineType: line31,
      messageType: [#Gauge],
    })
  | @as("LimitBreak")
  LimitBreak({
      time: string,
      bars: optionalNumber,
      lineType: line36,
      messageType: [#LimitBreak],
      valueHex: string,
    })
  | @as("ActorControl")
  ActorControl({
      time: string,
      command: string,
      data0: string,
      data1: string,
      data2: string,
      data3: string,
      instance: string,
      lineType: line33,
      messageType: [#Director],
    })
  | @as("zone") Zone({time: string, name: string, zoneId: string})
  | @as("StartsUsing")
  StartsUsing({
      time: string,
      ability: string,
      abilityId: string,
      castTimeMs: float,
      x?: optionalNumber,
      y?: optionalNumber,
      z?: optionalNumber,
      heading?: optionalNumber,
      source: string,
      sourceId: string,
      target: string,
      targetId: string,
    })
  | @as("player") Player({time: string, name: string, playerId: string})
  | @as("playerStats") PlayerStats({time: string, job: int})
  | @as("gameLog") GameLog({time: string, code: string, text: string})
  | @as("headMarker")
  HeadMarker({
      time: string,
      markerId: string,
      data0?: string,
      target: string,
      targetId: string,
    })
  | @as("Ability")
  Ability({
      time: string,
      ability: string,
      abilityId: string,
      actionSequence: string,
      effects: array<effectSlot>,
      metadata: metadata,
      source: string,
      sourceId: string,
      sourceSnapshot: actionSnapshot,
      target: string,
      targetCount: float,
      targetId: string,
      targetIndex: float,
      targetSnapshot: actionSnapshot,
      lineType: line21,
      messageType: [#ActionEffect],
    })
  | @as("NetworkAOEAbility")
  NetworkAOEAbility({
      time: string,
      ability: string,
      abilityId: string,
      actionSequence: string,
      effects: array<effectSlot>,
      metadata: metadata,
      source: string,
      sourceId: string,
      sourceSnapshot: actionSnapshot,
      target: string,
      targetCount: float,
      targetId: string,
      targetIndex: float,
      targetSnapshot: actionSnapshot,
      lineType: line22,
      messageType: [#AOEActionEffect],
    })
  | @as("party") Party({time: string, partyCount: float, members: array<string>})
  | @as("ActorMove")
  ActorMove({
      time: string,
      heading: float,
      id: string,
      x: float,
      y: float,
      z: float,
      lineType: line270,
      messageType: line270,
      moveType: string,
    })
  | @as("ActorSetPos")
  ActorSetPos({
      time: string,
      heading: float,
      id: string,
      x: float,
      y: float,
      z: float,
      lineType: line271,
      messageType: line271,
    })
  | @as("SpawnNpcExtra")
  SpawnNpcExtra({
      time: string,
      animationState: string,
      id: string,
      lineType: line272,
      messageType: line272,
      parentId: string,
      tetherId: string,
    })
  | @as("ActorControlExtra")
  ActorControlExtra({
      time: string,
      category: string,
      id: string,
      param1: string,
      param2: string,
      param3: string,
      param4: string,
      lineType: line273,
      messageType: line273,
    })
  | @as("ActorControlSelfExtra")
  ActorControlSelfExtra({
      time: string,
      category: string,
      id: string,
      param1: string,
      param2: string,
      param3: string,
      param4: string,
      lineType: line274,
      messageType: line274,
      param5: string,
      param6: string,
    })
  | @as("LineRegistration")
  LineRegistration({
      time: string,
      id: float,
      lineType: line256,
      messageType: line256,
      name: string,
      source: string,
      version: float,
    })
  | @as("MapEffect")
  MapEffect({
      time: string,
      flags: string,
      instance: string,
      lineType: line257,
      location: string,
      messageType: line257,
    })
  | @as("InCombat")
  InCombat({
      time: string,
      inACTCombat: bool,
      inGameCombat: bool,
      isACTChanged: bool,
      isGameChanged: bool,
      lineType: line260,
      messageType: line260,
    })
  | @as("RSVData")
  RSVData({
      time: string,
      key: string,
      lineType: line262,
      locale: string,
      messageType: line262,
      value: string,
    })
  | @as("FateDirector")
  FateDirector({
      time: string,
      category: [#Add | #Remove | #Update],
      fateId: string,
      lineType: line258,
      messageType: line258,
      progress: string,
    })
  | @as("CEDirector")
  CEDirector({
      time: string,
      ceKey: string,
      lineType: line259,
      messageType: line259,
      numPlayers: string,
      popTime: string,
      progress: string,
      status: string,
      timeRemaining: string,
    })
  | @as("CombatantMemory")
  CombatantMemory({
      time: string,
      change: [#Add | #Change | #Remove],
      entries: array<(string, string)>,
      id: string,
      lineType: line261,
      messageType: line261,
    })
  | @as("StartsUsingExtra")
  StartsUsingExtra({
      time: string,
      heading: float,
      id: string,
      lineType: line263,
      messageType: line263,
      sourceId: string,
      x: float,
      y: float,
      z: float,
    })
  | @as("AbilityExtra")
  AbilityExtra({
      time: string,
      animationTargetId: string,
      dataFlag: dataFlag,
      globalEffectCounter: string,
      heading: float,
      id: string,
      lineType: line264,
      messageType: line264,
      sourceId: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
    })
  | @as("ContentFinderSettings")
  ContentFinderSettings({
      time: string,
      explorerMode: float,
      inContentFinderContent: bool,
      levelSync: float,
      lineType: line265,
      messageType: line265,
      minimalItemLevel: float,
      silenceEcho: float,
      unrestrictedParty: float,
      zoneId: string,
      zoneName: string,
    })
  | @as("NpcYell")
  NpcYell({
      time: string,
      lineType: line266,
      messageType: line266,
      npcId: string,
      npcNameId: string,
      npcYellId: string,
    })
  | @as("BattleTalk2")
  BattleTalk2({
      time: string,
      displayMs: float,
      instance: string,
      instanceContentTextId: string,
      lineType: line267,
      messageType: line267,
      npcId: string,
      npcNameId: string,
    })
  | @as("Countdown")
  Countdown({
      time: string,
      countdownTime: float,
      id: string,
      lineType: line268,
      messageType: line268,
      name: string,
      result: string,
      worldId: string,
    })
  | @as("CountdownCancel")
  CountdownCancel({
      time: string,
      id: string,
      lineType: line269,
      messageType: line269,
      name: string,
      worldId: string,
    })
  | @as("AddedCombatant")
  AddedCombatant({
      time: string,
      currentHp: optionalNumber,
      currentMp: optionalNumber,
      heading: optionalNumber,
      hp: optionalNumber,
      id: string,
      job: string,
      level: string,
      mp: optionalNumber,
      name: string,
      npcBaseId: string,
      npcNameId: string,
      world: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
      lineType: line03,
      messageType: [#AddCombatant],
      ownerId: string,
      worldId: string,
    })
  | @as("RemovedCombatant")
  RemovedCombatant({
      time: string,
      currentHp: optionalNumber,
      currentMp: optionalNumber,
      heading: optionalNumber,
      hp: optionalNumber,
      id: string,
      job: string,
      level: string,
      mp: optionalNumber,
      name: string,
      npcBaseId: string,
      npcNameId: string,
      world: string,
      x: optionalNumber,
      y: optionalNumber,
      z: optionalNumber,
      lineType: line04,
      messageType: [#RemoveCombatant],
      owner: string,
    })
  | @as("NetworkCancelAbility")
  NetworkCancelAbility({
      time: string,
      id: string,
      lineType: line23,
      messageType: [#CancelAction],
      name: string,
      reason: string,
      source: string,
      sourceId: string,
    })
  | @as("WasDefeated")
  WasDefeated({
      time: string,
      lineType: line25,
      messageType: [#Death],
      source: string,
      sourceId: string,
      target: string,
      targetId: string,
    })
  | @as("NetworkRaidMarker")
  NetworkRaidMarker({
      time: string,
      id: string,
      lineType: line28,
      messageType: [#WaymarkMarker],
      name: string,
      operation: string,
      waymark: string,
      x: float,
      y: float,
      z: float,
    })
  | @as("NetworkTargetMarker")
  NetworkTargetMarker({
      time: string,
      id: string,
      lineType: line29,
      messageType: [#SignMarker],
      name: string,
      operation: string,
      targetId: string,
      targetName: string,
      waymark: string,
    })
  | @as("NameToggle")
  NameToggle({
      time: string,
      id: string,
      lineType: line34,
      messageType: [#NameToggle],
      name: string,
      targetId: string,
      targetName: string,
      toggle: string,
    })
  | @as("Tether")
  Tether({
      time: string,
      id: string,
      lineType: line35,
      messageType: [#Tether],
      source: string,
      sourceId: string,
      target: string,
      targetId: string,
    })
  | @as("Map")
  Map({
      time: string,
      id: string,
      lineType: line40,
      messageType: [#ChangeMap],
      placeName: string,
      placeNameSub: string,
      regionName: string,
    })
  | @as("SystemLogMessage")
  SystemLogMessage({
      time: string,
      id: string,
      instance: string,
      lineType: line41,
      messageType: [#SystemLogMessage],
      param0: string,
      param1: string,
      param2: string,
    })

@tag("kind")
type parsed =
  | @as("event") Event({event: event})
  | @as("ignored") Ignored({reason?: string})
  | @as("invalid") Invalid({reason?: string})

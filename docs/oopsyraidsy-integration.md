# Combat Report design

사용자에게 표시하는 기능 이름은 **Combat Report**, 코드와 디렉터리 이름은 `combat-report`로 한다. 아래 상세 설계는 구현 제안이다. 이름을 제외한 수치와 초기 기능 범위는 구현과 실측 과정에서 조정할 수 있다.

## 사용자 경험

앱의 Combat Report 화면에서 전투 시도를 선택하고 시간순 기록을 본다. 진행 중인 시도는 계속 갱신하며, 끝난 시도는 종료 이유와 함께 남긴다. 실수 항목은 대상·기술·판정 내용을 보여주고, 사망 항목을 펼치면 직전 피격·회복·상태 효과와 관측 HP를 보여준다. 같은 공격에서 나온 실수 판정은 해당 공격 행에 연결한다.

초기 대상은 자신과 확인 가능한 로컬 파티원이다. 파티 정보가 부족하면 확인된 자기 기록을 제공하고, 해당 구간의 관측 한계를 표시한다. 피해자와 책임 대상은 별도 필드로 표현한다. 단순 피격 규칙은 피해자만 지정하며, 책임 대상은 이를 뒷받침하는 전용 규칙이 있을 때 지정한다.

첫 구현은 앱 안의 목록과 사망 상세를 제공한다. 기본 집계는 사망 수와 판정 종류별 발생 수다. 실시간 별도 오버레이, 소리, 디스크 저장, 외부 공유, 점수와 순위는 후속 제품 범위로 둔다. 재연결 전 완료된 보고서는 앱이 열려 있는 동안 유지하고, 앱을 다시 열면 새 이력을 시작하는 것이 초기 제안이다.

## 엔진 연결과 소유권

```text
ordered input
  → inputAdapter.step → source observation
      → combatReport.step → report changes
      → session.stepObserved × active encounters → alerts / timeline
  → routed frame
      → Combat Report store → list / death detail
      → existing live output
```

`router.step`이 Combat Report를 입력당 정확히 한 번 호출한다. 입력은 `prepare`가 만든 순서·시간 정보, source session의 현재 및 이전 world, typed `logEvent`, reset 및 불연속 정보다. 보고서 코드는 ACT 원문을 다시 파싱하지 않는다. 처리 결과는 `state.report`와 프레임의 `reportChanges`로 제공한다. 경보 출력에 실수 기록을 합치지 않는다.

| 소유자                                  | 책임과 수명                                                                           |
| --------------------------------------- | ------------------------------------------------------------------------------------- |
| `src/engine/combat-report/`             | 순수한 상태 전이, 판정, 최근 관측과 현재 시도. 입력 소스마다 한 인스턴스.             |
| `src/engine/log/action-effects.ts` 제안 | 기존 8개 효과 슬롯의 피해·회복 해석. 의미를 아는 경우만 수치를 반환하는 순수 함수.    |
| `src/content/combat-report/` 제안       | 보고용 콘텐츠 타입, 컴파일과 검색. 레지스트리는 구역 ID로 조회한다.                   |
| `encounters/**/report.ts` 제안          | 각 구역의 정적 보고 규칙. `encounter.ts`가 없는 디렉터리도 검색한다.                  |
| `src/lib/combat-report/` 제안           | 보고서 이력 저장, 선택·필터 상태, Svelte 화면. 연결이 바뀌어도 같은 store를 유지한다. |

파일 분리는 구현 크기에 맞춰 결정한다. 기존 actor ID 정규화, world 조회, TOML 카탈로그와 Zod 검증을 재사용한다. 보고서용 카탈로그 검색은 `encounter.ts` 존재에 의존하지 않도록 하고, 해당 구역의 `en.toml`·`ko.toml`에 보고서 메시지를 함께 둔다. 일반 메시지는 UI 카탈로그에 둔다. 로그의 기술명만 남은 경우 관측 이름으로 표시하며, 이를 번역된 이름으로 취급하지 않는다.

보고서의 스냅샷은 read-only다. 변경은 reducer가 소유한 새 상태로 반환한다. UI는 `upsertReport` 변경을 보고서 ID별로 적용한다. 같은 변경의 재적용은 결과를 바꾸지 않으며, tick마다 변경 없는 보고서를 복사하거나 다시 내보내지 않는다. 초기 구현은 직렬화 가능한 전체 보고서 스냅샷을 전달하고, 실제 측정에서 비용이 확인되면 세부 변경으로 나눈다.

## 데이터 계약

| 데이터        | 필드와 불변 조건                                                                                                                               |
| ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `ReportId`    | `sourceId`와 시도를 연 입력 sequence의 튜플. 소스가 바뀌면 같은 sequence도 다른 ID다.                                                          |
| `Report`      | 구역 ID, 시작·종료 시간, 시작 근거, 진행 상태, 종료 이유, 관측 한계, 당시 파티원, findings와 death reports.                                    |
| `Evidence`    | 소스 sequence, `elapsedMs`, 관측 종류, actor ID, 관측 당시 표시 이름, action/effect ID, 해석 가능한 양과 HP. 누락 값은 unavailable로 보존한다. |
| `Finding`     | report ID, rule ID, 발생 sequence, 피해자 ID로 만든 안정 ID. `warn` 또는 `fail`, 메시지 key와 값, 연결된 evidence ID, 선택적인 책임 대상 ID.   |
| `DeathReport` | 사망 sequence를 포함한 ID, 사망 대상, 관측 시각, 복사한 최근 evidence, 근거 종류와 연결된 finding ID.                                          |

사망 원인의 종류는 `explicitReason`, `lastObservedDamage`, `unknown`으로 구분한다. 첫 버전은 뒤의 두 종류를 구현하며, 전용 사망 원인 규칙을 도입할 때 첫 종류를 활성화한다. 마지막 피해는 관측된 마지막 피해라는 표현으로 보여준다. 피해량과 HP로 실제 사망 여부를 생성하지 않으며, 사망은 `WasDefeated` 관측에서만 생성한다. periodic damage도 최근 기록에 포함하고, 식별 가능한 마지막 피해 후보로 사용할 경우 upstream과의 의미 차이를 테스트에 명시한다.

완료 상태와 관측 품질은 독립적이다. 예를 들어 `endReason = wipe`와 `limitations = [joinedInProgress]`는 함께 존재할 수 있다. `endReason`은 `wipe`, `combatEnded`, `zoneChanged`, `playerChanged`, `sourceLost`, `manualReset`을 초기 값으로 삼는다. 클리어 식별 규칙이 준비될 때 `clear`를 추가한다.

## 전투 수명주기

상태는 `idle`, `active`, `closing`이다. 모든 기한은 입력의 `elapsedMs`로 계산하며, 엔진에서 wall clock이나 브라우저 타이머를 사용하지 않는다. live의 tick과 replay의 명시적인 마지막 tick이 같은 종료 결과를 만든다.

| 입력 또는 조건                                           | 전이                                                                                                                                                 |
| -------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------- |
| 관측된 전투 false → true                                 | 새 시도를 열거나, 선행 공격으로 열린 시도를 확인한다.                                                                                                |
| 최초 관측이 전투 true                                    | `joinedInProgress` 한계를 가진 시도를 연다.                                                                                                          |
| 전투 신호에 앞선, 확인된 파티원과 적 사이의 공격         | 임시 시도를 연다. 회복·상태 변화만으로 시작하지 않는다. actor 관계를 판단할 수 없으면 시작 근거로 사용하지 않는다.                                   |
| 전투 true → false 또는 Director wipe                     | `closing`으로 이동한다. wipe가 종료 이유에서 우선하며, 반복 관측은 새 시도를 만들지 않는다.                                                          |
| closing의 2초 동안 같은 구역·소스의 마지막 피격이나 사망 | 종료 중인 시도에 반영한다. 2초는 조정 가능한 초기 상수다.                                                                                            |
| closing 중 새 false → true                               | 이전 보고서를 확정하고 새 시도를 연다.                                                                                                               |
| closing 기한 경과                                        | 보고서를 확정하고 idle로 이동한다. wipe 후 공격만으로 재시작하는 것은 종료 신호부터 5초 동안 억제한다. 명시적인 새 전투 전이는 이 억제보다 우선한다. |
| 구역·플레이어 변경, sourceLost, 명시적 reset             | 현재 보고서를 해당 이유로 즉시 확정하고 최근 관측과 규칙 상태를 비운다. sourceLost에는 불완전 표시를 남긴다.                                         |
| combatStateUnavailable 또는 roster unavailable           | 가용성을 철회하고 한계를 기록한다. unavailable 자체로 전투 종료를 생성하지 않는다.                                                                   |

2초 종료 대기와 5초 재시작 억제는 로그 순서만으로 모호한 구간을 다루는 휴리스틱이다. 첫 버전의 한계로 문서화하고, 종료 직후 빠른 재시도 캡처로 조정한다. 명시적인 새 전투 전이 이후 도착한 과거 사망을 완전히 재분류할 수 있다는 보장은 하지 않는다. 구역·소스 경계는 지연 시간과 관계없이 항상 우선한다.

## 판정과 작성 API

초기 API는 네 가지 정적 규칙을 TypeScript 객체로 작성한다. 다음은 제안하는 작성 형태다.

```ts
export const report = {
  id: "r9s",
  zoneIds: ["529"],
  rules: [
    {
      id: "half-moon",
      kind: "damage",
      abilityIds: ["B377", "B378"],
      severity: "warn",
      messageKey: "report.halfMoon",
    },
  ],
};
```

구역 ID는 현재 R9S 정의의 16진수 값을 사용했다. 컴파일 단계는 구역 ID, 비어 있지 않은 ID 목록, 규칙 ID 중복, 메시지 존재 여부와 규칙별 필수 필드를 검사한다. `status`만 `effectIds`를 받고 나머지는 `abilityIds`를 받는 discriminated union으로 모델링한다. ID는 기존 정규화 규칙으로 처리한다.

| 종류     | 첫 버전의 판정 계약                                                                                                                                     |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `damage` | 해당 기술의 player-target attack flag가 관측됐을 때. upstream처럼 miss도 포함하며 양수 피해만 요구하지 않는다. 관측된 피격 종류와 수치를 함께 보존한다. |
| `status` | 해당 효과의 GainsEffect가 발생했을 때.                                                                                                                  |
| `share`  | 해당 기술의 line 22, attack flag, `targetCount > 1`일 때 각 대상에 판정한다.                                                                            |
| `solo`   | 해당 기술의 line 21, attack flag일 때 판정한다. line 22의 단일 대상은 첫 버전에서 제외하고 사망 상세도 같은 판정을 공유한다.                            |

`targetCount = 0`을 share로 취급하지 않는 점과 사망 상세의 solo 판정을 통일하는 점은 upstream과의 명시적인 차이다. 파티 필터로 packet targetCount를 재계산하지 않는다. shifted flag 해석은 피해 기록과 판정에서 같은 함수를 사용하며, upstream의 원래 첫 슬롯 정규식과 차이가 나는 사례를 fixture로 남긴다.

한 입력의 순서는 수명주기 처리, actor·피격 근거 기록, 규칙 평가, 사망 상세 생성, 출력 갱신으로 고정한다. 대상별 sequence는 모두 보존한다. 기술 ID나 타임스탬프만으로 deduplicate하면 연속타가 사라지므로 금지한다. 현재 입력 어댑터가 거부하는 중복 sequence를 보고서가 다시 처리하지 않는다. 다른 sequence로 실제 중복 로그가 들어오는지 확인되면 action sequence·source·target·target index를 포함한 검증된 키로 처리한다.

R10S의 상태 의존 규칙을 도입하는 시점에 순수 evaluator와 명시적인 state/result 계약을 추가한다. delay와 suppression은 source clock 기준으로 처리하고 pull 종료와 source loss에서 취소한다. 공통 trigger scheduling을 추출할지는 실제 작성 코드가 생긴 뒤 결정한다.

## 보존 한도와 표시

초기 제안은 actor당 최근 20초, 최대 512개 evidence와 현재 시도 전체 8,192개 evidence다. 사망 시 필요한 기록을 복사해 별도 사망 상세로 보존한다. 시도당 findings 2,048개, death reports 128개, UI 이력 20개 시도와 전체 evidence 65,536개를 상한으로 둔다. 실제 메모리 사용량은 fixture와 프로파일링으로 확인한다.

한도를 넘으면 오래된 항목부터 제거하고 해당 보고서에 `truncated`를 표시한다. 완결된 과거 시도를 먼저 제거하며, 현재 시도도 자체 상한을 지킨다. 잘린 기록의 통계는 저장된 기록 범위임을 표시한다. 파티·구역 변경 이후에 과거 evidence를 현재 world로 다시 해석하지 않는다.

앱 화면은 shadcn-svelte의 선택·탭·펼침 컴포넌트를 사용한다. 키보드로 시도와 사망 상세를 탐색할 수 있게 하고, severity를 색에만 의존하지 않는다. 진행 중에는 선택한 과거 보고서를 자동으로 바꾸지 않는다. UI 언어 변경은 보관된 메시지 key와 값을 다시 렌더링한다.

## 구현 단위와 완료 조건

1. **효과 해석과 보고서 reducer**. raw 21/22의 packed damage, shifted slots, miss, 0 피해, heal, 빈 값과 line 25를 검증한다. 실제 관측 HP와 가용성 정보를 유지한다.
2. **라우터와 replay 연결**. 구역 콘텐츠가 0개 또는 여러 개일 때 같은 보고서가 생성되는지 검증한다. 시작·전멸·지연 사망·재시도·source gap·중도 접속·마지막 tick fixture를 통해 live와 replay의 같은 계약을 확인한다. 재연결 시 이전 보고서 확정 후 store 유지도 포함한다.
3. **정적 콘텐츠와 UI**. R9S의 네 대표 사례와 R11S의 solo 사례를 작성하고 판정·사망 상세가 일치하는지 검사한다. 같은 이벤트 반복 적용, 연속타, 파티 탈퇴와 alliance 대상, 보존 한도 및 언어 변경을 확인한다.
4. **실제 ACT 캡처 비교**. 피해·대상 수·사망·전투 경계가 포함된 캡처에서 기대 보고서를 확인한다. 이 단계가 끝날 때 실사용 판정 정확도를 평가한다. 이식한 각 규칙에는 upstream revision과 의도적인 의미 차이를 남긴다.

웹 구현 시 `bun run check`, `bun run build`와 관련 behavior tests를 실행한다. C# 입력 변경이 필요해지면 `bun run check:dotnet`도 실행한다. 위 설계 단계의 검증 범위는 소스 대조와 문서 검토다.

## Source investigation

Inspected Rangbot at `4487d2b643926d7c123ff1dbf546f4783f33aae6` and the local cactbot checkout at `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`. OopsyRaidsy shows a small feed during combat and a fuller report afterwards. It records avoidable mechanics and uses recent observations to explain deaths. [Cactbot OopsyRaidsy guide](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/docs/OopsyraidsyGuide.md#L5-L16)

## Runtime boundary

Add one combat-report state per ordered input source. Advance it from the source observation returned by `inputAdapter.step` in `router.step`, before the router projects the active encounter sessions. The router already prepares and observes the input once and passes the shared world and parsed log to each zone-matched encounter. Put the report state beside those sessions so it receives the same evidence even in a zone without a Rangbot timeline, and processes it once when multiple encounters match. Start with a concrete report reducer and a router integration point. [Router](../src/engine/encounter-router.ts#L73-L135) · [Ordered input adapter](../src/engine/input/input-adapter.ts#L63-L92)

| Concern                                                                                 | Proposed owner                                                                                                                                                                                                                                   |
| --------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Input order, source identity, parsed observations and roster                            | Existing adapter and source session. Read the current typed log and world snapshot.                                                                                                                                                              |
| Pull identity and boundaries, recent evidence per actor, findings and completed reports | Combat-report reducer, keyed by source, with bounded evidence and report retention.                                                                                                                                                              |
| Encounter-specific avoidable damage, status and target-count rules                      | Zone-keyed reporting definitions, discovered independently from raidboss definitions. Co-locate a reporting file with an existing encounter when practical. Use one reporting registration path that also admits zones without raidboss content. |
| General death reporting and later cross-zone rules                                      | The same report reducer. Add shared rule definitions once a feature needs them.                                                                                                                                                                  |
| Live feed and pull review                                                               | Two views of the same report records. Start with an in-app report view, then add a live feed if needed.                                                                                                                                          |

The existing raidboss session has its own root-actor and reset rules, and its output expires or retracts with alert owners. A report should survive the reset that ends a pull, and can link a finding and its death evidence without rendering the same hit twice. Give findings stable IDs, actor IDs, optional rule and action/status IDs, severity, a message key with arguments, and source-sequence references to supporting observations. Store the evidence needed for display at observation time, since party names and roster membership can change before review. Render generic text and content labels through the existing TOML and i18next conventions. [Raidboss lifecycle](../src/engine/session/session-lifecycle.ts#L46-L74) · [Live alert delivery](../src/lib/live/live-output.svelte.ts#L130-L167) · [Translation contract](translation-contract.md) · [Cactbot death evidence linking](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/player_state_tracker.ts#L452-L513)

## Evidence and pull boundaries

| Area                      | What exists and what needs verification                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Damage and healing        | Lines 21/22 already provide eight raw effect slots, optional HP values within the snapshots (empty values mean unavailable), action sequence, target index and target count. Add a tested interpretation of the words used by reporting. Validate shifted flags, packed amounts, misses, invulnerability or absorption, healing, and missing values. Upstream's simple damage rule matches attack flags, including misses. Keep an observed attack distinct from confirmed HP loss. [Rangbot log schema](../src/engine/log/log-event.ts#L14-L32) · [Action fields](../src/engine/log/log-event.ts#L75-L112) · [Cactbot effect flags](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/oopsy_common.ts#L6-L67)                                                                      |
| Death                     | Line 25 supplies the death observation. Use recent action and periodic-effect observations to attach possible causes. Distinguish an explicit mechanic reason, the last observed damage and an unknown cause. HP snapshots can be missing or lag the damage. Repeated deaths need separate evidence windows. [Death schema](../src/engine/log/log-event.ts#L367-L376) · [Periodic effects](../src/engine/log/events/periodic-effects.ts) · [Cactbot death summary](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/death_report.ts#L85-L123)                                                                                                                                                                                                                                      |
| Party and alliance        | The typed roster distinguishes local party membership. Numbered line 11 may contain alliance IDs and its count cannot resolve the local subset. Make the initial local-party scope explicit, allow known self identity when the roster is unavailable, and leave unresolved actors out of party-only findings. Use reported packet target count for upstream share semantics even when the display is scoped to the local party. [World observations](../src/engine/world/world.ts#L59-L91) · [Roster schema](../src/engine/overlay/overlay-event.ts#L117-L145)                                                                                                                                                                                                                                                                   |
| Start, end and input loss | The Windows host already forwards combat and party observations. Use the observed in-game combat transition to open a pull and a supported Director wipe signal or combat exit to close it. Coalesce duplicate observations and test delayed final damage and deaths across the exit/wipe ordering. Treat mid-pull attachment and source loss as incomplete, and require an actual completion signal before labeling a clear. Cactbot has explicit hysteresis because these inputs can race. [Host snapshot forwarding](../dotnet/Rangbot.ActPlugin/GameInputSession.Snapshots.cs#L443-L453) · [Director wipe fixture](../src/engine/timeline/timeline-input.test.ts#L399-L427) · [Cactbot combat state](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/combat_state.ts#L20-L46) |

Evaluate every victim row of an action. The timeline input filters some multi-target actions to the first target because it is tracking the action itself. Oopsy reports individual victims. Give the report reducer the ordered frame clock for evidence windows and any later delays. Upstream also starts pulls from qualifying attacks, so a first version driven by combat transitions must test and document how it handles damage received before the first combat flag. [Timeline input](../src/engine/timeline/timeline-input.ts#L215-L233) · [Cactbot attack processing](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/damage_tracker.ts#L335-L401)

Use the same ordered router path for live and report replay. Current `replay.runOrdered` exercises a single encounter through the adapter, and the ACT capture replay inspects packet decoding. A report replay fixture needs the ordered input envelope, including zone, identity, combat state and roster observations. Live imports currently become ticks. If ACT log import is added later, feed an isolated replay source and preserve the live adapter's behavior. [Live connection](../src/lib/live/live-connection.svelte.ts#L157-L180) · [Ordered replay](../src/engine/replay.ts#L16-L26) · [ACT capture replay](../dotnet/Rangbot.ActPlugin/PacketCaptureSession.cs#L41-L85) · [Import handling](../src/engine/input/input-adapter.ts#L63-L74)

## First migration

1. Build the report lifecycle with bounded in-memory evidence and a single pull report. Verify death without usable damage, delayed death at combat exit, wipe followed by a new pull, zone and player changes, and source loss. Replay the same sequence with zero and multiple active raidboss definitions, checking that each finding appears once.
2. Port a representative R9S subset. Half Moon `B377`, Dead Wake `B367`, Flesh Wound `B7E` and Blast Beat Player `B376` cover damage warnings, failures, status gains and an accidental shared spread. Use R11S `B444` for the solo-stack case. Upstream's live share rule is line 22 with a target count other than one and its live solo rule is line 21 only. Its death detail can also label a line 22 with one target as solo. Record any chosen parity differences in tests. [R9S rules](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/data/07-dt/raid/r9s.ts#L7-L53) · [R11S rules](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/data/07-dt/raid/r11s.ts#L31-L48) · [Live rule semantics](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/damage_tracker.ts#L549-L645)
3. Compare against a matching Windows ACT capture with identifying fields removed from fixtures. Include a multi-target action, a one-target line 22, status gain, periodic damage, a death and a wipe. The vendored R9S and R10S cactbot fixtures are timeline authoring sources. [Fixture provenance](../tests/fixtures/cactbot/README.md)
4. Expand after the static rules are verified. R10S exercises status-driven custom logic and an explicit NPC-target exception. General double raise, missed buffs, mitigation and early pulls need broader observations and distinct validation. Once multiple zones repeat the same static migration, extend the existing import tooling to extract the ID maps and report unsupported custom rules for manual migration. [R10S rules](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/data/07-dt/raid/r10s.ts#L47-L99) · [General rules](https://github.com/Bing-su/cactbot/blob/e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b/ui/oopsyraidsy/data/00-misc/general.ts#L120-L286) · [Existing importer](../scripts/import-cactbot.ts)

Record the source revision and Apache-2.0 attribution as each rule set is ported. [Existing provenance policy](content-provenance.md) · [Cactbot license](licenses/cactbot-apache-2.0.txt)

This proposal is based on source inspection. Windows ACT delivery and the damage and pull semantics on a matching live capture still need validation.

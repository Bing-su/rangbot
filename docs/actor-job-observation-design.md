# 액터 직업 관측과 트리거 작성 인터페이스

상태: 구현 반영, 2026-11-07. 새 인터페이스와 관측 규칙을 엔진·호스트에 연결했다. 기존 [직업 데이터](player-jobs-design.md)는 그대로 사용한다. 실게임·Windows 호환성을 검증했다는 뜻은 아니다.

## 결정

트리거에는 **`world.player`와 `world.actor(actorId)`라는 읽기 전용 관측 뷰**를 제공한다. 뷰가 직업 관측과 정적 직업 정의를 연결하므로 작성자가 숫자 직업 ID를 꺼내 전달하지 않아도 된다. `world.actor(event.targetId)`는 이벤트의 대상이며, 게임에서 현재 선택한 대상을 뜻하지 않는다.

| 계층                              | 책임                                                        |
| --------------------------------- | ----------------------------------------------------------- |
| `jobs.get(number)`                | 직업 자체의 정적 정의. 현 구현 유지                         |
| 액터 직업 관측                    | 입력 정규화, 액터 ID 연결, 갱신·철회, 출처와 수신 시점 보존 |
| `world.player`, `world.actor(id)` | 콜백의 시점에 묶인 관측 조회와 간편 판정                    |
| 콘텐츠/response                   | 누가 어떤 알림을 받아야 하는지 결정                         |

기존 ID 인자 기반의 `jobs.isRole` 등은 별도로 추가하지 않는다. 해당 동작은 관측 뷰의 메서드로 제공한다. 사용자 예시의 객체 이름을 그대로 도입하는 대신, 이미 콜백에 전달되는 world를 확장해 별도 컨텍스트 조립을 줄이는 선택이다.

## 조사에서 확인한 입력

원본 코드·지원 경로·업스트림 근거는 [액터 직업 입력 조사](research/actor-job-sources.md)에 있다.

| 입력                     | 직업 표현                      | 사용할 의미                                                                 |
| ------------------------ | ------------------------------ | --------------------------------------------------------------------------- |
| PlayerStats              | 10진 숫자, 액터 ID 없음        | 현재 플레이어의 직업. 신원이 없을 때 임의 액터에 귀속하지 않음              |
| AddedCombatant / 03      | 선택적 16진 문자열             | 해당 ID의 새 관측 경계와 초기 직업. `"24"`는 36, 즉 BLU                     |
| CombatantMemory / 261 v1 | `Job` 키의 10진 문자열         | Add/Change/Remove. `"24"`는 24, 즉 WHM                                      |
| PartyChanged             | 멤버별 JSON 숫자 job와 액터 ID | 콜백에 포함된 각 멤버의 직업. 직접 파티·연합 범위는 별도 필드의 의미를 유지 |
| 번호형 party 목록        | ID와 인원수만 존재             | 직업 정보로 사용하지 않음                                                   |

261의 10진 표현은 Rangbot 네이티브 생산자뿐 아니라 고정한 OverlayPlugin revision의 byte Job 직렬화에서도 확인했다. 따라서 두 지원 생산자 사이에 별도 형식 설정은 필요하지 않다. 다른 필드의 표기를 추측해 Job에 적용하거나, 입력값에 따라 10/16진을 자동 감지하지 않는다.

게이지·CombatData·EnmityTargetData에도 관련 값이 있지만 이번 관측 원천에는 추가하지 않는다. 각 원천의 별도 수명까지 한 번에 합치지 않으며, 특히 플레이어의 선택 대상 정보를 이벤트 대상의 대용으로 쓰지 않는다.

### 먼저 해결할 생산자 문제

| 확인 사항                                                                                       | 구현 시 조치                                                                          |
| ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| [CombatantChanges](../src/Rangbot.Host/Input/CombatantChanges.cs)의 변경 유발 목록에 Job이 없음 | Job만 바뀐 성공적인 스냅샷도 261 Change를 발행하도록 수정하고 호스트 회귀 테스트 추가 |
| 액터 스냅샷 null은 레코드를 발행하지 않음                                                       | 삭제로 해석하지 않음. 이 설계가 지속적인 메모리 가용성을 보장한다고 설명하지 않음     |
| PartyChanged는 직업 변경을 포함한 payload 변경 때만 발행                                        | 동일 값의 성공한 poll은 새 확인 시각이 아님                                           |
| 액터 발행은 현재 후보 Global 빌드·메모리 경로와 game-combat 관측에 의존                         | 파서/설계 지원을 모든 지역·버전의 실시간 입력 보장으로 표현하지 않음                  |

새 host unavailable 이벤트나 주기적인 강제 재발행은 이번에 만들지 않는다. 필요하다면 별도의 가용성 계약으로 다룬다. 상위 생산자가 내보내지 않은 직업 변경은 조회 인터페이스가 복구할 수 없다.

## 액터별 저장과 선택

액터 ID별로 **마지막으로 채택한 직업 관측 하나**만 저장한다. 관측은 `job`, `source`, `elapsedMs`, `sequence`를 가진다. 숫자 범위는 0..255이며 미등록 ID도 원본을 유지한다. 정적 정의를 관측 상태에 복제하지 않고 조회 때 연결한다.

| 규칙                       | 결정                                                                                               |
| -------------------------- | -------------------------------------------------------------------------------------------------- |
| ID                         | 액터 키는 32비트 hex ID를 대문자 8자리로 정규화. 파티의 숫자 objectId와 텍스트 id도 같은 키로 연결 |
| 비액터 ID                  | 빈 대상, 0, E0000000은 미식별로 처리. 이름·직업으로 신원을 추정하지 않음                           |
| 잘못된 ID                  | 입력 경계에서 거부. 작성자가 조회에 잘못된 문법의 ID를 직접 전달한 경우 콘텐츠 호출 오류로 보고    |
| 새 직업값                  | 유효한 최신 수신 sequence의 관측으로 교체. 특정 원천을 항상 우선하지 않음                          |
| 같은 직업값의 새 직업 관측 | 실제로 Job을 포함한 레코드라면 수신 시점·출처 갱신                                                 |
| Job 없는 delta             | 기존 직업과 직업 관측 시점을 유지                                                                  |
| 같은 시각의 여러 입력      | timestamp 문자열이 아니라 기존 source sequence 순서로 처리                                         |
| 최신 원천 철회             | 현재 값이 그 원천에 의존할 때 제거. 과거 다른 원천의 직업을 되살리지 않음                          |

예: 03에서 PLD → PartyChanged에서 WHM → roster unavailable이면 **미관측**이다. 과거 PLD로 돌아가지 않는다. 반대로 마지막 값이 이후의 261에서 왔다면 roster unavailable로 지우지 않는다. 이 정책은 다중 원천의 과거 관측표와 복잡한 fallback 우선순위를 필요로 하지 않는다.

## 갱신·무효화 규칙

| 입력/상황                                 | 액터 직업 관측 처리                                                       | 관측 연속성                               |
| ----------------------------------------- | ------------------------------------------------------------------------- | ----------------------------------------- |
| 03 Add, 유효한 Job                        | 해당 ID의 이전 값을 버리고 새 직업 저장                                   | 새 generation                             |
| 03 Add, Job 비어 있음                     | 이전 직업을 버리고 미관측                                                 | 새 generation                             |
| 261 Add                                   | 이전 값을 버림. Job 있으면 저장, 없으면 미관측                            | 새 generation                             |
| 261 Change, 유효한 Job 한 개              | 직업 갱신. 관측이 없으면 새로 시작                                        | 유지 또는 새 generation                   |
| 261 Change, Job 없음                      | 아무 직업 갱신도 하지 않음                                                | 유지                                      |
| 261 Job이 중복·빈 값·범위 밖·잘못된 문법  | 원본은 보존하되 해당 직업은 불확실하므로 현재 관측 철회. 진단 기록        | 다음 유효 관측에서 새 generation          |
| 03/261 Remove                             | payload의 Job은 읽지 않고 해당 ID의 관측 제거                             | 종료                                      |
| PartyChanged의 유효한 멤버                | 직업 갱신. `inParty=false`라도 콜백에 있으면 그 액터의 증거로 사용        | 기존 ID 유지, 처음 관측하면 새 generation |
| 새 roster에서 빠진 멤버                   | 마지막 직업의 source가 roster인 경우만 철회. 다른 원천의 최신 관측은 유지 | 철회 시 종료                              |
| partyRosterUnavailable                    | 같은 방식으로 roster에 의존한 최신 직업만 철회                            | 철회 시 종료                              |
| 다음 roster/직업 레코드에 다시 등장       | 이전에 제거한 캐시에서 복원하지 않고 새 수신으로 시작                     | 새 generation                             |
| 유효한 0 또는 미등록 job                  | 숫자를 관측값으로 저장. 알려진 정의만 없음                                | 유지                                      |
| 액터 스냅샷 실패·입력 침묵·tick           | 삭제·재확인·직업 변경으로 추론하지 않음                                   | 유지                                      |
| 사망·HP 0·wipe·전투 종료·기믹/phase reset | 직업은 보존. 전투 기믹의 수명과 분리                                      | 유지                                      |
| 명시적 지역 진입, 같은 지역 재진입 포함   | 액터 직업과 미귀속 로컬 직업 모두 초기화                                  | 모두 종료                                 |
| sourceLost·sequence 단절·재연결           | 기존 입력 계약대로 world 초기화                                           | 모두 종료                                 |

Add는 ID 재사용 방어를 위한 **보수적인 새 관측 경계**다. 서로 다른 생산자의 중복 Add도 새 generation으로 취급한다. 이 때문에 지연된 보조 알림이 취소될 수 있으나, 오래된 액터와 같다고 추정하지 않는다. poll 사이에서 발생해 입력에 남지 않은 remove/re-add까지 식별할 수 있다는 보장은 없다.

261 Add의 Job 누락은 관측된 0이 아니다. 네이티브 Add는 기본값 0을 생략하므로 둘을 구분할 근거가 없다. Change의 명시적인 `Job:0`과 PartyChanged의 0은 실제 관측이다.

roster는 정상 스냅샷 단위로 검증한다. 32비트 범위를 벗어난 ID, 숫자/텍스트 ID 불일치, 유효한 액터 ID의 중복 등 모호한 스냅샷은 반영하지 않고 이전 roster 의존 직업을 철회해 진단한다. 0과 E0000000은 미식별이므로 여러 멤버가 공유해도 정상 멤버의 관측을 거부하지 않는다. 독립적인 03/261/PlayerStats 관측까지 일괄 삭제하지 않는다.

현재 ingress가 잘못된 overlay payload를 단순히 무시하는 경로도 있으므로, 구현 시 같은 연결에서 받은 잘못된 PartyChanged가 가용성 철회와 진단으로 이어지도록 입력 경계를 함께 연결해야 한다. 검증에 실패한 payload를 정상 roster로 통과시키는 것은 아니다. 일반적인 임의 오류를 모든 액터의 삭제로 확대하지 않는다.

### 로컬 플레이어 연결

| 상황                                        | 처리                                                                                                                      |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- |
| 신원 확정 전 PlayerStats                    | 로컬 전용 미귀속 슬롯에 저장. `world.player`는 사용할 수 있지만 actor ID와 generation은 없음                              |
| 최초 primary ID 확정                        | 미귀속 PlayerStats와 이전 roster 의존 값을 버리는 기존 정체성 규칙 유지. ID로 이미 관측한 03/261 사실은 유지 가능         |
| 신원이 알려진 PlayerStats                   | 그 액터의 단일 관측 슬롯을 갱신. 로컬 전용 슬롯과 서로 다른 직업을 보관하지 않음                                          |
| `world.actor(id)`가 현재 플레이어 ID와 같음 | `world.player`와 같은 직업 근거를 반환                                                                                    |
| primary ID 교체/상실                        | 새 직업 캐시는 전체 초기화. 이전 캐릭터·장면의 직업을 재사용하지 않음. 다른 world 필드의 기존 수명까지 변경하는 것은 아님 |
| 같은 ID의 이름만 갱신                       | 직업을 철회하지 않음                                                                                                      |
| 로컬 actor Remove/새 Add                    | 다른 액터와 같은 규칙 적용. 오래된 PlayerStats로 자동 fallback하지 않음                                                   |

기존 `session.job`, `session.role`을 계속 사용하는 동안에는 **모든 입력 반영 후 동일한 로컬 직업 선택 결과에서 도출**한다. PlayerStats 처리에서만 갱신하면 roster로 바뀐 직업과 audience/response가 서로 달라지므로 안 된다. 장기적으로 저장 필드 자체를 없앨 필요가 있는지는 이번과 분리한다.

## 구체적인 작성 인터페이스

아래는 구현된 인터페이스의 계약을 요약한 선언이다.

```ts
type ActorJobObservation = Readonly<{
  job: number;
  source: "playerStats" | "addedCombatant" | "combatantMemory" | "partyRoster";
  elapsedMs: number;
  sequence: number;
}>;

type ActorJobResult =
  | Readonly<{ kind: "unobserved" }>
  | Readonly<{
      kind: "available" | "stale";
      ageMs: number;
      observation: ActorJobObservation;
      definition: JobDefinition | undefined;
    }>;

type ActorView = Readonly<{
  id: string | undefined;
  generation: number | undefined;
  job: (maxAgeMs?: number) => ActorJobResult;
  isRole: (role: CombatRole, maxAgeMs?: number) => boolean;
  isCategory: (category: JobCategory, maxAgeMs?: number) => boolean;
  hasCapability: (capability: JobCapability, maxAgeMs?: number) => boolean;
}>;

// 기존 world 조회들에 추가하는 작성 표면이다.
type ActorQueries = Readonly<{
  player: ActorView;
  actor: (id: string) => ActorView;
}>;
```

| 반환·기능         | 계약                                                                                                                                                     |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `world.player`    | 항상 뷰를 제공. 신원·직업이 없어도 optional chaining은 필요 없음                                                                                         |
| `world.actor(id)` | 조회만 하며 캐시를 만들지 않음. 관측이 없는 유효 ID도 뷰를 반환                                                                                          |
| `id`              | 알고 있는 정규화된 ID. 로컬 신원이 없거나 비액터 sentinel이면 undefined                                                                                  |
| `generation`      | 현재 관측 연속성을 나타내는 시작 sequence. 최초 Add/양성 직업 관측에서 부여. 제거 후 동일 ID가 재관측되면 달라짐                                         |
| `job()`           | 기존 freshness와 같은 available/stale/unobserved. 상세 관측에 raw 숫자와 source/sequence/elapsedMs, 결과에 `definition: JobDefinition \| undefined` 제공 |
| boolean 메서드    | available이고 알려진 정의가 조건을 만족할 때만 true. 나머지는 false                                                                                      |
| `maxAgeMs`        | 생략하면 마지막 관측을 사용. 지정하면 기존 비음수 정수 밀리초 검증과 경계 규칙 재사용                                                                    |

간편한 boolean은 false의 이유를 숨긴다. UI·진단이나 unknown 전용 출력을 원하면 `job()`으로 분기한다. 미등록 ID와 0은 available 관측일 수 있으며 definition만 없다. “관측 없음”으로 바꾸지 않는다. 별도 invalidated 상태·무효화 tombstone 저장은 추가하지 않는다. 명시적인 철회 뒤에는 unobserved이며 이유는 진단 경로로 남긴다.

generation은 영구적인 게임 캐릭터 ID가 아니다. 관측이 끊겼다가 복구되어도 바뀔 수 있으며, 같은 값은 관측 가능한 경계가 없었다는 뜻이다. 삭제된 레코드를 역사로 보관하지 않고 새 수신 sequence에서 다시 시작하므로, 사용이 끝난 액터에 무효화 마커가 무한히 쌓이지 않는다. Job 없는 Add 레코드는 실제 Remove나 지역/소스 초기화까지 해당 장면의 경계로 보관한다.

이 세 메서드는 world/시계를 이미 결합한 뷰에만 제공한다. `isTank`, `canSilence` 등 개별 함수나 source/target 자동 별칭, 파티 배정, 번역 메서드는 추가하지 않는다. 이름·현지화된 직업명·플레이어 이름을 신원 키로 사용하지 않는다.

### 콜백 시점과 저장 제한

기존 `world.queries(snapshot, atMs)`에서 뷰를 구성한다. condition은 해당 입력을 반영한 관측, guard/postRun/resolve는 엔진이 선택한 실행 시점의 관측을 사용한다. 나중 입력이 이전 deadline을 앞질러 보이지 않게 하는 기존 [스케줄 처리](../src/engine/session/session-encounter-log-rules.ts)를 유지한다.

뷰는 그 콜백의 불변 스냅샷이다. 이후 입력을 자동으로 따라가지 않으며 조회에서 호스트 I/O를 실행하지 않는다. state/capture에는 뷰나 메서드를 저장하지 않고 ID·generation 같은 기존 문자열/숫자만 저장한다. 다음 콜백에서 제공된 world로 다시 조회한다.

지연된 이벤트의 `event.targetId`는 원래 이벤트의 ID다. 이후 같은 ID의 액터가 교체되면 단순 재조회만으로는 원래 대상을 확인할 수 없다. 동일 대상을 전제로 하는 지연 로직은 아래처럼 generation을 함께 확인한다.

## 실제 트리거 작성 예시

아래 코드는 **현재 존재하는 이벤트·콘텐츠 구조에 새 인터페이스를 적용한 예시**다. Summerford 조건은 실제 적용했으며, 지연 알림의 작성 타입·컴파일·실행은 [동작 테스트](../src/engine/world/actor-job-triggers.test.ts)로 검증한다. R1N 보조 알림은 예시이며 실제 encounter의 기믹 정책은 변경하지 않는다. 새 메시지를 사용하는 예시는 카탈로그 선언도 함께 필요하다.

### 1. Summerford의 기존 silence probe 교체

현재 [조건](../src/content/encounters/00-misc/summerford-test/encounter.ts)의 관측 분기와 ID 조회가 사라진다. 로그 별칭과 번역 키는 그대로 사용한다.

```ts
{
  id: "silence-probe",
  eventKind: "gameLog",
  match: { code: "0038", text: { logText: "showSilence" } },
  condition: ({ world }) => world.player.hasCapability("silence"),
  alert: { messageKey: "silenceAvailable" },
}
```

이 조건은 실제 차단 스킬의 준비 상태를 검사하지 않는다. 캐릭터 ID를 모르는 초기 상태라도 유효한 로컬 PlayerStats가 있으면 판정할 수 있다.

### 2. R1N 탱크버스터의 대상 직업을 읽는 보조 알림

[Biscuit Maker](../src/content/encounters/07-dt/raids/r1n/encounter.ts)의 실제 cast ID `934A`를 사용한다. 원래 `responses.tankBuster()`는 유지하고, 별도 보조 규칙을 작성한다는 가정이다. 대상 직업을 모른다는 이유로 기존 공통 경고를 숨기지 않는다.

```ts
{
  id: "biscuit-maker-healer-reminder",
  eventKind: "StartsUsing",
  match: { abilityId: "934A", source: "Black Cat" },
  condition: ({ world, event }) =>
    world.player.isRole("healer") &&
    world.actor(event.targetId).isRole("tank"),
  alert: { messageKey: "prepareTankHealing" },
  resolve: ({ event }) => ({ player: event.target }),
}
```

대상은 시전 레코드의 targetId로 명시했다. actor job 조회는 캐시만 읽는다. NPC/미등록 직업/미관측 대상이면 보조 조건이 false다. 번역은 완전한 문장을 소유하며 원본 target 이름을 단순 값으로 받는다.

```toml
# en.toml [messages]: 문장이 이름의 위치와 표현을 결정한다.
prepareTankHealing = "Prepare to heal {{player}}"
```

```toml
# ko.toml [messages]: 기존 i18next 조사 처리를 사용한다.
prepareTankHealing = "{{player, josa-을/를}} 회복할 준비"
```

### 3. 같은 보조 알림을 지연할 때 대상 교체 방어

다음은 2번의 대체 규칙이다. 직업은 실행 시점에 다시 판단하고, 대상 ID의 관측 연속성이 바뀌었다면 취소한다. 단순한 즉시 조건에는 이 capture가 필요하지 않다.

```ts
{
  id: "biscuit-maker-healer-reminder",
  eventKind: "StartsUsing",
  match: { abilityId: "934A", source: "Black Cat" },
  delayMs: 1000,
  capture: ({ world, event }) => {
    // ID가 재사용되면 원래 대상에게 보낸 알림으로 취급하지 않는다.
    const generation = world.actor(event.targetId).generation;
    return generation === undefined ? {} : { targetGeneration: generation };
  },
  guard: ({ world, event, capture }) => {
    const recipient = world.actor(event.targetId);
    return typeof capture.targetGeneration === "number" &&
      recipient.generation === capture.targetGeneration &&
      recipient.isRole("tank") &&
      world.player.isRole("healer");
  },
  alert: { messageKey: "prepareTankHealing" },
  resolve: ({ event }) => ({ player: event.target }),
}
```

직업 변경만으로 generation을 바꾸지는 않는다. 따라서 대상이 같은 상태에서 직업이 바뀌면 guard가 새 직업으로 판단한다. 최초 관측이 없었던 대상을 지연 중 새로 관측한 경우에는 원래 액터와의 연속성을 증명하지 못하므로 이 예시는 출력하지 않는다.

### 4. 미등록 직업을 진단할 때

```ts
const sample = world.actor(event.targetId).job();
if (sample.kind !== "available") {
  return { diagnostic: "insufficientEvidence" };
}
if (sample.definition === undefined) {
  // 미등록 숫자를 보존해 진단하고, 정상 직업명을 만들어 내지 않는다.
  return { alerts: [{ messageKey: "unknownActorJob", values: { job: sample.observation.job } }] };
}
return { alerts: [{ messageKey: "actorJob", values: { job: sample.observation.job } }] };
```

이 예시는 postRun 본문이며 `outputMessages: ["unknownActorJob", "actorJob"]`와 두 언어의 메시지 선언이 필요하다. 정상 직업명은 기존 숫자 기반 번역을 사용한다. UI 언어·콘텐츠 언어·로그 언어 선택은 기존 계약대로 분리하고, ActorView에는 번역된 이름을 저장하지 않는다.

## 구현 범위와 완료 기준

| 순서 | 변경 위치                                | 내용                                                                                   |
| ---- | ---------------------------------------- | -------------------------------------------------------------------------------------- |
| 1    | CombatantChanges와 호스트 검사           | Job 단독 변화 발행, default 생략과 unavailable 동작의 회귀                             |
| 2    | world의 액터 직업 관측 모듈              | 03/261/PartyChanged/PlayerStats 정규화, 마지막 관측과 generation, 철회                 |
| 3    | world/session/input-adapter              | 지역·소스·정체성 경계 연결. session.job/role을 같은 선택 결과에서 도출                 |
| 4    | world queries·authoring 타입·기존 호출부 | player/actor 뷰 추가. 기존 localJob 호출을 새 job 결과로 함께 이전하고 old helper 제거 |
| 5    | Summerford·문서·fixtures·tests           | 실제 간편 조건 적용. R1N 보조 알림은 예시이며 실제 콘텐츠에 추가하지 않음              |

| 검증        | 대표 입력과 기대 결과                                                                       |
| ----------- | ------------------------------------------------------------------------------------------- |
| 인코딩      | 03 `24` → BLU, 261 Job `24` → WHM. 범위 밖·중복·빈 pair 거부                                |
| delta       | Job 없는 Change가 관측 시각을 갱신하지 않음. Job만 바뀐 host read는 발행                    |
| 단일 선택   | 03 PLD → roster WHM → roster unavailable이 PLD로 되돌아가지 않음                            |
| 원천 철회   | roster 이후 261 최신값은 roster unavailable에도 유지. 다음 정상 roster 수신은 새 양성 증거  |
| 생명주기    | Remove의 Job 무시, Job 없는 Add가 이전 값 제거, 중복 Add, ID 재사용과 generation 변화       |
| 로컬 연결   | ID 없는 PlayerStats, 최초 ID 확정, 교체/상실, actor(local ID)와 player 일치                 |
| 역할 일관성 | roster/261 직업 변경 직후 player 뷰·session.role·audience·response가 같은 역할 사용         |
| 시간        | 동일 elapsedMs의 sequence 순서, sparse tick의 과거 deadline, stale 경계, reset 후 유지      |
| 지연        | 제거/재등장 사이에 잡힌 알림 취소. 같은 generation의 직업 변경은 실행 시점으로 판단         |
| 실패        | roster 중복 ID/불일치, source gap·reconnect, 누락된 입력이 역할을 발명하지 않음             |
| 표현        | unknown 숫자 유지, 기존 en/ko 직업명·조사·언어 선택 유지                                    |
| 검사        | 관련 동작 테스트, `bun run check`, `bun run build`, C# 수정으로 `bun run check:dotnet` 포함 |

호스트 수정과 엔진 구현을 반영했으며 Windows/실게임 검증은 수행하지 않았다. 과거 캡처에 없는 입력은 보충하지 않으며, 관측 부재가 많은 replay에서는 간편 조건이 false일 수 있다. 직업 관측의 검증 실패는 `world.jobDiagnostics()`에서 최신 처리 결과만 확인할 수 있다.

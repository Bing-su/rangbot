# 플레이어 직업 데이터 설계

상태: 구현 반영, 2026-11-06. 직업 상수·TOML·조회와 기존 역할 판정 및 Summerford 예시를 연결했다. 검증 범위와 실행 결과는 구현 작업 보고를 따른다.

## 방향

사람이 직업 약어로 읽고 작성하며, 엔진은 숫자 ID로 처리한다. 직업별 특성은 TOML로 관리한다. 타입은 작성 중 오타를 잡는 수준으로 사용하고, 외부 데이터는 Zod로 검증한다. 번역은 기존 i18next 흐름을 유지한다.

이 설계는 앞서 제안한 직업 데이터 코드 생성과 메시지 변수별 의미 타입 강제를 대체한다. 새 생성기·전용 번역 인터페이스·branded ID는 만들지 않는다.

## 데이터 구성

| 위치                             | 책임                                | 작성 방식                                                  |
| -------------------------------- | ----------------------------------- | ---------------------------------------------------------- |
| `src/resources/ffxiv/job-ids.ts` | 공식 영문 약어와 숫자 ID의 대응     | `jobIds = { GLA: 1, ..., PLD: 19, ..., BST: 43 } as const` |
| `src/resources/ffxiv/jobs.toml`  | 직업별 분류·리미티드 여부·능력      | 약어를 키로 하는 레코드                                    |
| `src/resources/ffxiv/jobs.ts`    | TOML 검증과 숫자 ID 조회            | `jobs.get(id)`                                             |
| 기존 `game-data/jobs/*.json`     | 지역별 직업명·원본 Role·버전        | 기존 수집기 출력                                           |
| 기존 번역 카탈로그               | 역할 설명과 사용자에게 보여 줄 문장 | 기존 TOML/i18next                                          |

숫자 대응은 작은 TypeScript 상수표 한곳에서 관리한다. TOML에는 ID나 번역 이름을 중복 작성하지 않는다. `JobAbbreviation`은 `keyof typeof jobIds`에서 얻는다. category/capability의 타입은 Zod 스키마에서 도출한다.

```toml
[source]
revision = "e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b"

[PLD]
category = "tank"
capabilities = ["stun", "silence"]

[BST]
category = "melee"
limited = true
capabilities = ["stun", "silence", "sleep", "cleanse"]
```

실제 파일은 기본 클래스·제작·채집을 포함한 전체 알려진 직업을 선언한다. category는 tank/healer/melee/physicalRanged/magicalRanged/crafter/gatherer 중 하나다. 전투 역할은 category에서 도출한다. limited는 생략 시 false이며 capabilities는 빈 배열도 명시한다.

능력은 직업별로 명시한다. 예를 들어 BST가 melee에 속해도 feint를 자동 부여하지 않는다. 별도의 상속·예외 규칙 언어는 필요하지 않다.

## 적당한 타입 안전성

| 항목             | 적용 수준                                                              |
| ---------------- | ---------------------------------------------------------------------- |
| 코드의 직업 참조 | `jobIds.PLD` 사용. 약어 오타를 컴파일러가 검사                         |
| 분류와 능력      | 닫힌 문자열 타입으로 오타 검사                                         |
| 직업별 TOML      | 로딩 시 Zod와 대응 검사로 오타 약어·누락 직업·잘못된 값·중복 능력 거부 |
| 숫자 ID 대응     | 상수표의 ID 고유성과 대표/전체 기대 대응을 테스트                      |
| 외부 입력        | 기존 Zod 검증 유지. job은 number로 보존                                |
| 조회             | `jobs.get(number)`는 정의 또는 undefined 반환                          |
| 번역 키와 변수   | 기존 작성·검증 도구를 사용. 새 의미 타입이나 생성기를 추가하지 않음    |

```ts
// 작성자는 약어를 읽고 엔진은 숫자를 비교한다.
const isPaladin = observedJob === jobIds.PLD;
const definition = jobs.get(observedJob);
const hasSilence = definition?.capabilities.includes("silence") === true;
```

정의는 id, abbreviation, category, combatRole, limited, capabilities를 제공한다. 읽기 전용 타입으로 공개하고 내부 조회 Map을 노출하지 않는다. 역할별 predicate를 여러 개 만들지 않는다.

미등록 ID와 0은 정의가 없지만 원본 관측 숫자는 유지한다. 제작·채집 직업은 알려진 정의가 있으며 combatRole만 없다. 직업을 모르는 상태를 능력이 없는 상태와 혼동하지 않도록 정의 유무를 확인한다. 콘텐츠 조건에서는 기존 available/stale/unobserved 정책을 먼저 적용한다.

## i18n

| 구분                        | 처리                                      |
| --------------------------- | ----------------------------------------- |
| 내부 약어                   | 공식 영문 대문자 약어. 번역하지 않음      |
| UI의 직업명                 | UI 언어로 기존 숫자 ID 기반 이름 조회     |
| 알림·타임라인·음성의 직업명 | 콘텐츠 언어로 조회. UI 언어와 독립        |
| 로그 매칭                   | 로그 언어 사용. 표시 언어로 추론하지 않음 |
| 문장·역할 설명              | 기존 번역 카탈로그에서 관리               |
| 번역 누락                   | 기존 fallback/missing 정책 사용           |

기존 `job.<ID>` 키와 Summerford의 동적 중첩 번역을 유지한다. 메시지 변수는 기존 숫자/문자열 계약을 사용하며 `unknown` 같은 기존 표현을 금지하지 않는다. 번역의 키 존재·변수 일치와 실제 직업명 출력은 기존 검증 및 대표 동작 테스트로 확인한다.

엔진 상태에는 번역된 직업명을 저장하지 않는다. 직업명과 문장을 직접 연결하지 않고 카탈로그가 어순과 한국어 조사를 처리하게 한다. 번역 문자열로 직업을 판정하지 않는다. 현지 약어 표시를 위한 새 데이터 수집은 이번 범위에 넣지 않는다.

## cactbot에서 가져올 특성

| 항목    | 기준                                                          |
| ------- | ------------------------------------------------------------- |
| 분류    | 탱커·힐러·근접·물리 원거리·캐스터·제작·채집, 기본 클래스 포함 |
| limited | BLU, BST                                                      |
| stun    | 탱커 + 근접 DPS + BLU                                         |
| silence | 탱커 + 물리 원거리 + BLU + BST                                |
| sleep   | 힐러 + 캐스터 + BST                                           |
| cleanse | 힐러 + BRD + BLU + BST                                        |
| feint   | 근접 DPS 중 BST 제외                                          |
| addle   | 캐스터 DPS                                                    |

표의 집합 표기는 설명용이며 TOML에는 직업별 최종 목록을 작성한다. 기준 revision은 `e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b`다. [상세 조사](research/cactbot-job-traits.md)에 소스와 대표 사용처가 있다.

이 목록은 직업의 정적 특성이다. 레벨·스킬 습득·리캐스트·선택 스킬·대상 내성에 따른 현재 사용 가능 여부를 보장하지 않는다. 부활·순수/보호막 힐러·LB 특성은 조사한 공통 유틸리티 범위 밖이며 이번에 추가하지 않는다.

## 구현 범위와 검증

| 순서 | 영향 범위                                | 완료 조건                                                  |
| ---- | ---------------------------------------- | ---------------------------------------------------------- |
| 1    | job-ids.ts, jobs.toml, jobs.ts           | 전체 알려진 직업과 특성 선언, 입력 검증, 숫자 ID 조회      |
| 2    | world/session/session-state, job-role.ts | 공통 조회로 역할 판정. 기존 jobRole 제거 및 타입 의존 정리 |
| 3    | gauge 선언과 내부 직업 참조              | `Job: jobIds.PLD`처럼 작성. 출력과 레이아웃은 유지         |
| 4    | Summerford 예시·관련 문서와 테스트       | 관측 확인 후 특성을 사용하는 조건과 기존 번역 동작 검증    |

| 검증           | 사례                                                                           |
| -------------- | ------------------------------------------------------------------------------ |
| 직업 데이터    | ID 고유성·약어 대응·전체 분류, 잘못된 TOML 거부                                |
| 특성           | 전체 직업×6능력의 독립 기대표. BST feint 제외, BLU와 BRD 예외                  |
| 관측           | 미등록 ID·0·제작·채집, available/stale/unobserved, 플레이어 교체               |
| 번역·기존 기능 | en/ko 직업명, UI/콘텐츠/로그 언어 분리, 역할 audience/response, 게이지 fixture |
| 프로젝트 검사  | 관련 동작 테스트, `bun run check`, `bun run build`                             |

로그 문자열·IPC JSON·외부 캡처 fixture의 숫자는 보존한다. 숫자 대응을 검증하는 기대값도 숫자로 유지한다. C# 호스트, 기존 저장 데이터, 번역 키, 게임 리소스 수집기와 스냅샷 형식은 이번 작업으로 바꿀 필요가 없다.

## 함께 사용할 유틸리티 설계

구체적인 작성 인터페이스와 액터별 갱신·무효화 규칙은 [액터 직업 관측 설계](actor-job-observation-design.md)를 따른다. ID를 매번 넘기는 초기 함수 제안 대신 `world.player`와 `world.actor(id)`를 구현했다.

## 근거와 한계

| 근거                                                                                              | 확인 사항                                   |
| ------------------------------------------------------------------------------------------------- | ------------------------------------------- |
| [공식 약어 문서](https://na.finalfantasyxiv.com/lodestone/playguide/db/text_command/19a6c51f41d/) | 영문 직업·클래스 약어                       |
| [현재 직업 집합](../src/resources/ffxiv/jobs.ts), [공통 조회](../src/resources/ffxiv/jobs.ts)     | 숫자 ID 기반의 공통 직업 메타데이터 조회    |
| [world](../src/engine/world/world.ts)                                                             | 관측 출처·시각과 신선도 정책                |
| [번역 처리](../src/engine/content.ts), [번역 계약](translation-contract.md)                       | 숫자 키, 언어 선택, fallback과 참조 검증    |
| [기존 타입 생성기](../src/engine/authoring/authoring-types.ts)                                    | 키·변수 이름 검증과 string/number 변수 타입 |
| [cactbot 조사](research/cactbot-job-traits.md)                                                    | 고정 revision의 ID와 특성 및 예외           |

컴파일 시 TOML의 모든 값을 아는 것은 아니다. 대신 로딩 시 명확히 실패하게 하고 동작 테스트로 보완한다. 번역 변수에 잘못된 의미의 숫자를 전달하는 것까지 타입으로 막지는 않는다. 이 정도를 이번 작업의 의도적인 타협점으로 둔다.

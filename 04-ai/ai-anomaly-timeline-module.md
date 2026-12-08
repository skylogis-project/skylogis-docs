# AI 활용 모듈 — 온프레미스 로컬 LLM 보안분석 (SKY-AI01)

> **담당:** R-AI · **코드:** `ai/` (레포 `skylogis-ai`, 장비 작업 폴더 `~/skylogis-ai/`) · **근거:** `../00-ssot/project-plan.md` §5.2 · **상태:** 노드 구축 및 Phase 2 전체 파이프라인·ONP-09 검증·보고서 추출·Streamlit 3탭 대시보드 구현 완료, AI-05·AI-07 실장비 PASS, AI-06 샘플 검증 완료(12/16 실데이터 Wazuh 대조 대기). D-53 상시 경보 트리아지(§4.1) 구현·`SKY-AI01` systemd 상시 가동, `pytest` 178/178 PASS(개발 PC·`SKY-AI01`, 브랜치 `feat/triage-d53`, 2026-12-08), AI-08 진행 중·미결 §4.1.1 (기준일 2026-12-08)
> 원본 "05 로컬 LLM 보안분석 도입 세부계획서 V1.2"를 이 문서로 합쳤다. 설치 절차는 [`local-llm-setup-guide.md`](local-llm-setup-guide.md), 실측값은 [`local-llm-build-log.md`](local-llm-build-log.md).
> 문서 작성 보조가 아니라 **관제·분석 파이프라인에 직접 결합**한다. 사람이 실행하지 않고 **상시 자동으로 돌며 Wazuh 경보를 1차 판정(트리아지)** 한다(D-53). AI 출력은 언제나 **초안**이며, 근거 ID가 확인된 항목만 보고서에 들어간다.

## 1. 도입 목적과 원칙

### 1.1 왜 로컬 LLM인가

DFIR 원시 로그에는 고객·임직원 개인정보(`shipment_recipients`, `employees`), 노출된 자격증명(설정파일 DB 계정, 탈취된 AD 해시), 사내 네트워크 구조와 AD 계정 체계가 그대로 들어 있다. 실제 기업에서 이를 외부 클라우드 AI에 올리면 개인정보 제3자 제공·국외 이전과 방어 체계 노출 문제가 생긴다. 또 폐쇄 관제망에서는 외부 API 호출 자체가 안 된다. 그래서 관제망 스위치에 직결한 독립 로컬 LLM 노드에서 **외부 송신 0바이트**로 경보 트리아지·초동 분석·보고서 초안을 자동화한다. 경보와 그 주변 맥락(계정, 내부 IP, AD 구조)을 상시로 넣어야 하므로 마스킹 후 외부 API로 보내는 방식으로는 대체할 수 없다(D-49 ①은 분석을 위해 계정명·업무 메일·`EMP-xxx`를 일부러 남긴다).

### 1.2 솔루션 분류

보안 솔루션 3종 제한 원칙을 지킨다. 로컬 LLM 노드는 인라인 차단 솔루션이 아니라 Volatility 3·EZ Tools와 같은 **읽기 전용 관제·분석 보조 도구**다(`project-plan.md` §2.1). 경보를 차단·삭제하지 않고 Wazuh 설정도 바꾸지 않으며, 판정 라벨과 룰 초안만 낸다(D-53 ⑤).

### 1.3 역할 분담 — 결정론적 코드 + 로컬 LLM

8B급 모델에 수만 줄 로그를 그대로 넣으면 컨텍스트 초과와 수치·시각 오류가 생긴다. 그래서 연산을 나눈다.

| 구성 | 맡는 일 |
| --- | --- |
| **결정론적 전처리** (Python + DuckDB, CPU 16스레드) | UTC 정규화·정렬, 식별 키(`trace_id`, `request_id`, 원 IP `10.30.20.10`, 계정명) 확정 조인, 반복 이벤트 버스트 압축(폴딩), 피해 지표 정확 집계(워터링홀 다운로드 건수, `shipment_recipients` 유출 행 수, `.SKYLOCK` 변경 파일 수), 민감정보 1차 마스킹 |
| **로컬 LLM** (8B, RTX 4050 6GB) | ⓪ 처음 보는 경보 패턴의 트리아지 판정(정상·의심·판단 불가, §4.1) — 코드가 고른 원본 줄을 읽고 조회 도구로 추가 증거를 요청. 압축된 사건 번들(1~3K 토큰)을 받아 ① 클라우드↔온프레미스 인과 가설·침투 서사 요약 ② ATT&CK 기법 매핑 ③ 경영진 요약·ISMS-P 대조 문안 ④ 난독화 명령·스크립트 해설 |
| **Citation & Numeric Guard** | LLM 출력의 모든 주장에 원본 로그 고유 ID(`request_id`, `eventRecordID` 등) 인용을 강제한다. 입력 번들과 사실 지표(`facts.json`)에 없는 ID·숫자·시각은 자동으로 찾아 제거한다 |

## 2. 설계 결정

| 항목 | 결정 | 근거 |
| --- | --- | --- |
| 장비 | **노트북 C = ASUS TUF Gaming A14 (`FA401UU-RG032`)** AI 전용. Windows 11 Home과 멀티부팅, Ubuntu 24.04 LTS를 142GB `ext4` 단일 파티션에 **직접 설치**(VM 아님) | D-31 |
| 호스트명 | 문서 `SKY-AI01`, OS `sky-ai01` (설치 화면이 소문자만 허용) | 명명 규칙 D-10 |
| 네트워크 | USB 유선랜 → 관제망 L2 스위치, `10.20.40.20/24`, 게이트웨이·DNS 없음. 구축·개발 중 Wi-Fi 동시 연결 + 상시 UFW 적용, 분석·시연 시 **Wi-Fi OFF로 관제망 단독 격리** | `hosts-and-network.md` §4·§6, D-46 |
| 입력 데이터 | Wazuh `alerts.json`(판정 대상) + `archives.json`(판정 맥락 조회), 일별 `.json.gz` 포함. SSH 읽기 전용 **증분 수집** | D-31, D-53 ② |
| 실행 | **상시 자동 실행**(주기적 증분 수집 → 트리아지 → 사건 분석·보고서 갱신). 사람 수동 실행 없음. 주기는 `settings.yaml`, 구현 실측 후 기록 `<미정>` | D-53 ① |
| S3 증거 로그 | AI 입력에서 제외. 웹 로그는 웹 EC2 Wazuh 에이전트로 이미 들어온다. `r53-query` 등 S3 전용 증거는 보고서에 사람이 직접 인용 | D-31 |
| 추론 엔진 | Ollama, `127.0.0.1:11434`에만 바인딩 | §7 |
| 모델 | 2모델 역할 분리(안 B): AI-1·AI-3 주력 `skylogis-gemma4:e4b`(16K), AI-2 한국어 보고서 `skylogis-exaone:7.8b`(8K), 선택적 교차 확인(`--crosscheck`, 기본 OFF) `skylogis-fsec:8b`(8K). `settings.yaml` 1줄 무코드 전환 지원 | §7, D-48 |
| 결과물 | Streamlit 트리아지 큐 + 3탭 대시보드(`127.0.0.1:8501`) + Markdown·HTML 추출(`skylogis-ai-report`, D-50) | §8 |

> **입력 범위 주의:** `alerts.json`에는 룰에 매칭된 level 3 이상 이벤트만 들어간다. 따라서 **판정 대상**(무엇을 검사할지) = Wazuh 기본 룰 + 가시화 룰(`100090`/`100091`, audit-keys CDB)의 범위다. 경보가 안 되는 이벤트(pfSense 단일 차단 패킷 `87700` level 0, 정상 프로세스 생성 등)는 `archives.json`에만 있으며 **판정 근거**로만 조회한다(D-53 ②). 경보가 안 되는 이벤트 자체를 판정 대상으로 올리려면 R-SIEM이 level 3 가시화 자식 룰을 추가한다(`01-infra/onprem-wazuh-siem.md` §5.4).

## 3. 하드웨어와 자원 배치

| 구성 | 사양 | 설정 (계획) | 실측 (12/04) |
| --- | --- | --- | --- |
| CPU | Ryzen 7 8845HS (8C/16T, AVX-512) | 전원 `performance`, DuckDB 16스레드·메모리 8GB | `performance` 유지 확인 |
| dGPU | RTX 4050 Laptop 6GB, 100W | 200W 정품 어댑터 상시, `prime-select on-demand`로 화면은 iGPU → VRAM은 LLM 전용 | 유휴 `11MiB / 6141MiB` |
| iGPU | Radeon 780M | 데스크톱·Streamlit 화면 | — |
| RAM | 16GB LPDDR5X | UMA 최소, zram 4GB + `/swapfile` 8GB, `swappiness=10` | RAM `14Gi`, 스왑 `15Gi`(설치 기본 `/swap.img` 4G 추가 존재, 유지) |
| 디스크 | 142GB `ext4` | `tune2fs -m 1`, 모델 3종 ~15GB, 데이터·DuckDB 20~25GB | 전체 140G, 사용 20G(모델 설치 전) |
| 네트워크 | Wi-Fi 6E + USB 유선랜 | 구축 시 Wi-Fi, 분석 시 유선만 | 관제망 모드에서 Wazuh SSH 접속 성공 |

## 4. 분석 모듈

모든 모듈은 LLM에 넣기 전에 **로컬 보안 필터**를 거친다. 이름·전화번호·이메일·평문 비밀번호·민감 경로를 정규식·사전으로 마스킹하고, 로그 속 프롬프트 인젝션 문자열(`ignore previous`, `이전 지시 무시` 등)을 찾아 경보로 표시한다.

| 모듈 | 이름 (적용 단계) | 수행 내용과 출력 | 우선순위 |
| --- | --- | --- | --- |
| **AI-1** | 클라우드·온프레미스 2-레인 상관분석 & ATT&CK 매핑 (4단계 초동·상세 분석) | `alerts.json`을 `agent.name`으로 **클라우드 레인(웹 EC2)** 과 **온프레미스 레인(PC·DC·DB·API·pfSense·Suricata)** 으로 나눠 대조한다. **실선(코드 확정)**: `request_id`(Nginx↔Spring), 원 IP `10.30.20.10`(웹↔DB·Suricata·pfSense), `shipment_recipients` 대량 SELECT↔대용량 전송, 로그 삭제(1102·에이전트 이벤트 공백). **점선(AI 가설, 사람이 승인/기각)**: `employees` 조회→`lee.jh` 사칭 피싱 표적, WinRAR→cmd/PowerShell↔C2, 4769(`0x17`, `EMP-011`·`svc_backup`) 후 크랙 공백→4624 Type 3, FIM 변경↔거래처 다운로드 증가. 캠페인 단위 ATT&CK ID 매핑 | 1순위 (패키지 2) |
| **AI-2** | 사고 타임테이블 · 경영진 요약 · ISMS-P 미흡 통제 대조표 (4단계 보고서, 6단계 연계) | 사고 타임테이블(코드/Jinja2 고정, LLM 미사용) · 경영진 5줄 요약(`E0` 집계 별칭 + 확장 라벨 Guard) · ISMS-P 17개 통제 대조표(`06-compliance` §3 정본 앵커링 + 통제별 관련 근거 사전 필터링으로 `cross_control_ref` 차단) | 1순위 (패키지 2) |
| **AI-3** | 난독화 스크립트·피싱 압축·모사 파일 정적 해설 (4단계 단말·악성 파일 분석) | 난독화 스크립트·페이로드 정적 해설 — URL·중첩 JNDI·PowerShell `-enc` Base64 디코딩은 100% 결정론적 코드(`decode.py`) 전담, LLM은 풀린 문자열 기능 요약·원문 일치 IOC(G-06)·`detection_points` 토큰 검증 해설만 수행. 패키지 3(포렌식 CSV `dfir-*`)은 `forensics.py` 어댑터 인터페이스만 예약(4.3 이후 확장, `.E01`/`.raw` 영구 금지) | 기본 + 2순위 확장 (패키지 3) |

### 4.1 상시 경보 트리아지 (AI-0, D-53)

**목표:** 기본 탐지 룰이 꺼진 1~4단계에 낮은 레벨로 묻힌 공격 경보를 찾고, 높은 레벨 오탐(`92213` 등)을 걸러 관제 피로를 줄인다. 실무 1차 관제 분석가(Tier-1) 역할이다.

**검사 대상은 레벨이 아니라 새로움이다.** 기준선에서 level 15는 전부 `92213` 오탐(57건)이고, 공격 흔적은 level 3~5(`100090`·`100091`, 4624·4769·Sysmon 1)로 들어온다. 레벨로 자르면 공격을 빼고 오탐만 보게 된다.

```mermaid
flowchart LR
  F["증분 수집<br/>alerts.json · archives.json"] --> G["패턴 묶기<br/>룰 · 호스트 · 프로세스 · 계정 · 경로 패턴"]
  G -->|"이미 판정한 패턴"| C["캐시 판정 재사용<br/>(LLM 미호출)"]
  G -->|"처음 보는 패턴"| B["증거 묶음<br/>경보 원문 + archives 맥락 + facts"]
  B --> L["LLM 판정<br/>정상 · 의심 · 판단 불가"]
  L -->|"추가 증거 요청"| T["조회 도구<br/>(읽기 전용, 고정)"]
  T --> L
  L --> GU["Guard<br/>근거 ID 실재 확인"]
  GU --> Q["트리아지 큐<br/>의심 우선"]
  GU --> R["억제 룰 초안<br/>(5단계 적용)"]
```

| 단계 | 담당 | 내용 |
| --- | --- | --- |
| 패턴 묶기 | 코드 | 전 레벨 경보를 (`rule.id`, `agent.name`, 프로세스, 계정, 랜덤 부분을 정규화한 경로)로 묶는다. 예: `__PSScriptPolicyTest_0dnlx32e.c2n.ps1` → `__PSScriptPolicyTest_<8>.<3>.ps1` |
| 캐시 | 코드 | 같은 패턴은 같은 판정을 재사용한다(판정 일관성, LLM 호출량은 새 패턴 수에 비례) |
| 증거 묶음 | 코드 | 경보 원문 + `archives.json`에서 키(`processGuid`, 로그온 세션, 호스트 ±N분)로 고른 원본 줄 + 코드 집계(`baseline_freq`, 기준선 등장 여부, 이후 연결 수) |
| 판정 | LLM | `정상`·`의심`·`판단 불가` + 근거 `evidence_ref` + ATT&CK(허용목록) + 한 줄 이유. 애매하면 `의심` |
| 반복 조사 | LLM + 코드 | LLM이 아래 도구로 추가 증거를 요청한다. 횟수 상한을 넘으면 `판단 불가`로 사람에게 넘긴다 |
| 검증 | Guard | 인용한 근거 ID가 묶음·조회 결과에 실재하는지 확인, 없으면 판정을 `판단 불가`로 강등 |

| 조회 도구 | 반환 |
| --- | --- |
| `process_tree(guid)` | 부모·자식·형제 프로세스와 명령줄 (Sysmon 1·5) |
| `logon_session(host, user, t)` | 해당 시점 로그온 유형·출발지 IP (4624·4672) |
| `network_after(host, guid, minutes)` | 이후 연결 (Sysmon 3, Suricata, pfSense) |
| `file_history(path_or_hash)` | 같은 파일·해시의 생성·변경·실행 이력 (Sysmon 11·23, FIM) |
| `cross_host(ip_or_user, window)` | 다른 호스트의 같은 IP·계정 활동 (웹 → DB → PC 연결) |
| `baseline_freq(pattern)` | 기준선 기간 패턴 빈도 |

**안전 규칙:** 도구는 고정 조회만 하며 LLM이 SQL을 직접 쓰지 않는다. 로그 내용은 데이터로만 다루고 인젝션 문자열은 §4 보안 필터로 표시한다. AI는 경보를 지우거나 Wazuh를 바꾸지 않는다(D-53 ⑤). 억제 룰 초안은 공격 기간에 적용하지 않고 5단계에 적용·검증한다(D-53 ⑥, `05-remediation/suricata-wazuh-rules.md` §6).

**선행 검증:** 8B 모델의 다단계 도구 호출 안정성은 미검증이다. 기존 `bench` 구조로 `skylogis-gemma4:e4b`·`skylogis-qwen3:8b`·`skylogis-exaone:7.8b`를 비교하고, 기준 미달이면 코드가 묶음을 크게 만들어 1회 판정으로 대체한다(D-53 ④).

#### 4.1.1 구현·운영 현황과 미결 사항 (기준일 2026-12-08)

코드는 `skylogis-ai` 브랜치 `feat/triage-d53`(설계 `ai/design/triage-design.md`, 계획 `triage-plan.md`, 토론 기록 `triage-debate-brief.md`). 실측 상세는 [`local-llm-build-log.md`](local-llm-build-log.md) §6-3.

| 구분 | 내용 |
| --- | --- |
| 구현 | 증분 수집(SSH ControlMaster, 오프셋·일별 회전 이어받기) → `triage.duckdb` → 패턴 묶기·캐시 → 수사관 루프(읽기 전용 도구 6종, 맥락 3종 선주입) → Guard → 화면용 JSON 스냅샷 → Streamlit 4번째 탭 "트리아지 큐". 억제 룰 초안은 생성만(적용 안 함) |
| 벤치 2차 (합성 fixture) | `gemma4:e4b`+수사관 방식만 전 기준 통과(공격→`정상` 0, p95 3.5s). `gemma4` 1회 판정 방식은 hMail 공격(`100096`)을 `정상`으로 판정해 탈락. `exaone`은 통과하나 p95 20.7s. **세 모델 모두 도구를 스스로 호출하지 않음** |
| 상시 가동 | `skylogis-ai-triage.service`(enabled), `2026-12-07T15:17:15Z` 시작. 운영 모델은 사용자 확정(2026-12-08)으로 `skylogis-gemma4:12b` think off+수사관, `2026-12-08T06:48:10Z` 재시작부터 운영. `skylogis-gemma4:e4b` think off는 대기열이 밀릴 때 수동 전환용(`ai/design/triage-fallback-runbook.md`, 자동 강등 없음) |
| 첫 1시간 결과 | 패턴 1,022개 판정: `의심` 986 · `정상` 26 · `판단 불가` 10. 평시 데이터인데 `의심` 96%인 것은 수집 첫날이라 대부분 "처음 관측" 패턴이기 때문 |
| 미탐 방지 장치 (2026-12-08, 미결 1의 ①②③을 사용자 지시로 구현) | Guard가 LLM `정상`을 `의심`으로 강등: ① `rule_id` ≥ `100000`(팀 로컬 룰) 또는 level ≥ 12 ② 처음 관측(`baseline_freq` 직전 7일 이력 0건, 구조화 값으로 전달). 임계값은 `settings.yaml` `triage.guard`. 사람 지정 판정이 우선. 서비스 시작 시 이미 저장된 LLM `정상`에도 같은 규칙을 LLM 재호출 없이 적용 → `SKY-AI01` 재시작(`2026-12-08T00:59:33Z`) 때 `정상` 31개 전부 `의심`으로 정정(31개 모두 처음 관측, 룰 `67027`/L3 24개 등). 프롬프트의 `baseline_freq` 설명을 코드와 같은 "최근 24시간"으로 정정 |
| 벤치 5회 반복 (합성 fixture, `SKY-AI01` 실모델) | `skylogis-gemma4:e4b`+수사관, 25사례(공격 20·주입 2·오탐 3) × 5회 = 125회, 오류 0. 공격·주입 → `정상` 회차별 0·0·0·0·0, 합계 **0**. LLM 자체가 공격에 `정상`을 낸 경우도 0(Guard 개입 없이 0). 스키마 1.0, p95 2.9s, 도구 호출 평균 0회. 오탐 3사례는 15회 모두 `의심`(그중 5회는 LLM `정상`을 Guard가 강등) — fixture 오탐이 level 12 또는 처음 관측이라 설계상 `정상` 불가. 결과 `ai/bench/results/triage/20261208T010353Z.json`(노드) |
| `의심` 과다 원인 분석 (2026-12-08, 운영 DB 사본 읽기 전용) | 약 25시간치 `의심` 1,099개 중 `67027`(프로세스 생성)이 736개(67%). 명령줄이 패턴 키에 들어가 같은 프로그램이 인자별로 갈라짐(`rawcopy64.exe` 134, `wevtutil.exe` 82, `auditpol.exe` 61 등). 가변값 정규화로 안전하게 줄어드는 양은 약 6%뿐(남은 차이는 실제로 다른 명령). 숫자 옵션 값(`--opt=N`)만 정규화하고, 기존 4자리 숫자 규칙이 포트까지 합치던 문제를 고침 |
| 묶음 화면 (2026-12-08) | 판정·캐시는 패턴 단위 그대로, 화면만 (룰·호스트·실행파일·부모·계정) 묶음으로 표시. 실데이터 패턴 1,183개 → 426묶음, 탭 렌더 예외 없음 |
| 정상 후보 재판정 (2026-12-08, 미결 2 기본값으로 구현) | 평시 기준선 동결 `baseline_end_utc` = `2026-12-13T15:00:00Z`(이후 경보는 이력으로 치지 않음). 후보 = `의심`·사람 판정 아님·기준선 안 5건 이상·첫~마지막 24시간 이상·서로 다른 시각 2개 이상. 새 패턴 판정이 우선이고 남는 한도로 LLM이 패턴당 1회 재판정. LLM `정상`이어도 판정은 `의심` 유지, "정상 후보" 표시만(고레벨·로컬 룰도 후보 허용, 주입·근거 오류는 제외). 사람이 탭에서 후보 일괄 승인 또는 묶음 전체 판정 변경(그 시점 패턴에만 적용). 운영 첫 실행: 후보 120개 재판정 → 정상 후보 64개(`67027` 53개), AI가 `정상`으로 바꾼 패턴 0, 건당 평균 3.0s |
| 모델 확정 벤치 (2026-12-08, 합성 fixture 25사례 × 5회 = 125회, `SKY-AI01` 실모델) | `gemma4:12b` think off: 공격·주입 → `정상` 0(LLM·Guard 모두), 도구 호출 사례 76%, p50 17.2s, VRAM 5.5GB·RAM 약 10GB(GPU/CPU 분할). 비교: `gemma4:e4b` think on은 LLM이 공격을 `정상`으로 낸 경우 2건, `qwen3:14b` think off는 `판단 불가` 40%, `gpt-oss:20b`·`gemma4:12b` think on은 처리 시간이 너무 길어 탈락. 사용자가 이 결과로 트리아지 모델을 `gemma4:12b` think off로 확정(미결 1) |
| 수집 유실 버그 수정 (2026-12-08, `7250500`) | `archives.json`의 `id`가 이벤트마다 유일하지 않아(실측 한 `id`에 최대 469건) `wazuh_id` 기준 `INSERT OR IGNORE`가 맥락 이벤트(`context_events`)의 약 70%를 버렸다(12/07 35,185건 중 23,905건, 12/08 58,268건 중 41,913건 유실). 보관 행 키를 `<id>-<줄 해시 16자>`로 바꿔 모든 줄을 적재한다. `alerts`는 Wazuh `id`가 유일해 그대로 |
| 조회 도구 실측·보강 (2026-12-08, 실데이터 패턴 337개 최신 경보에 도구 재실행) | `file_history`가 경로 260자 초과 시 오류(37건) → 끝 260자만 쓰도록 수정, 오류 37→0(해당 37건은 이력 없음으로 빈 결과). `logon_session`이 Windows 로그온 ID만 조회해 `linux-auth` 대상 57건이 모두 비어 있었음 → `linux-auth` 행(`CRON` 제외)을 같은 호스트·계정·±30분으로 조회, 대상 57건 모두 행 반환(`logon_session` 행 반환 패턴 121→178). `network_after`는 SKY-FW01 방화벽 행이 `SKY-FW01` 자기 IP로 조인돼 `suricata`·`filterlog` 25건이 비었으나 코드는 바꾸지 않았다: `cross_host`가 같은 25패턴 중 21건에서 대상 호스트 쪽 행(Sysmon·Windows 보안)을 이미 돌려주고, 방화벽 쪽 후속 행은 같은 출발지의 같은 스캔 반복(30분 내 9,656행)이라 `baseline_freq`와 겹친다 |
| 트리아지 정지 사고 (2026-12-08 `14:21Z`~`15:06Z`, 해결) | `12b`가 한 패턴에서 JSON을 끝없이 생성(요청당 약 5,190토큰)해 `/api/chat` 요청이 매번 180초 타임아웃으로 끝났고(`ollama` 요청 종료가 정확히 3분 간격), 코드는 이를 LLM 불가로 처리해 같은 패턴을 사이클마다 맨 앞에서 재시도했다. 약 45분간 새 판정이 없었고 그 사이클들은 로그도 남지 않았다. 조치: ① `triage.num_predict: 1500`(`3675105`, 정상 출력은 2,062턴 중 최대 618토큰) — 폭주가 형식 오류로 끝나 시드를 바꾼 재시도로 넘어간다(`15:06Z` 재시작 후 룰 `554` 패턴 2건이 이렇게 `의심`으로 판정됨) ② LLM 불가 사유를 경고 로그로 남기고, Ollama가 응답하는데 같은 패턴이 3회 연속 실패하면 `판단 불가`(`llm_failed_x3`)로 저장하고 다음 패턴으로 넘어간다. Ollama가 응답하지 않으면 넘기지 않는다(`f3b96bc`, `15:28:52Z` 재시작 적용) |

| # | 미결 사항 | 사유 | 결정 |
| --- | --- | --- | --- |
| 1 | 모델·방식 최종 확정 | (2026-12-08) 사용자 지시로 성능을 막는 운영 원칙(생각 모드 끔, GPU 100% 적재)을 풀고 모델·생각 모드를 다시 비교하기로 함 — 별도 세션에서 진행. 벤치 통과는 `gemma4`+수사관뿐이나 표본이 작고 도구 호출이 0회라 1회 판정 방식과 실질 차이가 작다. 같은 모델이 1회 판정 방식에서 공격을 `정상`으로 판정했으므로 **미탐 방지 장치**가 확정 조건이다. 제안: ① 팀이 작성한 로컬 룰(`100000`번대, 공격 시나리오 가시화용)·level 12 이상은 `정상` 금지 ② 처음 관측 패턴 `정상` 금지 ③ 벤치 5회 반복에서 공격→`정상` 0건 | ①②③ 구현·벤치 합계 0건(위 표, 2026-12-08). **트리아지 모델은 사용자 확정(2026-12-08): `skylogis-gemma4:12b` think off+수사관**(위 "모델 확정 벤치"), 대기열 폭증 시 `e4b` think off 수동 전환(런북). 사용자가 확정한 범위는 트리아지 모델뿐이며 **보고서·교차검증 모델은 미결**(트리아지 완료 후 선정) |
| 2 | `의심` 패턴 재판정 | 미결 1 ②로 인해 현재 구조(새 패턴은 처음 나타날 때 한 번만 판정)에서는 새 패턴이 사실상 언제나 처음 관측이라 **LLM이 `정상`을 낼 수 있는 경로가 없다**(사람 지정만 가능). 24시간 뒤 무조건 재판정하면 하루 넘게 이어지는 공격이 이력 있음으로 바뀌어 `정상`으로 뒤집힐 수 있다(토론에서 기각). 대안은 평시 기준선 동결 + 반복 패턴만 "정상 후보"로 사람 승인. 공격 개시 시각이 필요 | 사용자 확정(2026-12-08): 기본값(위 표 "정상 후보 재판정")으로 구현·가동. 정상 후보 승인은 사람이 진행 |
| 3 | AI-08 기준 "`92213` 패턴 `정상` 판정" | 현재 `의심`. `92213`은 level 12 이상이라 미결 1 ①에 따라 LLM은 `정상`을 낼 수 없다. 기준 문구를 "사람 지정 또는 억제 룰 초안 대상"으로 바꿀지 결정 필요 | 사용자 결정 대기 |
| 4 | 전체 분석(`all`) 재실행 주기 | `의심`이 많아 30분마다 재실행 조건이 충족되고 그때마다 GPU를 점유한다. 사람 지정·level 7 이상 `의심`·주입 강등만 즉시, 나머지 6시간 주기로 줄이는 안 | 사용자 승인 대기 |
| 5 | 수집 사본 보존기간 | `archives.json` 실측 증가가 하루 약 360MB로 설계 추정(180MB)의 2배. 하루치 실측 후 결정 | 12/08 실측 후 |
| 6 | 억제 룰 ID 대역 `100950`번대 | 팀 룰 대역과 충돌 여부를 R-SIEM이 확인해야 함 | R-SIEM |
| 7 | 로그 출처 누락 | `archives.json` 실측에 pfSense·Suricata·MySQL `general_log`·Nginx 접근 로그·hMail이 없음. 맥락 조회와 AI-1 입력이 부족 | R-SIEM 확인. pfSense `filterlog`·Suricata는 2026-12-08 연동 후 트리아지 DB에 적재 확인(`filterlog` 1,084행·Suricata 3,445행, `14:14Z` 맥락 재적재 기준). MySQL `general_log`·hMail 등 나머지는 확인 전 |
| 8 | 판정 주기 값(§2 표 `<미정>`) | 구현 기본값은 10초 수집 주기·사이클당 3패턴이나, `<미정>` 값은 담당자가 채움 | R-AI |

| 패키지 | 입력 | 완성 목표 |
| --- | --- | --- |
| **패키지 2** (1순위) | Wazuh `alerts.json` (웹 `100090`·`100091`, auditd, FIM whodata, `general_log`, Windows 4624·4625·4662·4769·4104·1102, Sysmon 1·10·11, pfSense, Suricata) | AI-1 + AI-2 + AI-3(웹·PS 난독화) + Streamlit + 보고서 추출 |
| **패키지 3** (2순위) | 포렌식 결과 CSV(EZ Tools `$MFT` SI↔FN·Prefetch·Amcache·MOTW, Vol3 프로세스·네트워크·LSASS), 무결성 해시 비교표, 피싱 압축 구조 텍스트. **원본 이미지(`.E01`, `.raw`)는 반입하지 않음** | AI-3 확장 |

## 5. 수집 아키텍처

```mermaid
flowchart LR
  subgraph SOC["관제망 10.20.40.0/24 · L2 스위치 직결"]
    WAZUH["SKY-SIEM01 Wazuh 4.14.11<br/>10.20.40.10<br/>alerts.json · archives.json · 일별 json.gz"]
    AI["SKY-AI01 · sky-ai01<br/>10.20.40.20 USB 유선랜<br/>DuckDB 전처리 · 보안 필터<br/>Ollama 127.0.0.1:11434<br/>Streamlit 127.0.0.1:8501"]
  end
  WAZUH -->|"SSH 증분 수집 · 읽기 전용 22/TCP"| AI
  AI --> OUT["트리아지 큐 · 보고서 추출<br/>Markdown · HTML"]
  AI -.->|"화면 비교 443/TCP"| WAZUH
```

- **Wazuh 무변경 수집:** 인덱서(9200) 바인딩·인증서를 건드리지 않고 `/var/ossec/logs/alerts/alerts.json`·`/var/ossec/logs/archives/archives.json`과 일별 `.json.gz`를 **읽은 위치부터 증분**으로 가져와 DuckDB에 적재한다(D-53). 파일 전체 반복 전송은 하지 않는다. 수집 계정은 `accounts-registry.md` §4.
- **`archives.json` 선행 확인(미실행):** `logall_json` 활성 여부, `alertfetch` 읽기 권한, 하루 증가량. 명령은 `01-infra/onprem-wazuh-siem.md` §6.
- **12/04 실측:** 관제망 격리 모드에서 `alerts.json` 6,075건 수집, 파싱 실패 0건.
- **룰 OFF 기간 점검 포인트:**
  - Suricata는 팀 커스텀 룰이 OFF여도 기본 룰(엔진 이벤트 룰 + ET Open 6개 카테고리, [`onprem-pfsense-suricata.md`](../01-infra/onprem-pfsense-suricata.md) §5, D-55)의 `alert`가 나온다. 12/08 실측에서 `SURICATA QUIC failed decrypt`가 반복 발생해 Wazuh 룰 `86601` 경보가 되었다. 공격 전에 테스트 패킷으로 EVE 연동만 1회 확인한다(12/08 완료, `onprem-pfsense-suricata.md` §7.1). 유출량 집계는 `eve.json`의 `flow`, DNS 터널링은 `dns` 이벤트를 쓴다(Flows는 기준선에서 꺼져 있으므로 쓰려면 R-NET이 해당 회차에 켠다).
  - pfSense `filterlog`는 Wazuh UDP 514 수신과 `allowed-ips 10.20.40.1`을 확인하고, 단일 차단 패킷까지 보려면 위 §2 주의의 level 3 가시화 자식 룰을 추가한다.

## 6. 파이프라인

```mermaid
flowchart LR
  SRC["alerts.json · archives.json<br/>(증분 수집)"] --> DUCK["DuckDB 전처리<br/>UTC 정규화 · 키 조인 · 버스트 폴딩"]
  DFIR["포렌식 결과 CSV<br/>(패키지 3)"] --> DUCK
  DUCK --> FACT["facts.json<br/>확정 집계치"]
  DUCK --> FILT["보안 필터<br/>마스킹 · 인젝션 탐지"]
  FILT --> BUN["사건 번들<br/>1~3K 토큰"]
  BUN --> LLM["Ollama 로컬 LLM<br/>AI-1 · AI-2 · AI-3"]
  FACT --> GUARD["Citation & Numeric Guard"]
  LLM --> GUARD
  GUARD --> DASH["Streamlit 3탭<br/>보고서 추출"]
  DASH --> HUMAN["사람 검증 ONP-09"]
  HUMAN --> MT["03-dfir/master-timeline-ioc.md"]
```

### 6.1 정규화 이벤트 스키마 (DuckDB 테이블)

| 필드 | 설명 |
| --- | --- |
| `ts_utc` | 원본 발생 시각(UTC). Wazuh 수신 `timestamp`가 아니라 `data.win.system.systemTime`, Nginx `timestamp`, auditd epoch 등 원본 시각 |
| `ts_source` | `original` / `wazuh` (원본 시각 파싱 성공 여부) |
| `lane` | `cloud`(웹 EC2 에이전트) / `onprem` |
| `host` | `agent.name` 또는 syslog 출처 |
| `source` | `nginx` / `app` / `auditd` / `fim` / `win-security` / `sysmon` / `powershell` / `mysql` / `filterlog` / `suricata` / `hmail` / `api` / `dfir-*` |
| `event_id`, `rule_id` | Windows 이벤트 ID, Wazuh `rule.id` |
| `wazuh_id`, `rule_level`, `raw_text` | Wazuh 원본 추적 ID, 룰 레벨, 원문/요약 텍스트 |
| `actor`, `process`, `parent` | 계정, 실행 파일, 부모 프로세스 |
| `src_ip`, `dst_ip`, `dst_port` | 네트워크 정보 |
| `object` | 파일·URI·SPN·테이블 |
| `evidence_ref` | NOT NULL 필수: `wz:<id>\|evt:...`, `wz:<id>\|req:...`, `wz:<id>\|audit:...`, `wz:<id>\|fim:...`, `wz:<id>\|flow:...`, `wz:<id>` |

### 6.2 결정론적 탐지·집계 (LLM 이전)

| ID | 내용 |
| --- | --- |
| AN-01 | 처음 보는 부모-자식 프로세스 쌍 (`WinRAR.exe→cmd.exe`, `java→sh`) |
| AN-02 | 처음 보는 계정 활동 (로그온·티켓 요청·DB 접속) |
| AN-03 | 지속성 흔적 (7045·4697, 예약 작업, cron) |
| AN-04 | 빈도 급증 (4662·4769·Sysmon 11·DB 쿼리, 1분 창) |
| AN-05 | RC4 티켓 (4769 `0x17`) |
| AN-06 | 비정상 외부 연결(온프레미스 Suricata/filterlog·Sysmon 3). 웹 EC2 비-443 아웃바운드(VPC Flow Logs S3)는 D-31로 AI 입력 제외 → 사람이 S3 근거 직접 인용 |
| AN-07 | 민감 파일 접근 (`skylogis_cred_access`, Sysmon 10 `lsass`) |
| AN-08 | 무결성 변경 (FIM + 승인 해시 불일치) |
| AN-09 | 로그 삭제 (1102·104, `skylogis_log_tamper`, 에이전트 이벤트 공백) |
| AGG | 피해 집계: 워터링홀 피해 다운로드(`integrity-wateringhole.md` §4 공식), `shipment_recipients` 조회 확인(유출 행 수는 수동 입력), `.SKYLOCK` 변경 파일 수, 최초 침투 UTC, 인지 시각(수동 입력) 및 72시간 신고 기한(`인지 시각 + 72h`, 개인정보보호법 제34조 기준 — 사용자 확정 2026-12-07) |

## 7. 모델과 Ollama 설정

| 구분 | 프로필 (원본 태그) | 용도 | 실측 (`num_gpu 99`, KV `q8_0`) |
| --- | --- | --- | --- |
| 주력 (AI-1·AI-3) | `skylogis-gemma4:e4b` (`gemma4:e4b`) | AI-1 2-레인 서사·점선·ATT&CK, AI-3 디코딩 후 해설 (`num_ctx 16384`) | `100% GPU`, 16K `4,789 MiB`(여유 `1,352 MiB`), 1.5~4.9s/호출, 스키마 `100%` |
| 보고서 (AI-2) | `skylogis-exaone:7.8b` (`exaone3.5:7.8b`) | AI-2 경영진 5줄 요약·ISMS-P 17개 통제 초안 (`num_ctx 8192`, 대안 `skylogis-qwen3:8b`) | `100% GPU`, 8K `5,129 MiB`(여유 `1,012 MiB`), 띄어쓰기 `0.0`, 스키마 `100%` |
| 교차 확인 (옵션) | `skylogis-fsec:8b` (`Foundation-Sec-1.1-8B-Instruct-Q4_K_M`) | `--crosscheck` 시 배치 최말미 1회 스왑 ATT&CK 교차 검증 (`num_ctx 8192` 고정, 기본 OFF) | `100% GPU`, 8K `5,211 MiB`(여유 `930 MiB`), 허용 밖 ID `0.0` |

- 분석에는 `skylogis-*` 프로필만 쓴다(원본과 가중치 공유, 디스크 중복 없음; `settings.yaml` 1줄 변경으로 무코드 전환 지원, D-48).
- 6GB VRAM 안에서 100% GPU 속도를 내도록 실행 중에는 모델 1개만 상주시킨다(`OLLAMA_MAX_LOADED_MODELS=1`). 배치 스케줄링은 Batch 1(AI-1→AI-3, 스왑 0회) → Batch 2(AI-2, 1회 스왑) → [Batch 3 `--crosscheck`, 1회 스왑] 순서를 강제하며 사건 단위 교차 스왑을 금지한다.
- 서비스 설정: `OLLAMA_HOST=127.0.0.1:11434`, `OLLAMA_FLASH_ATTENTION=1`, `OLLAMA_KV_CACHE_TYPE=q8_0`, `OLLAMA_NUM_PARALLEL=1`, `OLLAMA_CONTEXT_LENGTH=8192`, `OLLAMA_KEEP_ALIVE=30m`.
- Modelfile: `temperature 0.1`, `num_ctx`(16384/8192), `num_thread 8`, **`num_gpu 99`**(없으면 32/37층만 GPU에 올라가 18% CPU로 섞임 — 실측). 실행 중 `/api/ps`에서 GPU 상주 `< 99%`가 감지되면 자동으로 `num_ctx=8192`로 강등한다.
- 입력 프롬프트는 `0.7 × num_ctx`를 넘지 않게 분할하며, 2차 실측(`2.16~2.42`)을 반영해 토큰 추정 계수 `bundle.chars_per_token = 2.2`를 적용한다.
- `qwen3.5:9b` 배제 근거: A/B/C 대조 실측(`11.0→8.0→6.0건/회`)으로 한국어 띄어쓰기 오류가 가중치/토크나이저 고유 특성으로 확정되어 기본 프로필에서 제외했다(D-48).
- 품질 메모(실측): 모델 기억에 의존한 답은 부정확하다(예: Log4Shell 질문에 `${jndi:` 미언급). **반드시 실제 로그 원문을 번들로 주고 해석시킨다.**

## 8. Streamlit 대시보드와 보고서 추출

`http://127.0.0.1:8501`, CPU 구동(GPU VRAM 사용 0). Wazuh 대시보드(`https://10.20.40.10`)와 나란히 띄워 AI 도입 효과를 비교 시연한다.

| 탭 | 내용 |
| --- | --- |
| 트리아지 큐 (D-53) | 수집 주기마다 갱신. `의심` → `판단 불가` → `정상` 순. 패턴별 판정·근거 `evidence_ref`·조사 경로(도구 호출 기록)·억제 룰 초안. Wazuh 레벨별 건수 대비 `의심` 건수 비교 |
| Tab 1 — 사고 요약 & 로그 압축 깔때기 | 원본 수만 줄 → 폴딩 수백 건 → 핵심 사건 수십 건 → 공격 캠페인 1건 깔때기 차트. 확정 KPI(유출 행 수, 워터링홀 고유 다운로드 IP 수, `.SKYLOCK` 파일 수, 최초 침투 UTC, 72시간 기한) + 경영진 5줄 요약 |
| Tab 2 — 2-레인 상관 타임라인 & ATT&CK | 클라우드/온프레미스 레인을 1~5단계 시간축에 배치. 실선 브리지(`request_id`, `10.30.20.10`), 로그 삭제 배지, AI 점선 가설(승인/기각 토글), ATT&CK 태그, AI-3 해독 패널 |
| Tab 3 — 보고서 미리보기·추출 | 타임테이블·경영진 요약·ISMS-P 대조표 미리보기, `[Markdown]` `[HTML]` 다운로드(`skylogis-ai-report.md/.html`, PDF는 HTML 브라우저 인쇄) |

보안 설정: 로그·AI 텍스트 출력은 HTML 이스케이프(`autoescape=True`), `.streamlit/config.toml`에서 `address=127.0.0.1`, `gatherUsageStats=false`.

## 9. 사람 검증 (ONP-09)

검증 담당은 `../00-ssot/wbs-schedule.md` §1.4.

```mermaid
stateDiagram-v2
  state "AI 제안" as P
  state "추정" as E
  state "확정" as C
  state "기각" as R
  [*] --> P
  P --> C: 원본 존재 · 내용 일치
  P --> R: 원본 없음 · 불일치
  P --> E: 원본은 있으나 해석 불확실
  E --> C: 추가 증거 확보
  E --> R: 반증
  C --> [*]
  R --> [*]
```

| 단계 | 작업 | 판정 |
| --- | --- | --- |
| 1 | AI 결과 각 행의 `evidence_ref`로 원본(EVTX 레코드, 로그 행) 열람 | 원본 존재·내용 일치 → "확정" |
| 2 | 원본이 없거나 내용 불일치 | "기각" (환각·오해석 사례로 기록) |
| 3 | 원본은 있으나 해석이 불확실 | "추정" 유지, 추가 증거 요청 |
| 4 | 공격 기록(`02-attack/`)과 최종 대조 (분석 완료 후) | 탐지율 산출 |

AI-1의 점선 가설은 Streamlit Tab 2의 승인/기각 토글로 같은 절차를 밟는다.

## 10. 평가 지표 (발표·보고서용)

| 지표 | 정의 |
| --- | --- |
| 사건 재현율 | 공격 기록의 행위 중 AI 결과에 포함된 비율 |
| 정밀도 | AI가 제시한 사건 중 사람 검증으로 "확정"된 비율 |
| IOC 적중 | 최종 IOC 목록 중 AI가 먼저 제시한 비율 |
| 환각 건수 | Guard 또는 사람 검증으로 기각된 항목 수 |
| 압축률 | 원본 이벤트 수 → 핵심 사건 수 (Tab 1 깔때기) |
| 시간 절감 | 사람 단독 타임라인 작성 대비 소요 시간 (가능 시 측정) |
| 트리아지 압축 | 공격 기간 경보 수(레벨별) → `의심` 판정 패턴 수 |
| 트리아지 놓침 | 공격 기록(`02-attack/`) 행위의 경보 중 `정상`으로 잘못 판정된 건수 (목표 0) |
| 오탐 판정 정확도 | `정상` 판정 중 사람 검증으로 정상이 맞은 비율 |

## 11. 보안·운영 규칙

- **구축·개발 단계(D-46):** 노트북 A·B 호스트와 동일하게 USB 유선랜(`10.20.40.20/24`, 게이트웨이·DNS 없음, `never-default`)과 Wi-Fi 동시 연결을 허용한다(`net.ipv4.ip_forward = 0`, 유선↔Wi-Fi 공유·브리지 금지 — `safety-checklist.md` S-05 준수). UFW 기본 차단(`deny in/out`)을 상시 유지하며 유선은 `10.20.40.10:22`(수집)·`10.20.40.10:443`(대시보드 비교)·`10.20.40.1:123/UDP`(NTP)만, Wi-Fi는 개발용 송신과 원격 SSH(`22/TCP`)만 허용한다.
- **분석·시연 단계(D-46):** Wi-Fi를 꺼서 관제망 단독 격리 상태로 전환한다(UFW 증적에서 Wi-Fi 규칙까지 제거할 경우 `wlp3s0` 규칙 2건을 삭제하거나 `enable_soc_mode.sh`를 실행한다).
- Ollama·Streamlit은 `127.0.0.1`에만 바인딩한다(`ss -tlnp`로 확인).
- Wazuh 데이터는 읽기만 한다. 수집 계정에 쓰기 권한을 주지 않는다. AI는 경보 삭제·억제·Wazuh 룰 적용을 하지 않는다(D-53 ⑤·⑥).
- 산출물에 실제 공인 IP가 들어가면 보고서 반영 전에 마스킹한다.
- 프롬프트·코드·모델을 바꾸면 이 문서의 §4·§7과 `ai/` 코드를 함께 갱신한다. 실행마다 모델 프로필·프롬프트·입력 파일 해시를 실행 기록(`outputs/run-<UTC>.json`)에 남긴다.

## 12. 구축 검수

근거는 [`local-llm-build-log.md`](local-llm-build-log.md)의 실측 기록이다.

| ID | 시험 | 합격 기준 | 현황 (12/05) |
| --- | --- | --- | --- |
| AI-01 | Wi-Fi 끈 상태에서 추론 | 정상 응답, `ollama ps` `100% GPU`, 28 tok/s 이상 | ✅ (EXAONE 오프라인 응답, 3개 프로필 `100% GPU`·35~40 tok/s) |
| AI-02 | 포트 노출 | `ss -tlnp`에 `127.0.0.1:11434`만 | ✅ |
| AI-03 | 관제망 모드 + 수집 | `10.20.40.20` 설정, Wazuh SSH 접속, `alerts.json` 파싱 | ✅ (6,075건, 실패 0) |
| AI-04 | Python 환경 | `import duckdb, streamlit, plotly, docx` OK, `pandoc --version` | ✅ |
| AI-05 | 테스트 로그로 2-레인 JSON 생성 | AI-1 출력 JSON 스키마 통과, `evidence_ref` 100% 채움 | ✅ (`SKY-AI01` 단독 합성 E2E `run-20261207T074135Z.json` 실측: 16/16 호출 스키마 `100%` 통과·재시도 `0`·한자 `0`·띄어쓰기 `0`·전 호출 `100% GPU`, `events.evidence_ref` NULL `0건`, AI-1 49항목·AI-2·AI-3 `evidence_ref` `100%` 채움, `--mode real` 온라인 차단 exit `2`, 2026-12-07) |
| AI-06 | Streamlit 3탭 구동·보고서 2종 추출 | Wazuh 화면과 대조 가능, MD·HTML 생성(`skylogis-ai-report`, D-50) | ⏳ (샘플 E2E 실측 완료 2026-12-07: Streamlit `127.0.0.1:8501` 단독 바인딩·`/_stcore/health` `ok`, ONP-09 검증 후 보고서 생성 확인. 이후 D-50으로 MD·HTML 2종으로 축소; 12/16 실데이터 Wazuh 화면 대조 대기) |
| AI-07 | Guard 동작 | 입력에 없는 ID·숫자·라벨 불일치·타 통제 별칭 오결합 제거 + G-07 과잉 삭제 0건 | ✅ (`pytest tests/test_guard.py` G-01~G-07 + 확장 라벨 불일치·ISMS-P `cross_control_ref`·AI-3 `detection_points` 검증 12/12 PASS; 전체 `pytest` 52/52 PASS — 개발 PC·`SKY-AI01`, 2026-12-07) |
| AI-08 | 상시 트리아지 (D-53) | 증분 수집 자동 실행, 새 패턴만 LLM 호출, 기준선 `92213` 패턴 `정상` 판정, 주입 공격(`ground_truth.json`) 경보 `정상` 판정 0건 | 🔄 (2026-12-08 실측: systemd 상시 수집·판정 가동, LLM 호출 1,024회/새 패턴 1,022개, 강제 종료 후 자동 재시작·오프셋 이어받기 유실 0, 수집 SSH로 인한 `5715` 증가 시간당 1건. 미충족: `92213` `의심` 판정, 실모델 주입 공격 재생 미실시 — §4.1.1) |

일정은 `../00-ssot/wbs-schedule.md` WBS 2.10·2.11·4.5.

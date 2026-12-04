# AI 활용 모듈 — 이상징후 탐지 · IOC · 타임라인 분석 보조

> **담당:** R-SOC · **코드:** `ai/` (`preprocessor/`, `pipeline/`, `outputs/`) · **자산:** `SKY-AI01` (`10.20.40.20`, 노트북 C) · **기준:** `../00-ssot/project-plan.md` §5.2
> 문서·보고서 작성 보조가 아니라 **분석 파이프라인에 직접 결합**한다. AI 출력은 언제나 **초안**이며, 근거 증거 ID가 확인된 항목만 보고서에 들어간다.

## 1. 설계 결정

| 항목 | 결정 | 근거 |
| --- | --- | --- |
| 배치 | 관제망 `SKY-AI01` (Ubuntu Server 24.04) | 구성도 (`assets/infra/architecture.png`) |
| 추론 엔진 | **로컬 LLM — Ollama** (D-14) | 관제망 폐쇄 유지, 증거 외부 반출 없음 |
| 모델 | `[미정 O-09]` 노트북 C 사양 확인 후 7B~14B 양자화 모델 (예: Qwen2.5 7B/14B Instruct, Llama 3.1 8B Instruct) — 한국어·JSON 출력 품질로 선정 | 사양 미확인 |
| 이상징후 1차 탐지 | **규칙·통계 기반** (Python) — LLM은 요약·연결·초안 작성 | LLM 단독 탐지의 재현성·환각 위험 |
| 데이터 입력 | Wazuh 인덱서 읽기 전용(`ai_reader`) 또는 `archives.json` 구간 사본 + 포렌식 결과 CSV | `01-infra/onprem-wazuh-siem.md` §6 |

### 1.1 설치 (폐쇄망 고려)

```mermaid
flowchart LR
  A["NIC1 NAT 임시 연결"] --> B["OS · Python · Ollama 설치<br/>모델 pull"]
  B --> C["버전 · 모델 해시 기록"]
  C --> D["NIC1 해제"]
  D --> E["관제망 NIC2만 사용<br/>Ollama 127.0.0.1:11434"]
  E --> F["오프라인 추론 검수 AI-01"]
```

1. `SKY-AI01`에 임시 NIC1(VMware NAT)을 붙여 OS 업데이트, Python 3.12 venv, Ollama 설치, 모델 `pull`
2. 모델·패키지 버전과 모델 파일 해시 기록 → NIC1 연결 해제 (이후 관제망 NIC2만 사용)
3. Ollama는 `127.0.0.1:11434`에만 바인딩 (외부 노출 금지)
4. 인터넷 없이 추론·파이프라인 1회 실행해 동작 확인

## 2. 파이프라인

```mermaid
flowchart LR
  IDX["SKY-SIEM01<br/>wazuh-alerts / archives"] -->|ai_reader 9200| PRE["preprocessor/<br/>parse_wazuh_json.py"]
  DFIR["포렌식 결과<br/>EvtxECmd·MFTECmd·PECmd CSV<br/>Vol3 출력"] --> MERGE["merge_dfir_artifacts.py"]
  PRE --> NORM["정규화 이벤트<br/>(JSONL)"]
  MERGE --> NORM
  BASE["기준선<br/>(공격 전 구간)"] --> DET["anomaly 규칙·통계"]
  NORM --> DET
  DET --> CAND["이상 후보 + 근거 묶음"]
  CAND --> LLM["Ollama 로컬 LLM<br/>prompts/*.md"]
  LLM --> OUT["outputs/<br/>ai-ioc-candidates.json<br/>ai-timeline-draft.md"]
  OUT --> HUMAN["사람 검증<br/>(ONP-09)"]
  HUMAN --> MT["03-dfir/master-timeline-ioc.md"]
```

### 2.1 정규화 스키마 (`events.jsonl` 한 줄)

| 필드 | 설명 | 예 |
| --- | --- | --- |
| `ts_utc` | 원본 발생 시각 (UTC, ISO-8601) — Wazuh 수신 시각 아님 | `2026-12-14T02:13:05.120Z` |
| `host` | 자산명 (`agent.name` 또는 syslog 출처 매핑) | `SKY-PC01` |
| `source` | `nginx` / `app` / `auditd` / `win-security` / `sysmon` / `powershell` / `mysql` / `filterlog` / `suricata` / `hmail` / `api` / `dfir-mft` 등 | `sysmon` |
| `event_id` | Windows 이벤트 ID 또는 출처별 유형 | `1` |
| `actor` | 계정 (정규화: `SKYLOGIS\EMP-013`, `skylogis`, `webapp_user`) | |
| `process` / `parent` | 이미지 경로 | `powershell.exe` / `WinRAR.exe` |
| `src_ip` / `dst_ip` / `dst_port` | 네트워크 정보 | `10.20.20.10` / … |
| `object` | 파일·URI·SPN·테이블 | `skylogis_waybill_form.zip` |
| `summary` | 사람이 읽는 한 줄 | |
| `evidence_ref` | 원본 추적 키: Wazuh `_id` + (EVTX `eventRecordID` / Nginx `request_id` / 파일 경로·행) | 필수 |
| `rule_ids` | 매칭된 Wazuh 룰 ID | `[100090]` |

### 2.2 이상징후 탐지 (규칙·통계)

`../00-ssot/project-plan.md` §5.1 "공격 전 기준선 대비 신규 프로세스·계정·지속성 비교"를 구현한다.

| 탐지 ID | 내용 | 방법 |
| --- | --- | --- |
| AN-01 | 신규 부모-자식 프로세스 쌍 | 기준선에 없던 `(parent, process)` (예: `WinRAR.exe→cmd.exe`, `java→sh`) |
| AN-02 | 신규 계정 활동 | 기준선에 없던 계정의 로그온·티켓 요청·DB 접속 |
| AN-03 | 지속성 | 서비스 설치(7045/4697), 예약 작업, Run 키, cron 신규 |
| AN-04 | 빈도 급증 | 4662·4769·Sysmon 11·DB 쿼리 건수가 기준선 대비 z-score ≥ 3 (1분 창) |
| AN-05 | RC4 티켓 | 4769 `0x17` |
| AN-06 | 비정상 외부 연결 | 신규 외부 목적지, 웹 EC2의 비-443 아웃바운드 |
| AN-07 | 민감 파일 접근 | auditd `skylogis_cred_access`, Sysmon 10 `lsass` |
| AN-08 | 무결성 변경 | FIM 변경 + 승인 해시 불일치 |
| AN-09 | 로그 삭제 | 1102·104, `skylogis_log_tamper` |

### 2.3 LLM 단계

| 프롬프트 | 입력 | 출력 | 규칙 |
| --- | --- | --- | --- |
| `prompts/ioc_extraction_prompt.md` | 이상 후보 묶음 (JSONL, 묶음당 토큰 한도 내로 분할) | `ai-ioc-candidates.json`: `{type, value, first_seen_utc, hosts[], evidence_refs[], rationale}` | 입력에 없는 값을 만들지 말 것, 모든 IOC에 `evidence_refs` 1개 이상 |
| `prompts/timeline_draft_prompt.md` | 시간순 정렬된 후보 + IOC | `ai-timeline-draft.md`: UTC·자산·사건·ATT&CK 후보·근거·확신도 | 단계(1~5) 연결 가설은 "추정"으로 표기, 근거 없는 연결 금지 |

- 컨텍스트 한도를 넘으면 시간 창(예: 30분) 단위로 나눠 요약한 뒤 요약끼리 다시 합친다.
- 생성 파라미터(`temperature` 0~0.2), 모델명·버전, 프롬프트 해시, 입력 파일 해시를 실행 기록(`outputs/run-<UTC>.json`)에 남겨 재현성을 확보한다.

## 3. 사람 검증 (ONP-09)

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
| 1 | AI 타임라인 각 행의 `evidence_refs`로 원본(EVTX 레코드, 로그 행) 열람 | 원본 존재·내용 일치 → "확정" |
| 2 | 원본이 없거나 내용 불일치 | "기각" (환각·오해석 사례로 기록) |
| 3 | 원본은 있으나 해석이 불확실 | "추정" 유지, 추가 증거 요청 |
| 4 | 공격 기록(`02-attack/`)과 최종 대조 (분석 완료 후) | 탐지율 산출 |

## 4. 평가 지표 (발표·보고서용)

| 지표 | 정의 |
| --- | --- |
| 사건 재현율 | 공격 기록의 행위 중 AI 타임라인 초안에 포함된 비율 |
| 정밀도 | AI가 제시한 사건 중 사람 검증으로 "확정"된 비율 |
| IOC 적중 | 최종 IOC 목록 중 AI가 먼저 제시한 비율 |
| 환각 건수 | 근거 없음으로 기각된 항목 수 |
| 시간 절감 | 사람 단독 타임라인 작성 대비 소요 시간 (가능 시 측정) |

## 5. 보안·운영 규칙

- AI 서버는 관제망 밖과 통신하지 않는다(모델 설치 후 NIC1 해제).
- `ai_reader`는 읽기 전용. 파이프라인이 Wazuh 데이터를 수정하지 않는다.
- 산출물에 실제 공인 IP가 들어가면 보고서 반영 전에 마스킹한다.
- 프롬프트·코드 변경 시 이 문서의 표와 `ai/` 코드를 함께 갱신한다.

## 6. 구축 검수

| ID | 시험 | 합격 기준 |
| --- | --- | --- |
| AI-01 | NIC1 해제 상태에서 Ollama 추론 | 응답 성공, `11434` 외부 미노출 (`ss -ltnp`) |
| AI-02 | `ai_reader`로 최근 1시간 `wazuh-archives-*` 조회 | JSONL 변환 성공, `evidence_ref` 100% 채움 |
| AI-03 | 기준선 수집 (공격 전 정상 업무 1일) | 기준선 프로세스쌍·계정 목록 생성 |
| AI-04 | 정상 시험 이벤트(테스트 시그니처 등)로 파이프라인 1회 | 후보·초안 생성, 실행 기록 파일 생성 |

# skylogis-docs

하늘로지스(Sky Logis) 하이브리드 환경 침해사고 원인 분석 및 대응방안 도출 프로젝트의 **공통 설계 문서** 레포다. 코드 레포(`infra/`, `attack/`, `dfir/`, `ai/`, `remediation/`)와 1:1로 대칭되며, 각 팀원의 로컬 프로젝트 폴더 안에 중첩 클론해 쓴다.

- 기간: 2026-12-02 ~ 2026-12-28 (4주) · 팀: 3명
- 계획 개요: [`00-ssot/project-plan.md`](00-ssot/project-plan.md) (계획서 v2.0에서 출발한 살아 있는 문서, 원문은 커밋 `d4d1f55`)
- 구성도: [`assets/infra/architecture.png`](assets/infra/architecture.png)

## 레포 구조 한눈에 보기

코드 레포의 각 폴더는 docs의 같은 번호 폴더와 1:1로 대응하고, 모든 파트 문서는 `00-ssot/`의 값을 참조한다.

```mermaid
flowchart LR
  subgraph CODE["코드 레포 skylogis-project/ (상위 Git)"]
    direction TB
    C1["infra/<br/>피해 환경 구축 · 룰 OFF"]
    C2["attack/<br/>5단계 킬체인"]
    C3["dfir/<br/>초동대응 · 포렌식"]
    C4["ai/<br/>이상징후 · 타임라인"]
    C5["remediation/<br/>룰 ON · 패치 · 검증"]
    C6["deliverables/<br/>산출물 7종"]
  end
  subgraph DOCS["문서 레포 skylogis-docs/ (중첩 클론 · 독립 Git)"]
    direction TB
    D0["00-ssot/<br/>계획 · 결정 · 값의 소유 문서"]
    D1["01-infra/"]
    D2["02-attack/"]
    D3["03-dfir/"]
    D4["04-ai/"]
    D5["05-remediation/"]
    D6["06-compliance/"]
    D7["07-feedback/"]
  end
  C1 <-.->|1:1| D1
  C2 <-.->|1:1| D2
  C3 <-.->|1:1| D3
  C4 <-.->|1:1| D4
  C5 <-.->|1:1| D5
  C6 <-.->|추적| D6
  D0 ==>|값 참조| D1
  D0 ==>|값 참조| D2
  D0 ==>|값 참조| D3
  D0 ==>|값 참조| D4
  D0 ==>|값 참조| D5
  D0 ==>|값 참조| D6
  D7 -.->|검토 후 반영| D0
```

## 읽는 순서

1. `00-ssot/project-plan.md` — 목적·원칙·범위·절차, **값의 소유 문서 목록(§7)**
2. `00-ssot/decision-log.md` — 결정의 이유, **미정 사항(O-xx)**
3. `00-ssot/hosts-and-network.md`, `00-ssot/accounts-registry.md` — 모든 IP·계정 값
4. 담당 파트 문서 (아래 목록)

## 문서 목록

| 폴더 | 문서 | 내용 | 담당 |
| --- | --- | --- | --- |
| `00-ssot/` | `project-plan.md` | 목적·원칙·범위·절차, 값의 소유 문서 목록, 계획 변경 이력 | 전원 |
| | `decision-log.md` | 결정의 이유(D-xx)·미정 사항(O-xx)·참조 문서 개정 목록 | 전원 |
| | `company-profile.md` | 가상기업 프로파일·조직·R&R·의도적 취약점 | 전원 |
| | `hosts-and-network.md` | 호스트·IP·포트·허용 통신 매트릭스·라우팅·물리 배치·시각 기준 | 전원 |
| | `accounts-registry.md` | AD·메일·DB·관리 계정과 실습 비밀번호 | 전원 |
| | `safety-checklist.md` | 실습 안전 원칙·세션 점검·비용·해체 | 전원 |
| | `wbs-schedule.md` | 역할·마일스톤·WBS·일정 위험 | 전원 |
| `01-infra/` | `cloud-aws-web-dmz.md` | AWS VPC·SG·게이트웨이·배송 포털·로깅·사전 테스트 | R-CLD |
| | `onprem-pfsense-suricata.md` | `SKY-FW01` 망분리 룰·WireGuard·Suricata·로그 송신 | R-ONP |
| | `onprem-workstation-sky-pc01.md` | 업무 PC 취약 구성·Sysmon·감사 정책 | R-ONP |
| | `onprem-servers-dc-db-api.md` | DC(AD·메일)·DB(스키마·권한)·API 서버 | R-ONP |
| | `onprem-wazuh-siem.md` | Wazuh 수집·보관·가시화·룰 ID 체계 | R-SOC |
| `02-attack/` | `killchain-overview.md` + `stage1~5` | 5단계 킬체인 절차·증거·OFF/ON 기대 결과 | R-ATK |
| `03-dfir/` | `triage-and-wazuh-logs.md` | 초동대응·증거 수집·상관분석 쿼리 | R-ALL |
| | `memory-vol3-and-disk-eztools.md` | 메모리·디스크·악성 파일 분석 | R-ONP |
| | `integrity-wateringhole.md` | 승인 원본 해시·피해 다운로드 산정·복구 검증 | R-CLD |
| | `master-timeline-ioc.md` | UTC 타임라인·IOC·근본 원인 | R-ALL |
| `04-ai/` | `ai-anomaly-timeline-module.md` | 로컬 LLM 이상징후·IOC·타임라인 보조 | R-SOC |
| `05-remediation/` | `suricata-wazuh-rules.md` | 탐지·차단 룰 카탈로그·초안 | R-SOC, R-ONP |
| | `secure-coding-and-hardening.md` | 근본 원인별 패치·하드닝 | R-CLD, R-ONP |
| | `verification-off-vs-on.md` | OFF/ON 대조표·정상 업무 회귀 | R-ALL |
| `06-compliance/` | `pipa-ismsp-gap-diagnosis.md` | 개인정보보호법 통지·신고, ISMS-P 미흡 통제 | R-ALL |
| | `deliverables-checklist.md` | 최종 산출물 7종 현황·검수 기준 | R-ALL |
| `07-feedback/` | `feedback-0N-*.md` | 멘토·강사 피드백 원문 (수정하지 않음) | — |
| | `feedback-tracker.md` | 피드백 항목별 반영 현황·검토 필요 항목 | 전원 |
| `assets/` | `infra/`, `attack-off/`, `verify-on/` | 문서 삽입용 경량 캡처 | — |
| `tools/` | `diagram-gallery.mjs` | 모든 Mermaid 다이어그램을 한 페이지로 모으는 갤러리 생성기 | 전원 |

## 역할 (R&R)

| 역할 | 범위 | 담당자 |
| --- | --- | --- |
| R-CLD | AWS·배송 포털 | `<이름>` |
| R-ONP | 노트북 A — pfSense·업무 PC·DC·DB·API | `<이름>` |
| R-SOC | 노트북 B·C — Wazuh·AI | `<이름>` |
| R-ATK | 공격 수행 (겸임) | `<이름>` |

## docs 사용 가이드라인

### 1. 처음 한 번 — 로컬 연결

코드 레포 루트(`skylogis-project/`)에서 docs를 중첩 클론하고, 상위 레포가 docs를 추적하지 않게 제외한다.

```powershell
git clone https://github.com/skylogis-project/skylogis-docs.git skylogis-docs
```

```powershell
Add-Content -Path .git/info/exclude -Value "skylogis-docs/" -Encoding utf8
```

### 2. 매번 작업 흐름

```mermaid
flowchart LR
  A["git pull --rebase"] --> B{"무엇을 바꾸나?"}
  B -->|"값: IP·계정·포트"| C["00-ssot 소유 문서"]
  B -->|"구축·공격·분석·검증 결과"| D["01~05 파트 문서"]
  B -->|"원칙·범위·절차"| E["project-plan.md<br/>+ §8 변경 이력"]
  B -->|"정할 수 없음"| F["[미정 O-xx] 표시<br/>+ decision-log §2"]
  B -->|"피드백 수령"| G["07-feedback 원문<br/>+ tracker"]
  C --> H["git grep으로<br/>옛 값 복사본 확인"]
  D --> H
  E --> H
  F --> H
  G --> H
  H --> I["커밋<br/>docs: / chore: / fix:"]
  I --> J["git push origin main"]
```

| 순서 | 할 일 | 방법 |
| --- | --- | --- |
| 1 | 최신화 | `skylogis-docs`에서 `git pull --rebase` — 작업 시작 전에 반드시 |
| 2 | 고칠 문서 찾기 | 값이면 `00-ssot/project-plan.md` §7 **소유 문서 표**, 작업이면 위 문서 목록의 담당 파트 문서 |
| 3 | 수정 | 아래 §3 "상황별로 어디를 고치나"와 §4 작성 규칙을 따른다 |
| 4 | 자기 점검 | 바꾼 값이 다른 문서에 복사돼 있지 않은지 검색(`git grep "<옛 값>"`), 링크가 맞는지 확인 |
| 5 | 커밋·push | §5 커밋 규칙 |

### 3. 상황별로 어디를 고치나

| 상황 | 고칠 곳 | 함께 할 일 |
| --- | --- | --- |
| IP·포트·호스트명·허용 통신이 바뀜 | `00-ssot/hosts-and-network.md` | 이유가 중요하면 `decision-log.md` D 항목 추가 |
| 계정·권한·실습 비밀번호가 바뀜 | `00-ssot/accounts-registry.md` | 동일 |
| 목적·원칙·범위·절차가 바뀜 | `00-ssot/project-plan.md` | §8 변경 이력에 한 줄 |
| 아직 못 정한 값이 생김 | 문서에 `[미정 O-xx]` 표시 | `decision-log.md` §2에 O 항목 등록 (담당·후보안) |
| 미정 사항을 정함 | 해당 소유 문서에 값 기입, `[미정]` 표시 제거 | O 항목을 D 항목으로 옮김 |
| 구축·설정을 끝냄 | 해당 `01-infra/` 문서의 설정값·검수표(현황 열) | 코드 레포 `infra/`와 내용 일치 |
| 공격을 수행함 | `02-attack/` 해당 단계 문서, `killchain-overview.md` §5 수행 기록 | 캡처는 `assets/attack-off/` |
| 분석 결과가 나옴 | `03-dfir/master-timeline-ioc.md` (근거 증거 ID 필수) | 원본 증거는 레포 밖, 해시만 기록 |
| 룰·패치를 적용·검증함 | `05-remediation/` 해당 문서, `verification-off-vs-on.md` 대조표 | 캡처는 `assets/verify-on/` |
| 일정·담당이 바뀜 | `00-ssot/wbs-schedule.md` | — |
| 멘토·강사 피드백을 받음 | `07-feedback/feedback-0N-<주체>.md` 원문 추가 | `feedback-tracker.md`에 항목별 상태 기록, 반영하면 상태 갱신 |
| 산출물 진행 | `06-compliance/deliverables-checklist.md` | — |

### 4. 작성 규칙

- **값은 소유 문서 한 곳에만** 정의하고 다른 문서는 링크한다(`00-ssot/project-plan.md` §7). 두 문서가 다르면 소유 문서가 맞다.
- 정해지지 않은 값을 추측해 채우지 않는다. `[미정 O-xx]`로 두고 `decision-log.md` §2에 등록한다.
- 파일명에 버전·날짜를 붙이지 않는다(`-v2`, `_최종` 금지). 이력은 Git으로 본다. 계획서 v2.0 원문은 `git show d4d1f55:00-ssot/project-plan.md`.
- 시각은 UTC로 적는다.
- 문서 머리말(담당·코드 경로·상태·기준일)을 갱신한다.
- 현황 기호: ✅ 완료 · 🔄 진행 · ⏳ 대기 · ⚠️ 지연/차단. 피드백 표는 ℹ️ 참고를 추가로 쓴다.
- 캡처 파일명: `assets/<폴더>/<시험·단계 ID>-<내용>.png` (예: `assets/attack-off/V1-01-off.png`). 공인 IP·비밀번호는 가린다.
- 실제 AWS 키·개인키·팀원 개인 공인 IP·개인 이메일·개인 GitHub 계정은 기록하지 않는다(`<PLACEHOLDER>`). 실습용 비밀번호는 `accounts-registry.md`에만 기록한다(Private 레포 유지).
- 대용량 증거(`.vmem`, `.pcap`, `.evtx`, `.zip`, 영상)는 커밋하지 않는다(`.gitignore`). 레포에는 해시와 위치만 남긴다.
- 피드백 원문(`07-feedback/feedback-0N-*.md`)은 고치지 않는다. 해석·반영은 `feedback-tracker.md`에만 쓴다.

### 5. 커밋 규칙

- 브랜치 없이 **`main`에 직접** 커밋하고 push한다. push 전에 `git pull --rebase`로 팀원 변경을 먼저 받는다.
- 한 커밋에는 한 주제만 담는다(예: "DB 계정 권한 변경"과 "WBS 일정 수정"은 따로).
- 메시지 접두어: `docs:` 문서 내용 · `chore:` 설정·구조(`.gitattributes` 등) · `fix:` 잘못된 값 정정. 본문에 바꾼 이유와 관련 D/O/FB 번호를 적는다.
- 충돌이 나면 소유 문서의 최신 값을 기준으로 합치고, 판단이 어려우면 해당 담당과 확인한 뒤 push한다.
- `main` 이력을 다시 쓰지 않는다(`push --force`, 공유된 커밋 rebase 금지). 문서에 적힌 커밋 해시(`d4d1f55`)가 깨진다.

### 6. 다이어그램 한눈에 보기 (갤러리)

문서 곳곳의 Mermaid 다이어그램을 한 페이지에서 목차와 함께 볼 수 있다. 회의·리뷰 때 팀원끼리 같이 보거나, 그림을 고친 뒤 깨진 게 없는지 확인할 때 쓴다.

```powershell
node tools/diagram-gallery.mjs
```

```powershell
start diagram-gallery.html
```

- 레포 루트에 `diagram-gallery.html`이 만들어진다. 브라우저로 열면 문서·절별 목차, 이름 검색, 그림별 원본 위치(`파일:줄`)와 Mermaid 원문이 보인다.
- 문법 오류가 있는 그림은 빨간 테두리와 오류 메시지로 표시되고, 상단 상태가 "오류 N개"로 바뀐다. **다이어그램을 고쳤으면 push 전에 한 번 돌려 본다.**
- 필요한 것: Node 18 이상, 인터넷(페이지가 jsDelivr에서 Mermaid 11을 불러온다). 추가 설치 패키지는 없다.
- 생성 파일은 `.gitignore` 대상이라 커밋되지 않는다. 문서가 바뀌면 다시 생성한다.

### 7. AI 코딩 도구(Claude Code·Cursor)로 작업할 때

- 이 레포의 `AGENTS.md`가 작업 규칙이다. AI에게 문서 수정을 맡기기 전에 `git pull --rebase`를 먼저 한다.
- 요청할 때 소유 문서와 담당 범위를 같이 알려 주면 정확하다. 예: "`hosts-and-network.md`의 `SKY-API01` 포트를 바꾸고, 그 포트를 쓰는 문서를 찾아 링크만 남겨 줘."
- AI가 만든 값·결론은 그대로 확정하지 않는다. 미정이면 `[미정]`으로 남기게 하고, 분석 결과는 근거 증거 ID를 확인한 뒤 반영한다.
- 산출물(보고서·발표)용 문장은 팀원이 직접 다듬는다(피드백 FB2-10).

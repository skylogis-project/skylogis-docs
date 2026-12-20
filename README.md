# skylogis-docs

하늘로지스(Sky Logis) 하이브리드 환경 침해사고 원인 분석 및 대응방안 도출 프로젝트의 **공통 설계 문서** 레포다. 코드 레포(`infra/`, [`attack/`](https://github.com/skylogis-project/skylogis-killchain), `dfir/`, AI는 `skylogis-ai` 레포 `app/`·`board/`·`eval/`, `remediation/`, `deliverables/`)와 1:1로 대응한다. 코드는 하나로 합치지 않고 `skylogis-project` 조직 안에 파트별 레포로 둔다(D-58): [`skylogis-ai`](https://github.com/skylogis-project/skylogis-ai)(AI), [`skylogis-cloud`](https://github.com/skylogis-project/skylogis-cloud)(`infra/cloud/terraform/`·`infra/cloud/bootstrap/`·`infra/cloud/vulnerable/`), [`skylogis-web`](https://github.com/skylogis-project/skylogis-web)(`infra/cloud/portal/`, 배송 포털).

- 기간: 2026-12-02 ~ 2026-12-28 (4주) · 팀: 3명
- 계획 개요: [`00-ssot/project-plan.md`](00-ssot/project-plan.md) (계획서 v2.0에서 출발한 살아 있는 문서, 원문은 커밋 `d4d1f55`)
- 구성도: [`assets/infra/architecture.png`](assets/infra/architecture.png)
- **작업 규칙의 정본은 [`AGENTS.md`](AGENTS.md)다.** 이 README는 사람용 안내이며, 두 문서가 다르면 `AGENTS.md`가 맞다.

## 레포 구조 한눈에 보기

코드 레포의 각 폴더는 docs의 같은 번호 폴더와 1:1로 대응하고, 모든 파트 문서는 `00-ssot/`의 값을 참조한다.

```mermaid
flowchart LR
  subgraph CODE["코드 레포 (skylogis-project 조직 안 파트별 레포, D-58)"]
    direction TB
    C1["infra/<br/>피해 환경 구축 · 룰 OFF"]
    C2["attack/<br/>5단계 킬체인"]
    C3["dfir/<br/>초동대응 · 포렌식"]
    C4["skylogis-ai<br/>app/ · board/ · 사건 카드"]
    C5["remediation/<br/>룰 ON · 패치 · 검증"]
    C6["deliverables/<br/>산출물 7종"]
  end
  subgraph DOCS["문서 레포 skylogis-docs/ (독립 Git)"]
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

1. `AGENTS.md` — 작업 규칙 (AI뿐 아니라 사람도 같은 규칙을 따른다)
2. `00-ssot/project-plan.md` — 목적·원칙·범위·절차, **값의 소유 문서 목록(§7)**
3. `00-ssot/decision-log.md` — 결정의 이유, **미정 사항(O-xx)**
4. `00-ssot/hosts-and-network.md`, `00-ssot/accounts-registry.md` — 모든 IP·계정 값
5. 담당 파트 문서 (아래 목록)

## 문서 목록

주 담당은 역할 코드(아래 범례)로 적었다. 공동 담당 등 상세는 각 문서 머리말을 본다.

| 폴더 | 문서 | 내용 | 주 담당 |
| --- | --- | --- | --- |
| (루트) | `AGENTS.md` | 문서 작성·Git·AI 작업 규칙 (정본) | 전원 |
| | `CLAUDE.md` | Claude Code가 `AGENTS.md`를 읽게 하는 진입 파일 (규칙 추가 금지) | — |
| | `GEMINI.md` | Gemini CLI가 `AGENTS.md`를 읽게 하는 진입 파일 (규칙 추가 금지) | — |
| `00-ssot/` | `project-plan.md` | 목적·원칙·범위·절차, 값의 소유 문서 목록, 계획 변경 이력 | 전원 |
| | `decision-log.md` | 결정의 이유(D-xx)·미정 사항(O-xx)·참조 문서 개정 목록 | 전원 |
| | `company-profile.md` | 가상기업 프로파일·조직·R&R·의도적 취약점 | 전원 |
| | `hosts-and-network.md` | 호스트·IP·포트·허용 통신 매트릭스·라우팅·물리 배치·시각 기준 | 전원 |
| | `accounts-registry.md` | AD·메일·DB·관리 계정과 실습 비밀번호 | 전원 |
| | `safety-checklist.md` | 실습 안전 원칙·세션 점검·비용·해체 | 전원 |
| | `wbs-schedule.md` | 팀 역할·마일스톤·WBS·일정 위험 | 전원 |
| `01-infra/` | `cloud-aws-web-dmz.md` | AWS VPC·SG·게이트웨이·배송 포털·로깅·사전 테스트 | R-AWS |
| | `onprem-pfsense-suricata.md` | `SKY-FW01` 망분리 룰·WireGuard·Suricata·로그 송신 | R-NET |
| | `onprem-workstation-sky-pc01.md` | 업무 PC 취약 구성·Sysmon·감사 정책 | R-WIN |
| | `onprem-servers-dc-db-api.md` | DC(AD·메일)·DB(스키마·권한)·API 서버 | R-WIN, R-DB |
| | `onprem-wazuh-siem.md` | Wazuh 수집·보관·가시화·룰 ID 체계 | R-SIEM |
| `02-attack/` | `killchain-overview.md` + `stage1~5` | 5단계 킬체인 절차·증거·OFF/ON 기대 결과 | R-ATK |
| `03-dfir/` | [`triage-and-wazuh-logs.md`](03-dfir/triage-and-wazuh-logs.md) | 초동대응·Windows/Linux 수집기 실행 및 사전 시험·상관분석 쿼리 | R-DFIR |
| | `memory-vol3-and-disk-eztools.md` | 메모리·디스크·악성 파일 분석 | R-DFIR |
| | `integrity-wateringhole.md` | 승인 원본 해시·피해 다운로드 산정·복구 검증 | R-DFIR (실무 R-AWS·R-WIN 담당자) |
| | `master-timeline-ioc.md` | UTC 타임라인·IOC·근본 원인 | R-DFIR |
| `04-ai/` | `ai-anomaly-timeline-module.md` | 로컬 LLM 보안분석 설계 개요 — 원칙, 사람 검증, 평가 지표, 보안·운영 규칙, 이전 구조 요약 | R-AI |
| | `ai-server-live-analysis.md` | AI 서버 실시간 분석 현행 구조 — 구성, 모델 설정, 운영, 검증 기록, 한계, 미확정 | R-AI |
| | `local-llm-setup-guide.md` | 이전 구조: 노트북 C(`SKY-AI01`) 구축 실행 가이드 (실측 보정 반영) | R-AI |
| | `local-llm-build-log.md` | 이전 구조: 노트북 노드 구축 실측 기록 (12/04~12/08) | R-AI |
| `05-remediation/` | `suricata-wazuh-rules.md` | 탐지·차단 룰 카탈로그·초안 | R-REM (R-SIEM, R-NET) |
| | `secure-coding-and-hardening.md` | 근본 원인별 패치·하드닝 | R-REM (각 구축 파트) |
| | `verification-off-vs-on.md` | OFF/ON 대조표·정상 업무 회귀 | R-REM |
| `06-compliance/` | `pipa-ismsp-gap-diagnosis.md` | 개인정보보호법 통지·신고, ISMS-P 미흡 통제 | R-ISMS |
| | `deliverables-checklist.md` | 최종 산출물 7종 현황·검수 기준 | 산출물별 |
| `07-feedback/` | `feedback-0N-*.md` | 멘토·강사 피드백 원문 (수정하지 않음) | — |
| | `feedback-tracker.md` | 피드백 항목별 반영 현황·검토 필요 항목 | 전원 |
| `assets/` | `infra/`, `attack-off/`, `verify-on/` | 문서 삽입용 경량 캡처 | — |
| `tools/` | `check-links.mjs` | 문서 간 상대 링크 검사 | 전원 |
| | `diagram-gallery.mjs` | 모든 Mermaid 다이어그램을 한 페이지로 모으는 갤러리 생성기 | 전원 |

**역할 코드:** R-PM 총괄 · R-DOC 문서·일정 · R-AWS 클라우드·포털 · R-NET 경계망 · R-WIN Windows 표적 환경(AD·메일·업무 PC) · R-DB DB·API · R-SIEM 관제 · R-AI 로컬 LLM · R-ATK 공격 · R-DFIR 사고 분석 · R-REM 재발방지 · R-ISMS 보고·컴플라이언스 · R-ALL 전원. 코드별 정·부 담당자와 활동별 세부 담당은 [`00-ssot/wbs-schedule.md`](00-ssot/wbs-schedule.md) §1에서 관리한다.

## docs 사용 가이드라인

### 1. 처음 한 번 — 로컬 연결

```powershell
git clone https://github.com/skylogis-project/skylogis-docs.git skylogis-docs
```

- AI 도구(Claude Code·Gemini CLI·Codex)와 편집기는 **`skylogis-docs/` 폴더를 작업 폴더로 열어서** 쓴다. 상위 폴더에서 열면 docs 규칙(`AGENTS.md`)이 늦게 로드되거나 빠질 수 있다.
- 코드 레포가 Git 레포로 만들어지면, 상위 레포가 docs를 추적하지 않게 해야 한다. 가장 좋은 방법은 코드 레포의 `.gitignore`에 `/skylogis-docs/`를 한 번 넣어 두는 것이다. 개인 설정으로 하려면 코드 레포 루트에서 **상위에서 `git add`를 하기 전에** 아래를 실행한다. 코드 레포가 아직 Git이 아니면 이 단계는 건너뛴다.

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
  C --> H["셀프 점검<br/>옛 값 grep · 링크 검사"]
  D --> H
  E --> H
  F --> H
  G --> H
  H --> I["커밋<br/>docs: / chore: / fix:"]
  I --> P["git pull --rebase"]
  P --> J["git push origin main"]
  P -->|충돌| K["해결 후 rebase --continue"]
  K --> J
```

| 순서 | 할 일 | 방법 |
| --- | --- | --- |
| 1 | 최신화 | `skylogis-docs`에서 `git pull --rebase` — 작업 시작 전에 |
| 2 | 고칠 문서 찾기 | 값이면 `00-ssot/project-plan.md` §7 **소유 문서 표**, 상황별 위치는 아래 §3 표 |
| 3 | 수정 | `AGENTS.md` §1~§5 규칙을 따른다 |
| 4 | 셀프 점검 | `AGENTS.md` §7 — 옛 값 검색, `node tools/check-links.mjs`, 다이어그램을 고쳤으면 갤러리 확인 |
| 5 | 커밋·push | 아래 §4 |

### 3. 상황별로 어디를 고치나

| 상황 | 고칠 곳 | 함께 할 일 |
| --- | --- | --- |
| IP·포트·호스트명·허용 통신이 바뀜 | `00-ssot/hosts-and-network.md` | 이유가 중요하면 `decision-log.md` D 항목 추가 |
| 계정·권한·실습 비밀번호가 바뀜 | `00-ssot/accounts-registry.md` | 동일 |
| 목적·원칙·범위·절차가 바뀜 | `00-ssot/project-plan.md` | §8 변경 이력에 한 줄 |
| 아직 못 정한 값이 생김 | 문서에 `[미정 O-xx]` 표시 | `decision-log.md` §2에 O 항목 등록 (담당·후보안) |
| 미정 사항을 정함 | 해당 소유 문서에 값 기입, `[미정]` 표시 제거 | O 행은 남기고 "종결 → D-xx"로 표시, 새 D 행 추가, `git grep "O-xx"`로 참조 일괄 교체 |
| 구축·설정을 끝냄 | 해당 `01-infra/` 문서의 설정값·검수표(현황 열) | 코드 레포 `infra/`와 내용 일치, ✅는 실제 확인 근거가 있을 때만 |
| 공격을 수행함 | `02-attack/` 해당 단계 문서, `killchain-overview.md` §5 수행 기록 | 캡처는 `assets/attack-off/` |
| 분석 결과가 나옴 | `03-dfir/master-timeline-ioc.md` (근거 증거 ID 필수) | 원본 증거는 레포 밖, 해시만 기록 |
| 룰·패치를 적용·검증함 | `05-remediation/` 해당 문서, `verification-off-vs-on.md` 대조표 | 캡처는 `assets/verify-on/` |
| 일정·담당이 바뀜 | `00-ssot/wbs-schedule.md` | — |
| 멘토·강사 피드백을 받음 | `07-feedback/feedback-0N-<주체>.md` 원문 추가 | `feedback-tracker.md`에 항목별 상태 기록, 반영하면 상태 갱신 |
| 산출물 진행 | `06-compliance/deliverables-checklist.md` | — |

### 4. 커밋·push (사람용 요약)

규칙 전문은 `AGENTS.md` §6. 핵심만 정리한다.

- 브랜치 없이 **`main`에 직접** 커밋하고 push한다. 한 커밋에는 한 주제, 접두어 `docs:` / `chore:` / `fix:`.
- push 전에 `git pull --rebase`로 팀원 변경을 먼저 받는다.
  - 이 명령은 **아직 push하지 않은 내 커밋만** 팀원 커밋 뒤로 다시 쌓으므로 안전하다. 금지하는 것은 **이미 push한 커밋**의 rebase·amend·reset이다.
  - 수정 중(미커밋)이면 pull이 거부된다. 먼저 커밋하거나 `git stash` 한 뒤 pull 하고, stash를 썼다면 `git stash pop`.
- 충돌이 나면: `git status`로 충돌 파일 확인 → 파일 수정 → `git add <파일>` → `git rebase --continue`. 막히면 `git rebase --abort`로 되돌리고 담당자와 확인한다.
- push가 거부되면(`rejected`) 다시 `git pull --rebase` 후 push한다. `--force`는 쓰지 않는다. 문서에 적힌 커밋 해시(`d4d1f55`)가 깨진다.
- AI는 커밋까지는 스스로 할 수 있고, **push는 사람이 요청할 때만** 한다.

### 5. 다이어그램 한눈에 보기 (갤러리)

문서 곳곳의 Mermaid 다이어그램을 한 페이지에서 목차와 함께 볼 수 있다. 회의·리뷰 때 팀원끼리 같이 보거나, 그림을 고친 뒤 깨진 게 없는지 확인할 때 쓴다.

```powershell
node tools/diagram-gallery.mjs
```

```powershell
start diagram-gallery.html
```

- 레포 루트에 `diagram-gallery.html`이 만들어진다. 브라우저로 열면 문서·절별 목차, 이름 검색, 그림별 원본 위치(`파일:줄`)와 Mermaid 원문이 보인다.
- 문법 오류가 있는 그림은 빨간 테두리와 오류 메시지로 표시되고, 상단 상태가 "오류 N개"로 바뀐다. **렌더 결과는 브라우저에서만 확인된다.** 명령 실행만으로는 오류를 알 수 없다.
- `node tools/diagram-gallery.mjs --list`는 다이어그램 위치 목록만 출력한다(검증 아님).
- 필요한 것: Node 18 이상, 인터넷(페이지가 jsDelivr에서 Mermaid 11을 불러온다). 추가 설치 패키지는 없다.
- 생성 파일은 `.gitignore` 대상이라 커밋되지 않는다. 문서가 바뀌면 다시 생성한다.
- 평소에는 GitHub에서 `.md`를 열면 Mermaid가 바로 그려지므로 최신 그림은 GitHub에서 보면 된다.

### 6. AI 코딩 도구로 작업할 때 (Claude Code · Gemini CLI · Codex)

세 도구 모두 같은 `AGENTS.md`를 읽도록 맞춰 두었다. 규칙은 `AGENTS.md`에만 쓰고, 진입 파일(`CLAUDE.md`, `GEMINI.md`)에는 추가하지 않는다.

| 도구 | 실행 위치 | 규칙을 읽는 방법 | 읽혔는지 확인 |
| --- | --- | --- | --- |
| Claude Code | `skylogis-docs/` | `CLAUDE.md`의 `@AGENTS.md` import | `/memory` 에 `AGENTS.md` 표시 |
| Gemini CLI | `skylogis-docs/` | `GEMINI.md`의 `@./AGENTS.md` import | `/memory show` 에 `AGENTS.md` 내용 표시 |
| Codex | `skylogis-docs/` 또는 그 하위 폴더 | Git 루트의 `AGENTS.md`를 직접 읽음 | 확인 명령이 없다. "현재 적용된 지침을 요약해 줘"라고 물어 §2 내용이 나오는지 본다 |

- 다른 폴더에서 실행하면 도구에 따라 규칙이 빠질 수 있다. 특히 Codex는 Git 루트부터 실행 위치까지 내려오며 읽으므로, 상위 폴더에서 실행하면 docs의 `AGENTS.md`를 읽지 않는다.
- 각자 PC의 전역 지침 파일(`~/.claude/CLAUDE.md`, `~/.gemini/GEMINI.md`, `~/.codex/AGENTS.md`)도 함께 적용된다. 이 레포 규칙과 충돌하는 내용을 전역에 두지 않는다.
- 웹·앱 채팅(ChatGPT, Gemini 웹 등)은 레포를 읽지 못한다. 그런 채팅으로 문서를 고칠 때는 `AGENTS.md`를 먼저 첨부하고, 결과는 사람이 검토한 뒤 반영하며 `node tools/check-links.mjs`를 돌린다.
- AI에게 맡기기 전에 `git pull --rebase`를 먼저 한다.
- 요청할 때 소유 문서와 담당 범위를 같이 알려 주면 정확하다. 예: "`hosts-and-network.md`의 `SKY-API01` 포트를 바꾸고, 그 포트를 쓰는 문서를 찾아 링크만 남겨 줘."
- 결정은 사람이 한다. AI가 스스로 하지 않도록 정한 일(원칙 변경, 미정 사항 확정, 비밀번호 생성, 근거 없는 ✅ 등)은 `AGENTS.md` §2에 있다. 결정할 일이 생기면 AI는 묻거나 `[미정]`으로 남긴다.
- AI가 "점검 완료"라고 보고하면 무엇을 실행했는지 확인한다. 실행하지 않은 점검은 "미실행"으로 보고하는 것이 규칙이다(`AGENTS.md` §7).

# skylogis-docs AI 작업 규칙

> 이 파일이 **문서 작성·Git·AI 작업 규칙의 정본**이다. `README.md`는 사람용 안내이며, 두 문서가 다르면 이 파일이 맞다.
> Claude Code·Gemini CLI·Codex 모두 이 파일 하나를 읽는다. Codex는 직접 읽고, Claude Code는 `CLAUDE.md`, Gemini CLI는 `GEMINI.md`의 import로 읽는다. `CLAUDE.md`·`GEMINI.md`에는 규칙을 추가하지 않는다.

## 0. 작업 환경

- AI 도구는 **`skylogis-docs/` 폴더를 작업 폴더로 열어서** 실행한다. 상위 폴더에서 열면 이 규칙이 늦게 로드되거나 빠질 수 있다.
- 상위 폴더(코드 레포)의 `CLAUDE.md`·`AGENTS.md`와 내용이 다르면, docs 작업에는 이 파일이 우선한다.
- 작업을 시작하기 전에 `git pull --rebase`로 최신 상태를 받는다.
- 본문은 한국어로 쓴다. 식별자·명령·경로·로그·설정값은 원문 그대로 백틱으로 감싼다.
- 상황별로 어느 문서를 고치는지는 `README.md` §3 표를 따른다.
- 이 파일은 30KB 이하로 유지한다(Codex는 기본 32KiB까지만 읽는다). 길어지면 세부 내용을 소유 문서로 옮기고 여기에는 규칙만 남긴다.

## 1. 기준 문서 (값의 소유 문서)

- 팀 역할 코드(R-xx)와 담당자는 `00-ssot/wbs-schedule.md` §1을 따른다.
- 각 값은 **소유 문서 한 곳에만** 정의한다. 목록은 `00-ssot/project-plan.md` §7. 두 문서가 다르면 그 값의 소유 문서가 맞고, 다른 쪽을 고친다.
- 목적·원칙(보안 솔루션 3종 제한, 룰 OFF→ON 검증)·범위·절차는 `00-ssot/project-plan.md`를 따른다.
- 모든 IP, 호스트명, 포트, 허용 통신, 물리 배치는 `00-ssot/hosts-and-network.md`를 따른다.
- 모든 AD, 메일, DB, OS, 서비스 계정 정보는 `00-ssot/accounts-registry.md`를 따른다.
- 결정의 이유와 미정 사항은 `00-ssot/decision-log.md`에 있다. 다른 문서에 값을 다시 적기보다 소유 문서를 링크한다.
- 상위 폴더 `../reference/`의 원본 설계서(클라우드 V1.2 등, 로컬에만 있어 팀원마다 없을 수 있음)는 참고 자료다. 원본 값과 docs가 다르면 `decision-log.md`의 판정이 우선이며, 원본 값을 근거로 docs를 바꾸지 않는다.
- 코드 경로 ↔ 문서 대응은 각 문서 머리말의 `**코드:**` 필드가 소유한다(코드 레포 생성 전까지는 예정 경로). 코드 경로로 문서를 찾을 때는 `git grep -n -F "infra/cloud/" -- "*.md"`처럼 검색한다.

### 파트별 문서

- AWS Terraform·게이트웨이 EC2·배송 포털 → `01-infra/cloud-aws-web-dmz.md`
- WireGuard·pfSense·Suricata → `01-infra/onprem-pfsense-suricata.md` (탐지·차단 룰은 `05-remediation/suricata-wazuh-rules.md`)
- 업무 PC(Win10·WinRAR·Sysmon) → `01-infra/onprem-workstation-sky-pc01.md`
- SKY-DC01·SKY-DB01·SKY-API01 → `01-infra/onprem-servers-dc-db-api.md`
- Wazuh → `01-infra/onprem-wazuh-siem.md`, AI 분석 설계 개요 → `04-ai/ai-anomaly-timeline-module.md`, 현행 AI 서버 구조 → `04-ai/ai-server-live-analysis.md` (이전 노트북 노드 구축은 `04-ai/local-llm-setup-guide.md`, 실측은 `local-llm-build-log.md`)
- 공격 재현 → `02-attack/`, 포렌식·타임라인·IOC → `03-dfir/`
- 탐지 룰·패치·재검증 → `05-remediation/`
- 법규·산출물 → `06-compliance/`
- 멘토·강사 피드백 → 원문 `07-feedback/feedback-0N-*.md`, 반영 현황 `07-feedback/feedback-tracker.md`

## 2. AI의 결정 권한

### 2.1 항상 금지 (사람이 지시해도 하지 않는다)

- `07-feedback/feedback-0N-*.md` 원문은 오타도 고치지 않는다. 해석·반영은 `feedback-tracker.md`에만 쓴다.
- D·O·FB·S·V·A 등 번호를 지우거나 다시 매기지 않는다.
- 근거 없이 ✅·PASS·검증 결과·타임라인 "확정"을 쓰지 않는다. 이런 상태는 사람이 실행·확인한 근거(명령 출력, 캡처, 증거 ID)가 있을 때만 쓴다.

### 2.2 사람이 결정을 말했을 때만 한다

아래 일은 AI가 스스로 판단해서 하지 않는다. 사람이 대화에서 결정을 말했을 때만 하고, 기록할 때 근거 열에 "사용자 확정(YYYY-MM-DD)"을 적는다.

- `project-plan.md` §2 원칙·범위, `safety-checklist.md` S-01~S-11의 변경·완화
- `[미정 O-xx]`, `<미정>`, `<미정: 담당>` 값 채우기. 일정 문서의 "기본안" 같은 문구도 자동 적용하지 않으며, 안전 원칙과 충돌하는 후보는 고르지 않는다.
- `decision-log.md` D 항목의 신규 확정·기존 판정 변경
- 비밀번호·키·계정명의 생성·변경(취약 암호 선정 포함)
- 두 문서가 다르고 어느 쪽이 실제 구축 상태인지 불분명할 때의 수정 — 이때는 고치지 말고 보고한다.

산출물(보고서·발표) 문장은 초안까지만 쓰고, 최종 문장은 팀원이 다듬는다(피드백 FB2-10).

## 3. 미정 표기와 폐기된 값

- **미정 표기는 두 가지다.** `[미정 O-xx]`는 설계 결정이 필요한 항목이며 `decision-log.md` §2에 등록되어 있다. `<미정>`·`<미정: 담당>`은 담당자가 나중에 넣을 단순 미입력 값이다. 어느 쪽도 AI는 채우지 않는다.
- **O 항목을 결정하면** O 행은 지우지 않고 상태 열을 "종결 → D-xx"로 바꾼 뒤 새 D 행을 추가한다. 번호는 재사용하지 않는다. 문서 곳곳의 `[미정 O-xx]` 참조는 `git grep -n "O-xx"`로 찾아 함께 바꾼다.
- **폐기된 값**은 `decision-log.md` §1의 "버린 값(출처)" 열을 근거 열과 함께 읽고 판단한다. 같은 문자열이 다른 의미로는 유효할 수 있다.
  - 예: `svc_wms`는 Kerberoasting **크랙 대상으로서만** 폐기(대조군 계정으로는 유효), `10.20.40.20`은 **노트북 B 주소로서만** 폐기(AI 서버 주소로는 유효), `sky-wazuh`는 **호스트명으로서만** 폐기(코드 경로명으로는 유효), `sky_portal_app`·`skylogis.com`·Tailscale·`SkyLogis_Waybill_Template_2026.xlsx`, 운송장 형식 `SKY202612030001`(`^SKY[0-9]{12}$`)·`SK-2026-0001`은 전부 폐기(현행 형식은 `SL-202612-000001`).
  - `decision-log.md`, `07-feedback/` 원문, 문서 안의 "이전 값·버린 값" 대조표는 고치지 않는다. 그 밖에서 폐기값을 발견하면 **고치기 전에 보고**한다.

## 4. 작성 규칙

- 코드나 설정을 수정하면 대응하는 `.md` 문서의 설정값·명령어를 함께 갱신한다. 검증 결과는 §2.1의 근거 규칙을 따른다.
- 값이 변경되면 그 값의 소유 문서를 먼저 수정한다.
- **시각과 날짜:** 이벤트 시각(타임라인·로그·증거·공격 기록)은 UTC ISO 8601(`2026-12-14T02:13:05Z`)로 쓴다. 기준일·변경 이력·일정의 날짜는 KST 달력 날짜(`2026-12-05`)로 쓴다.
- **파일 머리말 형식** (`00-ssot/` 자유 형식 문서와 `07-feedback/` 원문은 제외). 필수 필드는 담당·코드·근거·상태·기준일이다. 기존 문서에 있는 추가 필드(ATT&CK, 자산, 입력·출력, 저장 등)는 지우지 않는다. 머리말 형식만 맞추는 수정은 다른 내용 수정과 섞지 말고 별도 커밋으로 한다.

  ```markdown
  > **담당:** R-xx · **코드:** `infra/...` · **근거:** `project-plan.md` §x · **상태:** 한 줄 설명 (기준일 YYYY-MM-DD)
  ```

  - "기준일"은 그 상태를 확인한 날이다. 내용을 확인하지 않고 날짜만 올리지 않는다.
- 현황 기호: ✅ 완료 · 🔄 진행 · ⏳ 대기 · ⚠️ 지연/차단 (피드백 표는 ℹ️ 참고 추가).
- 파일명에 버전·날짜를 붙이지 않는다(`-v2`, `_최종` 금지). 이력은 Git으로 본다. 계획서 v2.0 원문은 `git show d4d1f55:00-ssot/project-plan.md`.
- 탐지·차단 룰과 패치는 `05-remediation/`에만 둔다. `01-infra/` 문서는 룰 OFF 기준선만 다룬다.
- Mermaid 다이어그램은 값을 소유한 문서의 해당 절 안에 둔다.
- 캡처 파일명은 `assets/<폴더>/<시험·단계 ID>-<내용>.png`(예: `assets/attack-off/V1-01-off.png`). 공인 IP·비밀번호는 가린다.

## 5. 보안·안전

- 실제 AWS Access Key, SSH·WireGuard 개인키, 팀원 개인 공인 IP, 개인 이메일, 개인 GitHub 계정명은 기록하지 않고 `<PLACEHOLDER>`로 둔다.
- 실습용 비밀번호는 `accounts-registry.md`에만 기록한다. 다른 문서의 설정 예시에는 `<accounts-registry §3: webapp_user>`처럼 위치만 적는다.
- 대용량 증거(`.vmem`, `.raw`, `.pcap`, `.evtx`)와 모사 악성 파일(`.zip`, `.rar`, `.SKYLOCK`), 영상은 커밋하지 않는다(`.gitignore`). 레포에는 해시와 위치만 남긴다.
- 공격 관련 문서·절차는 `safety-checklist.md`를 따른다. 요지:
  - 공개 레드팀 도구(Mimikatz, Rubeus, Impacket, SharpHound 등)는 **프로젝트 랩 자산 대상으로만** 기술한다(S-06, S-11).
  - 야생 악성코드 샘플, 실제로 암호화하는 랜섬웨어, 자가 전파 코드와 그 다운로드 링크는 쓰지 않는다. 직접 만드는 페이로드·모사 파일은 표식 생성·랩 내부 리버스셸처럼 무해한 동작만 기술한다(S-06).
  - 모사 악성 파일을 랩 밖으로 보내는 절차를 쓰지 않는다(S-07).

## 6. Git

- git 명령은 docs 루트(`skylogis-docs/`)에서만 실행한다. 다른 위치라면 `git -C <docs 경로>`를 쓴다.
- **커밋은 작업 단위로 해도 된다. push는 사람이 명시적으로 요청할 때만** 한다. 브랜치는 만들지 않고 `main`에 커밋한다.
- 커밋 전에 `git status`로 바뀐 파일을 확인하고 `git add`에는 파일을 지정한다(`git add -A`·`git add .` 금지).
- 한 커밋에는 한 주제만 담는다. 메시지 접두어: `docs:` 문서 내용 · `chore:` 설정·구조 · `fix:` 잘못된 값 정정. 본문에 바꾼 이유와 관련 D·O·FB 번호를 적는다.
- push 전에 `git pull --rebase`로 팀원 변경을 받는다. 충돌이 나거나 push가 거부되면 **멈추고 보고**한다.
- 커밋했으면 보고에 커밋 해시와 아직 push되지 않은 커밋 수(`git status -sb`의 `ahead N`)를 적는다. 사람이 모르는 로컬 커밋이 쌓이지 않게 하기 위해서다.
- 금지: `push --force`, 이미 push한 커밋의 `commit --amend`·`rebase`·`reset`, `--no-verify`, `git add -f`(무시된 파일 강제 추가).

## 7. 작업 후 셀프 점검과 보고

문서를 고친 뒤 아래를 실행하고, 결과를 그대로 보고한다. **실행하지 않은 점검은 "미실행"으로 보고한다.**

1. 바꾼 값의 옛 값이 남았는지 이력 문서를 빼고 검색한다.
   `git grep -n -F "<옛 값>" -- . ":!00-ssot/decision-log.md" ":!07-feedback/feedback-0*"`
   남은 결과가 대조표 문맥인지 확인한다.
2. 상대 링크 검사: `node tools/check-links.mjs` → "깨진 링크 0개". 이 도구는 `[텍스트](경로)` 형식 링크만 검사한다. 본문의 백틱 파일명(`` `hosts-and-network.md` `` 등)은 검사하지 않으므로, 파일 이름을 바꾸거나 옮겼다면 `git grep -n "<옛 파일명>"`도 실행한다.
3. 다이어그램을 바꿨다면 `node tools/diagram-gallery.mjs`로 생성한 뒤 **브라우저에서** 상단 상태가 "전체 N개 정상"인지(또는 `window.__gallery.bad`가 빈 배열인지) 확인한다. 브라우저로 확인하지 못했으면 "렌더 미확인"으로 보고한다. CLI 실행만으로는 렌더 오류를 알 수 없다.
4. 머리말 상태·기준일은 실제로 확인한 내용이 있을 때만 갱신한다.

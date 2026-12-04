# skylogis-docs

하늘로지스(Sky Logis) 하이브리드 환경 침해사고 원인 분석 및 대응방안 도출 프로젝트의 **공통 설계 문서** 레포다. 코드 레포(`infra/`, `attack/`, `dfir/`, `ai/`, `remediation/`)와 1:1로 대칭되며, 각 팀원의 로컬 프로젝트 폴더 안에 중첩 클론해 쓴다.

- 기간: 2026-12-02 ~ 2026-12-28 (4주) · 팀: 3명
- 계획 개요: [`00-ssot/project-plan.md`](00-ssot/project-plan.md) (계획서 v2.0에서 출발한 살아 있는 문서, 원문은 태그 `plan-v2.0`)
- 구성도: [`assets/infra/architecture.png`](assets/infra/architecture.png)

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
| `assets/` | `infra/`, `attack-off/`, `verify-on/` | 문서 삽입용 경량 캡처 | — |

## 역할 (R&R)

| 역할 | 범위 | 담당자 |
| --- | --- | --- |
| R-CLD | AWS·배송 포털 | `<이름>` |
| R-ONP | 노트북 A — pfSense·업무 PC·DC·DB·API | `<이름>` |
| R-SOC | 노트북 B·C — Wazuh·AI | `<이름>` |
| R-ATK | 공격 수행 (겸임) | `<이름>` |

## 작성 규칙

- 값은 소유 문서(`00-ssot/project-plan.md` §7) 한 곳에만 정의하고 다른 문서는 링크한다. 계획이 바뀌면 그 소유 문서만 고치고, 이유를 남길 만한 결정이면 `decision-log.md`에 D 항목을 추가한다.
- 정해지지 않은 값은 `[미정 O-xx]`로 표시하고 `decision-log.md` §2에 등록한다. 확정되면 D 항목으로 옮긴다.
- 현황 기호: ✅ 완료 · 🔄 진행 · ⏳ 대기 · ⚠️ 지연/차단.
- 시각은 UTC로 적는다.
- 실제 AWS 키·개인키·팀원 개인 공인 IP·개인 이메일·개인 GitHub 계정은 기록하지 않는다(`<PLACEHOLDER>`). 실습용 비밀번호는 `accounts-registry.md`에 기록한다(Private 레포 유지).
- 대용량 증거(`.vmem`, `.pcap`, `.evtx`, `.zip`, 영상)는 커밋하지 않는다(`.gitignore`). 레포에는 해시와 위치만 남긴다.

## 로컬 연결

```powershell
git clone https://github.com/<ORG>/skylogis-docs.git skylogis-docs
Add-Content -Path .git/info/exclude -Value "skylogis-docs/" -Encoding utf8
```

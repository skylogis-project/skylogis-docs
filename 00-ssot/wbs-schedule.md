# WBS 및 수행 일정 (SSOT)

> 기간: 2026-12-02(수) ~ 2026-12-28(월), 4주·수행 20일. 12/25(금)은 휴일로 본다. 수행 절차는 `project-plan.md` §4의 6단계를 따르며, 공격 시 룰 OFF → 분석 후 룰 ON 재검증 원칙을 지킨다.
> 상태 기호: ✅ 완료 · 🔄 진행 · ⏳ 대기 · ⚠️ 지연/차단. 현황은 기준일 2026-12-05에 참조 문서로 확인된 범위만 적는다.

## 1. 역할 (R&R)

| 역할 코드 | 역할 | 주요 담당 자산·문서 | 담당자 |
| --- | --- | --- | --- |
| R-CLD | 클라우드·웹 | AWS 테라폼, 게이트웨이 EC2, 배송 포털 / `01-infra/cloud-aws-web-dmz.md` | `<미정 O-10>` |
| R-ONP | 온프레미스 (노트북 A) | `SKY-FW01`, `SKY-PC01`, `SKY-DC01`, `SKY-DB01`, `SKY-API01` / `01-infra/onprem-*.md` | `<미정 O-10>` |
| R-SOC | 관제·AI (노트북 B·C) | `SKY-SIEM01`, `SKY-AI01` / `onprem-wazuh-siem.md`, `04-ai/` | `<미정 O-10>` |
| R-ATK | 공격 수행 (위 3명 중 겸임) | Kali, `02-attack/` | `<미정 O-10>` |
| R-ALL | 공동 | 분석·검증·산출물 | 전원 |

## 2. 마일스톤

| ID | 마일스톤 | 목표일 | 완료 기준 |
| --- | --- | --- | --- |
| M1 | 기획 완료 | 12/04 | 가상기업·자산 식별 대장·인프라 구성도·WBS 확정 (계획서 v2.0 합의) |
| M2 | 피해 환경 구축·로그 연동 완료 | 12/11 | 클라우드 사전 테스트 9항목 PASS + 온프레미스 ONP-01~ONP-08 PASS + 기준선 스냅샷 |
| M3 | 공격 수행 완료 (룰 OFF) | 12/16 | 5단계 각 단계 증거 발생 확인, 증거 스냅샷·체인 오브 커스터디 기록 |
| M4 | 분석 보고서 초안 | 12/21 | 침입 경로·UTC 타임라인·근본 원인·IOC, AI 초안 검증(ONP-09) |
| M5 | 재발방지 검증 완료 (룰 ON) | 12/23 | 동일 공격 재수행 OFF/ON 대조표 완성, 정상 업무 회귀 PASS, 승인 원본 복원(ONP-11) |
| M6 | 산출물 7종 완료 | 12/24 | `06-compliance/deliverables-checklist.md` 전 항목 완료 |
| M7 | 발표·시연 및 해체 | 12/28 | 발표 + AWS 해체 체크리스트 완료 |

## 3. 상세 WBS

| WBS | 작업 | 담당 | 기간 | 선행 | 산출물 / 문서 | 현황 (12/05) |
| --- | --- | --- | --- | --- | --- | --- |
| **1** | **기획** | | 12/02–12/04 | | | |
| 1.1 | 가상기업·시나리오 확정 | R-ALL | 12/02–12/03 | — | `company-profile.md` | ✅ |
| 1.2 | 자산 식별 대장 초안 | R-ALL | 12/03–12/04 | 1.1 | 산출물 3 (`xlsx`) | 🔄 (웹·FW IP 미기입 → 이번 SSOT로 보완) |
| 1.3 | 인프라 구성도 | R-ALL | 12/03–12/04 | 1.1 | `assets/infra/architecture.png` | ✅ |
| 1.4 | 문서 체계(SSOT) 구축·정합성 판정 | R-ALL | 12/04–12/05 | 1.1 | `00-ssot/` 전체, `decision-log.md` | ✅ |
| **2** | **피해 환경 구축 (룰 OFF)** | | 12/03–12/11 | | | |
| 2.1 | 테라폼 기반 구축 (VPC·SG·IAM·GW·Web·ALB·ACM·S3 로그) | R-CLD | 12/03–12/08 | 1.4 | `cloud-aws-web-dmz.md` | 🔄 |
| 2.2 | 배송 포털 배포 (Nginx·Spring·Log4j 2.14.1·auditd·Wazuh Agent) | R-CLD | 12/07–12/10 | 2.1, 2.5 | 동일 | ⏳ |
| 2.3 | `SKY-FW01` 망분리 룰·WireGuard·NTP·filterlog·Suricata 로깅 | R-ONP | 12/03–12/09 | — | `onprem-pfsense-suricata.md` | 🔄 (인터페이스 생성 완료, 탭별 any 허용 → 목적 기반 룰 전환 예정) |
| 2.4 | `SKY-DC01` AD·DNS·hMailServer·감사 정책·계정/SPN | R-ONP | 12/03–12/09 | — | `onprem-servers-dc-db-api.md` | 🔄 (OU·그룹 1차 구성 → 명부 재적용 필요, D-12) |
| 2.5 | `SKY-DB01` MySQL 스키마·시드·계정·`general_log` | R-ONP | 12/03–12/08 | — | 동일 | 🔄 (8테이블 36,773행 스크립트 확정, `general_log`·`bind-address` 확인 필요) |
| 2.6 | `SKY-API01` FastAPI·`customer_api`·auditd | R-ONP | 12/04–12/09 | 2.5 | 동일 | 🔄 (VM·라우팅 확인, 501 임시 응답, auditd 규칙 수정 대기) |
| 2.7 | `SKY-PC01` 도메인 가입·Thunderbird·WinRAR 6.22·Sysmon | R-ONP | 12/07–12/10 | 2.3, 2.4 | `onprem-workstation-sky-pc01.md` | ⏳ |
| 2.8 | 관제망 물리 연결 (A·B·C ↔ L2 스위치) | R-ONP, R-SOC | 12/04–12/08 | — | `hosts-and-network.md` §6 | 🔄 |
| 2.9 | `SKY-SIEM01` 수집 구성 (에이전트·syslog·EVE·archives·가시화 룰) | R-SOC | 12/04–12/10 | 2.8 | `onprem-wazuh-siem.md` | 🔄 |
| 2.10 | `SKY-AI01` 로컬 LLM·전처리기 골격 | R-SOC | 12/08–12/11 | 2.8 | `04-ai/ai-anomaly-timeline-module.md` | ⏳ |
| 2.11 | 로그 연동 사전 테스트·기준선 보존 (클라우드 9항목, ONP-01~08) | R-ALL | 12/10–12/11 | 2.1–2.10 | `verification-off-vs-on.md` §5 | ⏳ |
| **3** | **공격 수행 (룰 OFF)** | | 12/14–12/16 | | | |
| 3.0 | 미정 사항 O-01~O-08 확정 | R-ATK, R-ONP | ~12/10 | — | `decision-log.md` §2 | ⏳ |
| 3.1 | 1단계 Log4Shell·①-2 DB 조회 | R-ATK | 12/14 | 2.11 | `02-attack/stage1-log4shell-db.md` | ⏳ |
| 3.2 | 2단계 피싱·WinRAR | R-ATK | 12/14 | 3.1 | `stage2-phishing-winrar.md` | ⏳ |
| 3.3 | 3단계 AD 내부 이동·장악 | R-ATK | 12/15 | 3.2 | `stage3-ad-lateral.md` | ⏳ |
| 3.4 | 4단계 워터링홀·공급망 | R-ATK | 12/15 | 3.3 | `stage4-wateringhole-supply.md` | ⏳ |
| 3.5 | 5단계 유출·랜섬웨어 모사·안티포렌식 | R-ATK | 12/16 | 3.4 | `stage5-exfil-skylock.md` | ⏳ |
| 3.6 | 단계별 로그 발생 확인·OFF 화면 캡처 | R-ALL | 12/14–12/16 | 각 단계 | `assets/attack-off/` | ⏳ |
| **4** | **사고 대응 및 분석** | | 12/16–12/21 | | | |
| 4.1 | 초동대응·증거 수집 (메모리·디스크·로그·스냅샷) | R-ALL | 12/16–12/17 | 3.5 | `03-dfir/triage-and-wazuh-logs.md` | ⏳ |
| 4.2 | Wazuh 로그 상관분석·ATT&CK 매핑 | R-SOC | 12/17–12/18 | 4.1 | 동일 | ⏳ |
| 4.3 | 메모리(Vol3)·디스크(EZ Tools)·악성 파일 분석 | R-ONP | 12/17–12/18 | 4.1 | `memory-vol3-and-disk-eztools.md` | ⏳ |
| 4.4 | 웹 EC2 디스크·무결성(워터링홀) 분석 | R-CLD | 12/17–12/18 | 4.1 | `integrity-wateringhole.md` | ⏳ |
| 4.5 | AI 이상징후·IOC·타임라인 초안 → 근거 검증 | R-SOC | 12/17–12/18 | 4.2 | `04-ai/` | ⏳ |
| 4.6 | 마스터 타임라인·IOC·근본 원인 확정, 보고서 초안 | R-ALL | 12/18–12/21 | 4.2–4.5 | `master-timeline-ioc.md`, 산출물 5 | ⏳ |
| **5** | **재발방지 검증 (룰 ON)** | | 12/21–12/23 | | | |
| 5.1 | 원복 (Replace Root Volume·VM 스냅샷 복원) | R-CLD, R-ONP | 12/21 | 4.1 | `verification-off-vs-on.md` | ⏳ |
| 5.2 | 탐지/차단 룰 작성·`wazuh-logtest`·Suricata 검증 | R-SOC, R-ONP | 12/18–12/21 | 4.2 | `suricata-wazuh-rules.md` | ⏳ |
| 5.3 | 시큐어코딩·하드닝 적용 | R-CLD, R-ONP | 12/21–12/22 | 5.1 | `secure-coding-and-hardening.md` | ⏳ |
| 5.4 | 동일 공격 재수행·오탐/미탐 점검·ON 화면 캡처 | R-ALL | 12/22–12/23 | 5.2, 5.3 | `assets/verify-on/` | ⏳ |
| 5.5 | 승인 원본 복원·정상 배송 조회 확인 | R-CLD | 12/23 | 5.4 | `integrity-wateringhole.md` §5 | ⏳ |
| **6** | **ISMS 지침·매뉴얼 및 산출물** | | 12/21–12/24 | | | |
| 6.1 | 컴플라이언스 진단 (개인정보보호법·ISMS-P) | R-ALL | 12/21–12/22 | 4.6 | `pipa-ismsp-gap-diagnosis.md` | ⏳ |
| 6.2 | 침해사고 예방 및 대응 지침 (`docx`) | R-ALL | 12/21–12/23 | 6.1 | 산출물 6 | ⏳ |
| 6.3 | 유형별 대응 매뉴얼 (`docx`) | R-ALL | 12/22–12/24 | 5.4 | 산출물 7 | ⏳ |
| 6.4 | 분석 보고서·자산 대장·구성도 최종본 | R-ALL | 12/23–12/24 | 5.4 | 산출물 3·4·5 | ⏳ |
| 6.5 | 발표자료·시연 영상 | R-ALL | 12/23–12/24 | 5.4 | 산출물 1·2 | ⏳ |
| 6.6 | 발표 및 AWS 해체 | R-ALL | 12/28 | 6.5 | `safety-checklist.md` §5 | ⏳ |

## 4. 주간 보기

```mermaid
gantt
  title 하늘로지스 프로젝트 일정 2026-12
  dateFormat YYYY-MM-DD
  axisFormat %m/%d
  excludes weekends, 2026-12-25
  section 1 기획
  가상기업 · 자산 · 구성도 · WBS   :done, p1, 2026-12-02, 3d
  문서 체계 SSOT                   :done, p2, 2026-12-04, 2d
  section 2 구축 룰 OFF
  AWS 테라폼 · 포털                :active, b1, 2026-12-03, 6d
  온프레미스 FW · AD · DB · API · PC :active, b2, 2026-12-03, 6d
  관제망 · Wazuh · AI              :active, b3, 2026-12-04, 5d
  사전 테스트 · 기준선             :crit, b4, 2026-12-10, 2d
  section 3 공격
  미정 사항 확정                   :crit, a0, 2026-12-08, 3d
  1~5단계 공격                     :a1, 2026-12-14, 3d
  section 4 분석
  초동대응 · 증거 수집             :d1, 2026-12-16, 2d
  로그 · 메모리 · 디스크 · AI 분석 :d2, 2026-12-17, 2d
  타임라인 · 보고서 초안           :d3, 2026-12-18, 2d
  section 5 재발방지
  룰 작성                          :r1, 2026-12-18, 2d
  원복 · 패치 · 룰 ON 재수행       :crit, r2, 2026-12-21, 3d
  section 6 산출물
  지침 · 매뉴얼 · 보고서 · 발표    :o1, 2026-12-21, 4d
  발표 · 해체                      :milestone, o2, 2026-12-28, 0d
```

| 주차 | 기간 | 중심 작업 |
| --- | --- | --- |
| 1주차 | 12/02–12/04 | 기획 완료, 구축 착수, 문서 체계 |
| 2주차 | 12/07–12/11 | 구축·로그 연동·사전 테스트, 기준선 스냅샷 (M2) |
| 3주차 | 12/14–12/18 | 공격 수행(OFF) → 초동대응·분석 |
| 4주차 | 12/21–12/24 | 분석 마무리, 재발방지 검증(ON), 지침·매뉴얼·산출물 |
| 마감 | 12/28 | 발표·시연, 해체 |

## 5. 일정 위험

| 위험 | 영향 | 대응 |
| --- | --- | --- |
| 미정 사항(O-01~O-08) 미확정 | 3단계 공격 착수 지연 | 12/10까지 공격 담당이 확정. 미확정이면 팀 회의로 결정 (AI가 후보안을 자동 적용하지 않음) |
| WireGuard·관제망 연동 지연 | 로그 연동 사전 테스트 불가 | 2.8·2.3 우선 처리, 장애 점검표(`onprem-pfsense-suricata.md` §8) |
| 노트북 A 메모리 부족 (VM 5대) | 동시 가동 불가 | ONP-07로 측정, 필요 시 `SKY-API01`은 공격 5단계에만 기동 |
| 증거 스냅샷 전 원복 실수 | 증거 소실 | 스냅샷 `completed` + `chain_of_custody.csv` 게이트 |
| 성탄 휴일·발표 준비 겹침 | 4주차 과부하 | 산출물 초안을 분석 단계와 병행 작성 |

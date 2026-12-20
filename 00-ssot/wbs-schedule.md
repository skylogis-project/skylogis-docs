# WBS 및 수행 일정 (SSOT)

> 기간: 2026-12-02(수) ~ 2026-12-28(월), 4주·수행 20일. 12/25(금)은 휴일로 본다. 수행 절차는 `project-plan.md` §4의 6단계를 따르며, 공격 시 룰 OFF → 분석 후 룰 ON 재검증 원칙을 지킨다.
> 상태 기호: ✅ 완료 · 🔄 진행 · ⏳ 대기 · ⚠️ 지연/차단. 현황은 참조 문서로 확인된 범위만 적는다. 2026-12-14에는 R-SIEM·R-DFIR의 수집·분석 준비 현황(2.9·4.1·4.3)을 갱신했으며, 다른 항목과 목표 일정은 기존 기록을 유지한다. 기준일 2026-12-20: 최종 제출일 12/28(M6·6.x·4주차, D-59), 공격 수행 3.1~3.5(12/10 실행), 초동 수집 4.1, AI 항목(R-AI·2.10·2.11·4.5, D-57)을 갱신했다. 사고 분석은 4.6 🔄(타임라인 골격과 IOC는 비공개 `skylogis-forensic` `analysis/04-killchain-howto.md` A절로 확정, 결정 봇 경유 사용자 확정 2026-12-20. 근본 원인·세부 시각·해시는 미확인, A절과 설계가 어긋나는 5곳 확인 필요), 4.2 🔄, 4.3·4.4·4.5·4.7은 완료 전이다.

## 1. 팀 역할 (R&R)

> 팀 역할·담당자의 소유 문서는 이 절이다. 다른 문서는 역할 코드(R-xx)만 쓰고, 사람 이름은 여기서 찾는다. 역할을 바꾸면 이 절과 §3 WBS를 함께 고친다(`decision-log.md` D-30).

### 1.1 팀원

| 이름 | 비고 | 장비 |
| --- | --- | --- |
| 심수용 | 팀장 | 노트북 A (온프레미스: `SKY-FW01`·`SKY-PC01`·`SKY-DC01`·`SKY-DB01`·`SKY-API01` VM) |
| 구건호 | 일정·진행 관리 | 노트북 C (`SKY-AI01`, 로컬 LLM) + AWS 계정 |
| 최락영 | — | 노트북 B (`SKY-SIEM01`, Wazuh) |

### 1.2 역할 코드와 정·부 담당

정 = 주 담당(책임·결정·작성), 부 = 보조·교차 검토·결석 시 대행.

| 코드 | 파트 | 범위 | 정 | 부 | 주요 문서 |
| --- | --- | --- | --- | --- | --- |
| R-PM | 총괄 | 미정 사항(O-xx) 최종 결정, 멘토·강사 소통, 최종 발표 | 심수용 | — | `decision-log.md` |
| R-DOC | 문서·일정 | docs 레포 관리(SSOT·decision-log·링크·AGENTS·갤러리), WBS·마일스톤 관리 | 구건호 | — | `README.md`, `AGENTS.md`, 이 문서 |
| R-AWS | 클라우드·포털 | 테라폼, 게이트웨이 EC2·WireGuard AWS 측, 배송 포털, S3 증거 로그, 비용 | 구건호 | 심수용 | `01-infra/cloud-aws-web-dmz.md` |
| R-NET | 경계망 | pfSense 룰, Suricata, WireGuard 온프레미스 측, 관제망 L2 물리 연결, NTP 기준원 | 심수용 | 최락영 | `01-infra/onprem-pfsense-suricata.md` |
| R-WIN | Windows 표적 환경 | `SKY-DC01` AD·DNS·GPO·계정/SPN, hMailServer, `SKY-PC01` WinRAR·Thunderbird·Sysmon | 심수용 | 최락영 | `01-infra/onprem-servers-dc-db-api.md` §1, `onprem-workstation-sky-pc01.md` |
| R-DB | DB·API | `SKY-DB01` 스키마·시드·권한·`general_log`, `SKY-API01` | 최락영 | 심수용 | `01-infra/onprem-servers-dc-db-api.md` §2·§3 |
| R-SIEM | 관제 | Wazuh 에이전트·syslog·EVE·archives·가시화 룰·대시보드 | 최락영 | 심수용 | `01-infra/onprem-wazuh-siem.md` |
| R-AI | 로컬 LLM | `SKY-AI01` AI 서버(로컬 `oMLX`) 구축·운영, `archives.json` 원본 기반 창 단위 사건 카드 분석·화면(D-57) | 구건호 | 최락영 | `04-ai/` |
| R-ATK | 공격 | 5단계 공격 실행·기록·캡처, O-01~O-07 후보 확정 | 심수용 | 구건호, 최락영 | `02-attack/` |
| R-DFIR | 사고 분석 | 초동대응 지휘, 증거 대장, 상관분석, 마스터 타임라인·근본 원인 | 최락영 | 구건호 | `03-dfir/` |
| R-REM | 재발방지 | 원복·조치·룰 ON, OFF/ON 대조표 판정(전원 공동, 취합 정) | 심수용 | 전원 | `05-remediation/` |
| R-ISMS | 보고·컴플라이언스 | 개인정보보호법·ISMS-P 진단, 분석 보고서·대응 지침·유형별 매뉴얼 취합 | 심수용 | 전원 | `06-compliance/pipa-ismsp-gap-diagnosis.md` |
| R-ALL | 전원 공동 | 기획, 사전 테스트 등 | 전원 | — | — |

### 1.3 사람별 보기

| 이름 | 정 | 부 | 그 밖의 맡은 일 |
| --- | --- | --- | --- |
| 심수용 | R-PM, R-NET, R-WIN, R-ATK, R-REM(취합), R-ISMS | R-AWS, R-DB, R-SIEM | 공격 실행·기록·OFF 캡처, Suricata·pfSense 룰, 결산 파일 분석, 노트북 A 증거 수집, 산출물 2·4·5·6·7, 발표 |
| 구건호 | R-DOC, R-AWS, R-AI | R-ATK, R-DFIR | 일정·진행 관리, 로그 상관분석(공동), 웹·워터링홀 무결성 분석, AI 결과 검증, 4단계 거래처 역할, 웹 EC2·S3 증거 수집, 피드백 기록, 산출물 3 |
| 최락영 | R-DB, R-SIEM, R-DFIR | R-NET, R-WIN, R-AI, R-ATK | 로그 상관분석(공동), 메모리·디스크·피싱 압축 분석, Wazuh 룰, 증거 대장, Wazuh archives 수집, 2단계 피해자 역할, 산출물 1 |

### 1.4 활동별 담당 (세부)

| 활동 | 담당 | 비고 |
| --- | --- | --- |
| 공격 실행 (1~5단계, Kali 조작) | 심수용 | 부: 구건호, 최락영 |
| 공격 행위 UTC 기록·OFF 화면 캡처 | 심수용 | 분석 완료 전까지 분석팀에 공개하지 않는다 |
| 2단계 피해자 역할 (`SKY-PC01`에서 메일 열기·압축 실행) | 최락영 | 피싱 수신 AD 계정: `EMP-014` 강현우 (D-33) |
| 4단계 거래처 역할 (핫스팟 공인 IP로 양식 다운로드) | 구건호 | ALB 허용 IP 등록 포함 |
| 초동 증거 수집 | 자산 운영자별 | 노트북 A VM(PC·DC·DB·API·pfSense) 심수용 / Wazuh archives 최락영 / 웹 EC2 스냅샷·S3 로그 구건호 |
| 증거 대장(Chain of Custody) 기록 | 최락영 | R-DFIR |
| Wazuh 로그 상관분석·ATT&CK 매핑 | 최락영 + 구건호 | 사람 분석과 AI 분석 교차 대조 |
| 메모리(Vol3)·디스크(EZ Tools)·피싱 압축 정적 분석 | 최락영 | |
| 웹 EC2 디스크·워터링홀 무결성·피해 다운로드 산정 | 구건호 | 결산 파일 오염 분석은 심수용 |
| AI 결과 검증 (ONP-09) | 구건호 | |
| Wazuh 커스텀 룰 작성·`wazuh-logtest` | 최락영 | |
| Suricata·pfSense 룰 작성·적용 | 심수용 | |
| 시큐어코딩·하드닝 | 각 구축 파트 | 웹·AWS 구건호 / AD·PC·메일·WinRAR 심수용 / DB·API 최락영 |
| OFF/ON 대조표 취합 | 심수용 | |
| 실습 세션 안전 점검 | 항목별 | AWS 항목 구건호 / 온프레미스·모사 파일 심수용 / 에이전트·시각 최락영 / 최종 확인 심수용 (`safety-checklist.md`) |
| 피드백 원문 추가·`feedback-tracker` 갱신 | 구건호 | 부: 최락영. 멘토·강사 소통은 심수용 |
| 일정·진행 관리 (이 문서) | 구건호 | |
| 최종 발표 | 심수용 | |

### 1.5 산출물 담당

| # | 산출물 | 정 | 부 |
| --- | --- | --- | --- |
| 1 | 발표자료 (`pptx`) | 최락영 | 전원 |
| 2 | 시연 영상 | 심수용 | 최락영 |
| 3 | 자산 식별 대장 (`xlsx`) | 구건호 | 심수용 |
| 4 | 인프라 구성도 | 심수용 | 구건호 |
| 5 | 침해사고 분석 결과 보고서 | 심수용 | 전원 |
| 6 | 침해사고 예방 및 대응 지침 (`docx`) | 심수용 | 전원 |
| 7 | 유형별 대응 매뉴얼 (`docx`) | 심수용 | 전원 |

## 2. 마일스톤

| ID | 마일스톤 | 목표일 | 완료 기준 |
| --- | --- | --- | --- |
| M1 | 기획 완료 | 12/04 | 가상기업·자산 식별 대장·인프라 구성도·WBS 확정 (계획서 v2.0 합의) |
| M2 | 피해 환경 구축·로그 연동 완료 | 12/11 | 클라우드 사전 테스트 9항목 PASS + 온프레미스 ONP-01~ONP-08 PASS + 기준선 스냅샷 |
| M3 | 공격 수행 완료 (룰 OFF) | 12/16 | 5단계 각 단계 증거 발생 확인, 증거 스냅샷·체인 오브 커스터디 기록 |
| M4 | 분석 보고서 초안 | 12/21 | 침입 경로·UTC 타임라인·근본 원인·IOC, AI 초안 검증(ONP-09) |
| M5 | 재발방지 검증 완료 (룰 ON) | 12/23 | 동일 공격 재수행 OFF/ON 대조표 완성, 정상 업무 회귀 PASS, 승인 원본 복원(ONP-11) |
| M6 | 산출물 7종 완료 (최종 제출) | 12/28 | `06-compliance/deliverables-checklist.md` 전 항목 완료 |
| M7 | 발표·시연 및 해체 | 12/28 | 발표 + AWS 해체 체크리스트 완료 |

## 3. 상세 WBS

| WBS | 작업 | 파트 | 정 | 부 | 기간 | 선행 | 산출물 / 문서 | 현황 (12/05) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **1** | **기획** | | | | 12/02–12/04 | | | |
| 1.1 | 가상기업·시나리오 확정 | R-ALL | 전원 | — | 12/02–12/03 | — | `company-profile.md` | ✅ |
| 1.2 | 자산 식별 대장 초안 | 산출물 3 | 구건호 | 심수용 | 12/03–12/04 | 1.1 | 산출물 3 (`xlsx`) | ✅ (초안 완료 12/07: `deliverables/03-asset-inventory/skylogis-asset-inventory.xlsx`, 전 자산 12종·CIA 자동 등급·물류 영향 근거 반영. 최종본은 6.5) |
| 1.3 | 인프라 구성도 | 산출물 4 | 심수용 | 구건호 | 12/03–12/04 | 1.1 | `assets/infra/architecture.png` | ✅ (v2.0) |
| 1.4 | 문서 체계(SSOT) 구축·정합성 판정 | R-DOC | 구건호 | — | 12/04–12/05 | 1.1 | `00-ssot/` 전체, `decision-log.md` | ✅ |
| **2** | **피해 환경 구축 (룰 OFF)** | | | | 12/03–12/11 | | | |
| 2.1 | 테라폼 기반 구축 (VPC·SG·IAM·GW·Web·ALB·ACM·S3 로그) | R-AWS | 구건호 | 심수용 | 12/03–12/08 | 1.4 | `cloud-aws-web-dmz.md` | ✅ (C2 EC2 `enable_c2=true` apply 완료 12/07 — EIP `43.201.74.223`, Kali SSH 22 `112.218.95.58/32`, 콜백 1389·4444·8888 web SG, GatewayPorts yes. WireGuard 양방향 ping 정상. C-1~C-9 전체 PASS 12/07) |
| 2.2 | 배송 포털 배포 (Nginx·Spring·Log4j 2.14.1·auditd·Wazuh Agent) | R-AWS | 구건호 | 심수용 | 12/07–12/10 | 2.1, 2.5 | 동일 | ✅ (배포 완료 12/07 02:37 UTC, C-1~C-9 전체 PASS 12/07 12:08 KST, `skylogis-web-baseline-v1` 스냅샷 `snap-04e8444e4be25284b` completed + S3 `baseline/SHA256SUMS` 업로드 완료 12/07) |
| 2.3 | `SKY-FW01` 망분리 룰·WireGuard·NTP·filterlog·Suricata 로깅 | R-NET | 심수용 | 최락영 | 12/03–12/09 | — | `onprem-pfsense-suricata.md` | ✅ (Alias·WORK W1~W6·DC S1~S4·SIEM M1~M3·OPT_WG G1~G5·Suricata IDS(WORK+DC)·WireGuard 터널(핸드셰이크 정상·GW_AWS·Static Route·Outbound NAT) 완료) |
| 2.4 | `SKY-DC01` AD·DNS·hMailServer·감사 정책·계정/SPN | R-WIN | 심수용 | 최락영 | 12/03–12/09 | — | `onprem-servers-dc-db-api.md` §1 | ✅ (AD·DNS·GPO(감사정책+Defender OFF)·hMailServer(도메인+계정)·SPN 3개·Finance SMB 공유·Sysmon·Wazuh Agent 완료) |
| 2.5 | `SKY-DB01` MySQL 스키마·시드·계정·`general_log` | R-DB | 최락영 | 심수용 | 12/03–12/08 | — | 동일 §2 | ✅ (8테이블 36,773행 시드 완료, DB 계정 3개 생성, ufw 적용, `general_log=ON` 확인) |
| 2.6 | `SKY-API01` FastAPI·`customer_api`·auditd | R-DB | 최락영 | 심수용 | 12/04–12/09 | 2.5 | 동일 §3 | ✅ (FastAPI 서비스 Running, curl 정상 응답, auditd·ufw 적용) |
| 2.7 | `SKY-PC01` 도메인 가입·Thunderbird·WinRAR 6.22·Sysmon | R-WIN | 심수용 | 최락영 | 12/07–12/10 | 2.3, 2.4 | `onprem-workstation-sky-pc01.md` | ✅ (도메인가입·IP변경·WinRAR 6.22·Sysmon·GPO감사정책·Defender OFF·Wazuh Agent·Thunderbird·더미결산파일25개 완료. 브라우저 히스토리 보류) |
| 2.8 | 관제망 물리 연결 (A·B·C ↔ L2 스위치) | R-NET | 심수용 | 최락영 | 12/04–12/08 | — | `hosts-and-network.md` §6 | ✅ (A↔Wazuh ping, B→Wazuh·AI ping, C→Wazuh SSH(alertfetch) 모두 확인, 12/07) |
| 2.9 | `SKY-SIEM01` 수집 구성 (에이전트·syslog·EVE·archives·가시화 룰) | R-SIEM | 최락영 | 심수용 | 12/04–12/10 | 2.8 | `onprem-wazuh-siem.md` | 🔄 (12/14 정리: DB general.log 중앙 수신, 웹 가시화 룰 100090·100091 logtest 매칭, audit-keys 7개 추가. 전 호스트 수집·운영 룰 검증 완료 판정은 별도. [수행 기록](../03-dfir/triage-and-wazuh-logs.md#23-본-수집-및-분석-준비-진행상황-2026-12-14)) |
| 2.10 | `SKY-AI01` AI 서버 구축 (D-57: 로컬 `oMLX`, 이전 노트북 노드 대체) | R-AI | 구건호 | 최락영 | 12/03–12/09 | 2.8 | `04-ai/ai-server-live-analysis.md` (이전 노트북 노드: `local-llm-setup-guide.md`, `local-llm-build-log.md`) | 🔄 (D-57로 `SKY-AI01`은 메모리 32GB 서버의 로컬 `oMLX`(모델 Qwen4)로 대체, 호스트명·`10.20.40.20` 유지. 실시간 분석 가동 `2026-12-17T05:05:03Z`~. 호스트 방화벽 미설정, 구축용 임시 접속 경로 제거 대기 — `ai-server-live-analysis.md` §9 #1·#2. 노트북 C Ollama 노드 구축은 이전 구조 기록) |
| 2.11 | AI 분석 파이프라인·화면 (D-57: 창 단위 사건 카드. 이전 계획은 Streamlit 대시보드, 패키지 2) | R-AI | 구건호 | 최락영 | 12/08–12/16 | 2.10 | `04-ai/ai-server-live-analysis.md`, `ai-anomaly-timeline-module.md` | ✅ (D-57 현행 구조 기준, 결정 봇 경유 사용자 확정 2026-12-20). 현행 AI 서버는 Wazuh `archives.json` 원본 → 도착 1분 창 → 사건 카드 → 한국어 번역·요약, 화면 `:8185`·현황판 `:8180` 가동 `2026-12-17T05:05:03Z`~(`ai-server-live-analysis.md` §3·§6). 이전 AI-1~3 단계 분석과 Streamlit 대시보드는 폐기, D-57로 대체. Streamlit 대시보드는 만들지 않음. 현행 화면은 `:8185` 사건 카드와 `:8180` 현황판 |
| 2.12 | 로그 연동 사전 테스트·기준선 보존 (클라우드 9항목, ONP-01~08) | R-ALL | 전원 | — | 12/10–12/11 | 2.1–2.10 | `verification-off-vs-on.md` §5 | ⏳ |
| **3** | **공격 수행 (룰 OFF)** | | | | 12/14–12/16 | | | |
| 3.0 | 미정 사항 O-01~O-11 확정 | R-ATK / R-PM | 심수용 | 구건호, 최락영 | ~12/10 | — | `decision-log.md` §2 | ✅ (O-01~O-10 종결 D-30~D-40, O-11 종결 D-44, 12/07) |
| 3.1 | 1단계 Log4Shell·①-2 DB 조회 | R-ATK | 심수용 | 구건호, 최락영 | 12/14 | 2.12 | `02-attack/stage1-log4shell-db.md` | ✅ (2026-12-10 실행(전체 구간 `2026-12-10T09:02Z`~`09:50Z`, KST 18:02~18:50. ALB 기록 `2026-12-10T09:04:31Z`, KST 18:04:31). 증거는 로컬 증거 보관소에 있다. 단계별 시각·흔적 표는 `killchain-overview.md` §5) |
| 3.2 | 2단계 피싱·WinRAR (피해자 역할 최락영) | R-ATK | 심수용 | 구건호, 최락영 | 12/14 | 3.1 | `stage2-phishing-winrar.md` | ✅ (2026-12-10 실행(전체 구간 `2026-12-10T09:02Z`~`09:50Z`, KST 18:02~18:50. ALB 기록 `2026-12-10T09:04:31Z`, KST 18:04:31). 증거는 로컬 증거 보관소에 있다. 단계별 시각·흔적 표는 `killchain-overview.md` §5) |
| 3.3 | 3단계 AD 내부 이동·장악 | R-ATK | 심수용 | 구건호, 최락영 | 12/15 | 3.2 | `stage3-ad-lateral.md` | ✅ (2026-12-10 실행(전체 구간 `2026-12-10T09:02Z`~`09:50Z`, KST 18:02~18:50. ALB 기록 `2026-12-10T09:04:31Z`, KST 18:04:31). 증거는 로컬 증거 보관소에 있다. 단계별 시각·흔적 표는 `killchain-overview.md` §5) |
| 3.4 | 4단계 워터링홀·공급망 (거래처 역할 구건호) | R-ATK | 심수용 | 구건호, 최락영 | 12/15 | 3.3 | `stage4-wateringhole-supply.md` | ✅ (2026-12-10 실행(전체 구간 `2026-12-10T09:02Z`~`09:50Z`, KST 18:02~18:50. ALB 기록 `2026-12-10T09:04:31Z`, KST 18:04:31). 증거는 로컬 증거 보관소에 있다. 단계별 시각·흔적 표는 `killchain-overview.md` §5) |
| 3.5 | 5단계 유출·랜섬웨어 모사·안티포렌식 | R-ATK | 심수용 | 구건호, 최락영 | 12/16 | 3.4 | `stage5-exfil-skylock.md` | ✅ (2026-12-10 실행(전체 구간 `2026-12-10T09:02Z`~`09:50Z`, KST 18:02~18:50. ALB 기록 `2026-12-10T09:04:31Z`, KST 18:04:31). 증거는 로컬 증거 보관소에 있다. 단계별 시각·흔적 표는 `killchain-overview.md` §5) |
| 3.6 | 공격 행위 UTC 기록·OFF 화면 캡처·로그 발생 확인 | R-ATK | 심수용 | 최락영 (Wazuh 수신 확인) | 12/14–12/16 | 각 단계 | `killchain-overview.md` §5, `assets/attack-off/` | ⏳ |
| **4** | **사고 대응 및 분석** | | | | 12/16–12/21 | | | |
| 4.1 | 초동대응·증거 수집 (자산 운영자별), 증거 대장 | R-DFIR | 최락영 | 심수용, 구건호 | 12/16–12/17 | 3.5 | [`03-dfir/triage-and-wazuh-logs.md`](../03-dfir/triage-and-wazuh-logs.md) | ✅ (12/11–12/14 초동·추가 수집, 12/15 해시 대조. 수집 실행·산출물·보존 유의사항은 §2.3. 증거 대장은 레포의 `triage-and-wazuh-logs.md` §3 표가 빈 양식이라 마감 여부 확인 필요. 수집·분석 절차 문서는 §2.4(비공개 `skylogis-forensic`)) |
| 4.2 | Wazuh 로그 상관분석·ATT&CK 매핑 | R-DFIR | 최락영 | 구건호 (공동) | 12/17–12/18 | 4.1 | 동일 | 🔄 (킬체인 확정에 쓰인 상관 결과는 [forensic `04-killchain-howto.md` A절](https://github.com/skylogis-project/skylogis-forensic/blob/824706824849ee53e89225f130279709e6cb89ec/analysis/04-killchain-howto.md#a-확정-킬체인-분석-결과)(비공개, 커밋 `8247068`). 상관분석 결과 문서는 미작성. 2026-12-20 사용자 확정) |
| 4.3 | 메모리(Vol3)·디스크(EZ Tools)·피싱 압축 분석 | R-DFIR | 최락영 | — | 12/17–12/18 | 4.1 | `memory-vol3-and-disk-eztools.md` | ⏳ (입력 자료 확보: Windows raw·Linux LiME 메모리, EVTX·NTFS·레지스트리·사용자 파일 및 별도 디스크 사본. 분석 결과는 로컬 증거 보관소에 있고 분석 완료 판정 전. 분석 절차·명령어는 `03-dfir/triage-and-wazuh-logs.md` §2.4(비공개 `skylogis-forensic`), 2026-12-20 확인) |
| 4.4 | 웹 EC2 디스크·워터링홀 무결성 / 결산 파일 오염 | R-DFIR | 구건호 | 심수용 (결산 파일) | 12/17–12/18 | 4.1 | `integrity-wateringhole.md` | ⏳ |
| 4.5 | AI 서버 사건 카드 근거 검증(ONP-09) | R-AI | 구건호 | 최락영 | 12/17–12/18 | 4.2 | `04-ai/ai-server-live-analysis.md` | ⏳ (현행 AI 출력은 사건 카드뿐이며 AI-1~3 초안은 현행 구조에 없음(D-57). 사건 카드를 원본 증거로 확인하는 검증(ONP-09) 기록은 아직 없음) |
| 4.6 | 마스터 타임라인·IOC·근본 원인 확정 | R-DFIR | 최락영 | 구건호 | 12/18–12/21 | 4.2–4.5 | `master-timeline-ioc.md` | 🔄 (타임라인 골격과 IOC는 forensic A절로 확정, 근본 원인과 세부 시각과 해시는 미확인, A절과 설계가 어긋나는 5곳 확인 필요. 근거: [forensic `04-killchain-howto.md` A절](https://github.com/skylogis-project/skylogis-forensic/blob/824706824849ee53e89225f130279709e6cb89ec/analysis/04-killchain-howto.md#a-확정-킬체인-분석-결과)(비공개, 커밋 `8247068`, 2026-12-12), 결정 봇 경유 사용자 확정 2026-12-20. 타임라인·IOC를 [`master-timeline-ioc.md`](../03-dfir/master-timeline-ioc.md) §3·§4에 반영. 근거 증거 ID·해시·근본 원인 확정은 A절에 없어 미확인) |
| 4.7 | 분석 보고서 초안 | R-ISMS | 심수용 | 전원 | 12/18–12/21 | 4.6 | 산출물 5 | ⏳ (보고서 목차·증거 매핑(절차 문서)은 비공개 [`skylogis-forensic` `docs/04-report-outline.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/04-report-outline.md), 2026-12-20 확인) |
| **5** | **재발방지 검증 (룰 ON)** | | | | 12/21–12/23 | | | |
| 5.1 | 원복 (웹 Replace Root Volume / 노트북 A VM 스냅샷 복원) | R-REM | 심수용 | 구건호 | 12/21 | 4.1 | `verification-off-vs-on.md` | ⏳ |
| 5.2 | Wazuh 탐지 룰 작성·`wazuh-logtest` | R-REM | 최락영 | — | 12/18–12/21 | 4.2 | `suricata-wazuh-rules.md` | ⏳ |
| 5.3 | Suricata·pfSense 룰 작성·적용 | R-REM | 심수용 | — | 12/18–12/21 | 4.2 | 동일 | ⏳ |
| 5.4 | 시큐어코딩·하드닝 적용 (각 구축 파트) | R-REM | 구건호·심수용·최락영 | — | 12/21–12/22 | 5.1 | `secure-coding-and-hardening.md` | ⏳ |
| 5.5 | 동일 공격 재수행·오탐/미탐 점검·ON 캡처·대조표 취합 | R-REM | 심수용 | 전원 | 12/22–12/23 | 5.2–5.4 | `verification-off-vs-on.md`, `assets/verify-on/` | ⏳ |
| 5.6 | 승인 원본 복원·정상 배송 조회 확인 | R-AWS | 구건호 | 심수용 | 12/23 | 5.5 | `integrity-wateringhole.md` §6 | ⏳ |
| **6** | **ISMS 지침·매뉴얼 및 산출물** | | | | 12/21–12/28 | | | |
| 6.1 | 컴플라이언스 진단 (개인정보보호법·ISMS-P) | R-ISMS | 심수용 | 전원 | 12/21–12/22 | 4.6 | `pipa-ismsp-gap-diagnosis.md` | ⏳ |
| 6.2 | 침해사고 예방 및 대응 지침 (`docx`) | 산출물 6 | 심수용 | 전원 | 12/21–12/23 | 6.1 | 산출물 6 | ⏳ |
| 6.3 | 유형별 대응 매뉴얼 (`docx`) | 산출물 7 | 심수용 | 전원 | 12/22–12/28 | 5.5 | 산출물 7 | ⏳ |
| 6.4 | 분석 보고서 최종본 | 산출물 5 | 심수용 | 전원 | 12/23–12/28 | 5.5 | 산출물 5 | ⏳ |
| 6.5 | 자산 식별 대장 최종본 | 산출물 3 | 구건호 | 심수용 | 12/23–12/28 | 5.5 | 산출물 3 | ⏳ |
| 6.6 | 인프라 구성도 최종본 | 산출물 4 | 심수용 | 구건호 | 12/23–12/28 | 5.5 | 산출물 4 | ⏳ |
| 6.7 | 발표자료 | 산출물 1 | 최락영 | 전원 | 12/23–12/28 | 5.5 | 산출물 1 | ⏳ |
| 6.8 | 시연 영상 | 산출물 2 | 심수용 | 최락영 | 12/23–12/28 | 5.5 | 산출물 2 | ⏳ |
| 6.9 | 최종 발표 | R-PM | 심수용 | — | 12/28 | 6.7 | — | ⏳ |
| 6.10 | AWS 해체 | R-AWS | 구건호 | 심수용 | 12/28 | 6.9 | `safety-checklist.md` §5 | ⏳ |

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
  관제망 · Wazuh                   :active, b3, 2026-12-04, 5d
  AI 노드 구축                     :active, b5, 2026-12-03, 5d
  AI 파이프라인 · 대시보드         :b6, 2026-12-08, 7d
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
  지침 · 매뉴얼 · 보고서 · 발표    :o1, 2026-12-21, 5d
  최종 제출 · 발표 · 해체         :milestone, o2, 2026-12-28, 0d
```

| 주차 | 기간 | 중심 작업 |
| --- | --- | --- |
| 1주차 | 12/02–12/04 | 기획 완료, 구축 착수, 문서 체계 |
| 2주차 | 12/07–12/11 | 구축·로그 연동·사전 테스트, 기준선 스냅샷 (M2) |
| 3주차 | 12/14–12/18 | 공격 수행(OFF) → 초동대응·분석 |
| 4주차 | 12/21–12/28 | 분석 마무리, 재발방지 검증(ON), 지침·매뉴얼·산출물 |
| 마감 | 12/28 | 산출물 최종 제출, 발표·시연, 해체 |

## 5. 일정 위험

| 위험 | 영향 | 대응 |
| --- | --- | --- |
| 미정 사항(O-01~O-08) 미확정 | 3단계 공격 착수 지연 | 12/10까지 R-ATK(심수용)가 후보를 정리하고 R-PM(심수용)이 확정. AI가 후보안을 자동 적용하지 않음 |
| WireGuard·관제망 연동 지연 | 로그 연동 사전 테스트 불가 | 2.8·2.3 우선 처리, 장애 점검표(`onprem-pfsense-suricata.md` §8) |
| 노트북 A 메모리 부족 (VM 5대) | 동시 가동 불가 | ONP-07로 측정, 필요 시 `SKY-API01`은 공격 5단계에만 기동 |
| 증거 스냅샷 전 원복 실수 | 증거 소실 | 스냅샷 `completed` + `chain_of_custody.csv` 게이트 |
| 성탄 휴일·발표 준비 겹침 | 4주차 과부하 | 산출물 초안을 분석 단계와 병행 작성 |

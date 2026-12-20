# 5단계 킬체인 개요

> **담당:** R-ATK · **코드:** [`skylogis-killchain`](https://github.com/skylogis-project/skylogis-killchain) · **근거:** `../00-ssot/project-plan.md` §3 · **상태:** 설계 확정, 미정사항 전부 종결. 1~5단계 2026-12-10 실행(WBS 3.1~3.5 ✅, 기록·캡처 3.6 ⏳, §5.1). §5.1에 포렌식 확정 킬체인 서사·단계별 시각 반영 (기준일 2026-12-20)
> 실제 악성코드 대신 에뮬레이션(Atomic Red Team 등)과 무해한 모사 파일로 재현한다. 공격은 **룰 OFF** 상태에서 수행하고, 분석 후 **룰 ON**에서 같은 공격을 다시 수행해 검증한다(`05-remediation/verification-off-vs-on.md`).

## 1. 전체 흐름

> 표기: ①②③은 단계 번호가 아니라 **침투 경로** 표시다(① 웹 → DB, ② 피싱 → 업무 PC, ③ 내부 이동). 예를 들어 5단계의 "(③)"은 내부 경로로 수행한다는 뜻이며 오기가 아니다.

```mermaid
flowchart TB
  K["Kali (교육장 Wi-Fi)"] -->|"① Log4Shell<br/>HTTPS 443 → ALB"| W["skylogis-web-ec2<br/>10.30.20.10"]
  K -.->|"SSH 리버스 터널<br/>1389·8888·4444"| C2["skylogis-c2-ec2<br/>10.30.10.20 (D-32)"]
  W -->|"JNDI 콜백<br/>VPC 로컬"| C2
  W -->|"application.properties<br/>webapp_user 평문"| W
  W -->|"①-2 WireGuard → SKY-FW01<br/>3306 employees 조회"| DB["SKY-DB01"]
  DB -.->|"직원 이메일·부서"| K
  K -->|"② lee.jh 사칭 결산 피싱<br/>웹 EC2 swaks → hMail D-36"| PC["SKY-PC01 (경영지원팀)<br/>WinRAR 6.22 CVE-2023-38831"]
  PC -->|"리버스셸 (C2)"| K
  PC -->|"③ SharpHound · Kerberoasting<br/>Mimikatz · PtH"| DC["SKY-DC01<br/>Domain Admin 장악"]
  W -->|"4 포털 양식 교체 (워터링홀)"| W
  DC -->|"4 모기업 결산 파일 오염"| FIN["\\\\SKY-FS01\\Finance<br/>D-54"]
  DC -->|"5 svc_backup 예약작업<br/>backup_admin 평문 D-39"| DB
  DB -->|"shipment_recipients 덤프·유출"| K
  DC -->|"5 .SKYLOCK · wevtutil cl · 타임스톰핑"| PC
```

## 2. 단계별 요약

ATT&CK 전술 순서로 본 흐름이다.

```mermaid
flowchart LR
  IA["초기 접근<br/>T1190 · T1566.001"] --> EX["실행<br/>T1059 · T1203 · T1204.002"]
  EX --> CA["자격증명 접근<br/>T1552.001 · T1558.003 · T1003.001"]
  CA --> DI["탐색<br/>T1087.002 · T1069.002"]
  DI --> LM["횡적 이동<br/>T1550.002 · T1021.002"]
  LM --> SP["확산<br/>T1189 · T1080 · T1565.001"]
  LM --> CO["수집<br/>T1005 · T1560.001"]
  CO --> EF["유출<br/>T1048 · T1041"]
  EF --> IM["영향 · 방어 회피<br/>T1486 · T1070.001 · T1070.006"]
```

| 단계 | 계획 표기 | 공격 행위 | ATT&CK | 출발 → 목표 | 주요 증거 | 문서 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 웹 침투·내부 정보 수집 (①·①-2) | Log4Shell → 셸 → 설정파일 평문 DB 계정 → VPN 너머 DB에서 직원 이메일·부서 수집 | T1190, T1059.004, T1552.001, T1078, T1213, T1589.002 | Kali → 웹 EC2 → `SKY-DB01` | Nginx·app.log JNDI, auditd `web_app_exec`·`skylogis_cred_access`, `r53-query`, Suricata `DC` 3306, MySQL `general.log` | `stage1-log4shell-db.md` |
| 2 | 표적 피싱·거점 확보 (②) | `lee.jh@skylogis.co` 사칭 결산 피싱 → WinRAR 확장자 스푸핑 실행 → 리버스셸·자격증명 | T1566.001, T1204.002, T1203, T1036.007, T1059.001/.003, T1071.001 | Kali → `SKY-PC01` | hMailServer 로그, MOTW, Sysmon 1(WinRAR→cmd/PS)·3·11, 4104, Prefetch, Suricata `WORK` C2 | `stage2-phishing-winrar.md` |
| 3 | 내부 이동·AD 장악 (③) | SharpHound 정찰 → Kerberoasting(`EMP-011`, `svc_backup`) → Mimikatz LSASS → PtH → DC | T1087.002, T1069.002, T1558.003, T1003.001, T1550.002, T1021.002, T1078.002 | `SKY-PC01` → `SKY-DC01` | 4662, 4769(`0x17`), Sysmon 10, 4624 Type 3·4776, Suricata Kerberos·SMB | `stage3-ad-lateral.md` |
| 4 | 워터링홀·공급망 | 포털 다운로드 파일 교체 → 거래처 2차 감염 / 모기업 제출 결산 파일 오염 | T1189, T1080, T1565.001 | 웹 EC2, 결산 파일 위치 | Wazuh FIM whodata, auditd, Nginx `/downloads/` 로그·ALB 로그, 해시 불일치 | `stage4-wateringhole-supply.md` |
| 5 | 유출·영향 (③) | `shipment_recipients` 덤프·유출 + `.SKYLOCK` 확장자 변경 + `wevtutil cl` + `$MFT` 타임스톰핑 | T1005, T1560.001, T1048, T1041, T1486(모사), T1070.001, T1070.006 | DC → `SKY-DB01` → 외부 | `general.log` 대량 SELECT, Suricata·filterlog 대용량 전송, Sysmon 11, 1102, SI↔FN 불일치 | `stage5-exfil-skylock.md` |

## 3. 단계 간 의존 관계

```mermaid
flowchart LR
  S1["1단계"] -->|"직원 이메일 · 부서"| S2["2단계"]
  S1 -->|"웹 셸 skylogis"| S4["4단계"]
  S2 -->|"도메인 사용자 세션 · 리버스셸"| S3["3단계"]
  S3 -->|"Domain Admin"| S4
  S3 -->|"Domain Admin"| S5["5단계"]
```

| 다음 단계가 쓰는 것 | 만드는 단계 |
| --- | --- |
| 직원 이메일·부서 (`employees`) → 피싱 수신자·사칭 대상 선정 | 1 |
| 웹 EC2 셸 (`skylogis` 계정) → 4단계 다운로드 파일 교체 | 1 |
| 도메인 사용자 세션·리버스셸 → 3단계 정찰 | 2 |
| Domain Admin 권한 → 결산 파일 접근, 5단계 DB 접근·로그 삭제 | 3 |

## 4. 미정 사항 — 전부 종결 (`00-ssot/decision-log.md` §2)

| ID | 내용 | 확정 기한 |
| --- | --- | --- |
| ~~O-01~~ | ~~피싱 메일 전달 경로~~ → **D-36** 웹 EC2 경유 `swaks` + `OPT_WG` G3-1 확정 | 종결 |
| ~~O-02~~ | ~~5단계 고객정보 덤프 경로~~ → **D-39** `svc_backup` 예약작업 평문 `backup_admin` → `SKY-DB01:3306` 직접 덤프 확정 | 종결 |
| ~~O-03~~ | ~~피싱 수신 직원~~ → **D-33** `EMP-014` 강현우 확정 | 종결 |
| ~~O-04~~ | ~~LSASS 덤프용 로컬 관리자 확보 경로~~ → **D-35** `GG_ITOps` → 로컬 Administrators (크랙한 `EMP-011`) 확정 | 종결 |
| ~~O-05~~ | ~~모기업 결산 파일 위치~~ → **D-38** `\\SKY-DC01\Finance` SMB 공유 확정 | 종결 |
| ~~O-06~~ | ~~1단계 콜백 수신 경로~~ → **D-32** C2 EC2 + SSH 리버스 터널 확정 | 종결 |
| ~~O-07~~ | ~~유출 채널~~ → **D-40** `SKY-DC01`에서 `curl` HTTP 전송 → Kali 수신 서버 확정 | 종결 |
| ~~O-08~~ | ~~Defender 처리 방식~~ → **D-34** GPO `DisableRealtimeMonitoring` 확정 | 종결 |
| ~~O-09~~ | ~~로컬 관리자 확보 경로~~ → **D-35** `GG_ITOps` → 로컬 Administrators (크랙한 `EMP-011`) 확정 | 종결 |
| ~~O-10~~ | ~~모기업 결산 파일 형식·공유 경로~~ → **D-38** 과 동일(중복 등록 → 종결) | 종결 |
| ~~O-11~~ | ~~AI 수집 계정~~ → **D-44** 전용 읽기 계정 `alertfetch` 확정 | 종결 |

## 5. 공격 수행 기록 규칙

- 기록과 OFF 화면 캡처는 공격 실행자(R-ATK 정)가 한다. 담당자는 `../00-ssot/wbs-schedule.md` §1.4.
- 각 행위의 **시작·종료 UTC**, 출발/도착 IP, 사용 계정, 명령(민감값 마스킹)을 [`skylogis-killchain/`](https://github.com/skylogis-project/skylogis-killchain) 실행 로그와 아래 표에 남긴다. 분석팀은 이 기록을 정답지로 쓰지 않고, 분석이 끝난 뒤 대조용으로만 연다.
- 캡처는 `assets/attack-off/stage<N>-<순번>-<내용>.png`로 저장한다 (예: `stage1-03-employees-query.png`).
- 공격 전 `00-ssot/safety-checklist.md` §2를 완료한다.

| 단계 | 행위 ID | 시작 UTC | 종료 UTC | 출발 → 도착 | 계정 | 결과 | 캡처 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | A1-01 | | | | | | |
| … | | | | | | | |

### 5.1 2026-12-10 실행 기록 (룰 OFF)

1~5단계를 2026-12-10에 실행했다(WBS 3.1~3.5 ✅). 전체 실행 구간은 `2026-12-10T09:02Z`~`2026-12-10T09:50Z`(KST 18:02~18:50)이고, ALB 기록 시각은 `2026-12-10T09:04:31Z`(KST 18:04:31)다. 증거는 로컬 증거 보관소에 있다. 실행 측의 단계별 시작·종료 기록은 이 레포에 없다. 아래 표의 단계별 시각은 분석 결과인 비공개 레포 `skylogis-forensic`의 [`analysis/04-killchain-howto.md`](https://github.com/skylogis-project/skylogis-forensic/blob/824706824849ee53e89225f130279709e6cb89ec/analysis/04-killchain-howto.md#a-확정-킬체인-분석-결과) A절(커밋 [`8247068`](https://github.com/skylogis-project/skylogis-forensic/commit/824706824849ee53e89225f130279709e6cb89ec), 2026-12-12)의 타임라인([`master-timeline-ioc.md` §3.1](../03-dfir/master-timeline-ioc.md#31-확정-타임라인-포렌식-a절))에 있는 것만 적었고, A절에 없는 값은 "미확인"이다. 행위별 UTC와 캡처는 위 표에 채운다(WBS 3.6 ⏳).

> **킬체인 서사 (분석 결과, 출처: 비공개 레포 `skylogis-forensic`의 [`analysis/04-killchain-howto.md`](https://github.com/skylogis-project/skylogis-forensic/blob/824706824849ee53e89225f130279709e6cb89ec/analysis/04-killchain-howto.md#a-확정-킬체인-분석-결과) A절(커밋 [`8247068`](https://github.com/skylogis-project/skylogis-forensic/commit/824706824849ee53e89225f130279709e6cb89ec), 2026-12-12), 원문 그대로)**
>
> 웹 공격자(112.218.95.58)가 ALB를 통해 **Log4Shell(web-ec2 10.30.20.10)** 로 초기 발판을 얻고 Kali(10.30.10.20)로 콜백을 받는다. 병행해 **피싱(CVE-2023-38831)** 으로 업무PC(EMP-014)에 **Meterpreter+Mimikatz**를 심어 내부 거점을 확보한다. 그 거점에서 **Kerberoasting**으로 서비스 계정 **`svc_backup`(Domain Admin)** 의 RC4 티켓을 받아 오프라인 크랙하고, 이 계정으로 **파일서버(FS01)의 Finance 공유를 장악**한 뒤 **12-10 18:48 SKYLOCK 랜섬웨어**로 결산·급여·재무 문서를 일괄 암호화하고 3.5 BTC를 요구한다. `svc_backup`이 **3→4→5단계를 잇는 피벗**이다.

> **확인 필요:** A절 시각 중 1단계 `00:29Z`~`02:30Z`, 2단계 `02:46Z`·`08:47:27Z`, 5단계 `18:48Z`(A절 UTC 표기)는 위 실행 구간 `09:02Z`~`09:50Z` 밖이다. A절의 4·5단계 대상(`SKY-FS01` `Finance` 공유 장악·암호화)은 이 문서 §1·§2 설계(결산 파일 오염, `SKY-PC01` `.SKYLOCK`)와 다르다. 차이 목록은 [`master-timeline-ioc.md` §3.1](../03-dfir/master-timeline-ioc.md#31-확정-타임라인-포렌식-a절).

| 단계 | 문서 | 실행일 | 단계별 시각 UTC (포렌식 A절) | 남는 흔적 (각 단계 문서의 설계 기준, 실제 관측 여부는 분석에서 확인) | WBS |
| --- | --- | --- | --- | --- | --- |
| 1 | [`stage1-log4shell-db.md`](stage1-log4shell-db.md#4-남는-증거) | 2026-12-10 | 웹 공격 `2026-12-10T00:29Z`~`2026-12-10T02:30Z` (ALB access). Log4Shell 시각은 "웹 공격 중"으로만 적혀 미확인 | 웹 EC2 Nginx JSON·`app.log`·auditd, ALB·VPC Flow·Route 53(S3), Suricata `DC` EVE, `SKY-DB01` `general.log` | 3.1 ✅ |
| 2 | [`stage2-phishing-winrar.md`](stage2-phishing-winrar.md#5-남는-증거) | 2026-12-10 | `WinRAR.exe` 피싱 ZIP 오픈 `2026-12-10T08:47:27Z`, `10.30.10.20`발 PC01 로그온 `02:46Z`·`09:16Z`·`09:49Z`. 시작·종료 미확인 | `SKY-DC01` hMailServer 로그, `SKY-PC01` 메일 원문·MOTW·Sysmon 1/3/11/15/22·4104/4688·Prefetch·Amcache·`$MFT`·메모리, Suricata `WORK` EVE·`filterlog` | 3.2 ✅ |
| 3 | [`stage3-ad-lateral.md`](stage3-ad-lateral.md#4-남는-증거) | 2026-12-10 | Kerberoasting 4769 `2026-12-10T09:27:35Z`. 시작·종료 미확인 | `SKY-DC01` Security 4662·4769·4624 Type 3·4776·4672, `SKY-PC01` Sysmon 1/10/11·Prefetch·Amcache·메모리, Suricata `WORK` | 3.3 ✅ |
| 4 | [`stage4-wateringhole-supply.md`](stage4-wateringhole-supply.md#5-남는-증거) | 2026-12-10 | 미확인 (A절 4단계 `svc_backup` FS01 `Finance` 공유 장악은 "오프라인 크랙 후"로만 적힘) | 웹 EC2 FIM·auditd·파일시스템·Nginx JSON, ALB(S3), 결산 파일 위치 4663·Sysmon 11·해시, DB `portal_downloads.sha256` | 3.4 ✅ |
| 5 | [`stage5-exfil-skylock.md`](stage5-exfil-skylock.md#4-남는-증거) | 2026-12-10 | SKYLOCK 암호화 `2026-12-10T18:48Z`. 시작·종료 미확인 | `SKY-DB01` `general.log`, 출발 호스트 셸 기록·auditd·Sysmon, Suricata EVE·`filterlog`, `SKY-PC01` Sysmon 11(`.SKYLOCK`)·`$MFT`, Security 1102·System 104, 웹 EC2 auditd, Wazuh `archives.json` | 3.5 ✅ |

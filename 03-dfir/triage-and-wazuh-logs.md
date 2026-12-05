# 초동대응 · 증거 수집 · Wazuh 로그 상관분석

> **담당:** R-DFIR (증거 수집은 자산 운영자별, 로그 상관분석은 R-DFIR 정·부 공동 — `wbs-schedule.md` §1.4) · **코드:** `dfir/triage/` (`collect-evidence.ps1`, `evidence-hashes.sha256`), `dfir/wazuh-logs/` (`correlation-queries.md`, `sample-alerts/`) · **근거:** `../00-ssot/project-plan.md` §4(4단계)·§5.1
> 분석팀은 공격 기록(`02-attack/` 실행 로그)을 보지 않고 증거만으로 침입 경로를 재구성한다. 공격 기록은 분석 완료 후 대조용이다.

## 1. 초동대응 절차

```mermaid
flowchart LR
  A["탐지 · 접수<br/>사건 ID 발급"] --> B["등급 판정"]
  B --> C["휘발성 증거 우선 확보<br/>메모리 → 네트워크 → 디스크 → 로그"]
  C --> D["격리<br/>SG 잠금 · OPT_WG 차단 · PC 분리"]
  D --> E["분석<br/>로그 · 메모리 · 디스크 · 무결성 · AI"]
  E --> F["근절 · 복구<br/>원복 → 재발방지"]
  E -.->|추가 증거 필요| C
```

| 순서 | 단계 | 내용 | 산출 |
| --- | --- | --- | --- |
| 1 | 탐지·접수 | 이상 징후(랜섬노트, `.SKYLOCK`, 로그 삭제 경보 등) 접수, 사건 ID 발급 `IR-20261216-01` | 사건 접수 기록 |
| 2 | 등급 판정 | 개인정보 유출 의심 + 도메인 장악 → 최고 등급(가정). 등급 기준은 산출물 6 | 판정 근거 |
| 3 | 증거 보존 우선 | **격리·복구 전에 휘발성 증거부터** 확보 (메모리 → 네트워크 상태 → 디스크 → 로그) | 증거 목록 |
| 4 | 격리 | 증거 확보 후: 웹 EC2 SG 잠금, `OPT_WG` 차단, 감염 PC 네트워크 분리(VMware NIC 해제) | 격리 기록 |
| 5 | 분석 | §5 상관분석, 메모리·디스크(`memory-vol3-and-disk-eztools.md`), 무결성(`integrity-wateringhole.md`) | 분석 노트 |
| 6 | 근절·복구 | 원복 후 재발방지 적용 → `05-remediation/` | 검증 결과 |

## 2. 증거 수집 순서와 방법 (휘발성 순)

수집은 그 자산이 돌아가는 장비의 운영자가 한다(아래 "수집" 열). 증거 대장(§3) 기록과 수집 순서 지휘는 R-DFIR이 한다. 장비 운영자와 역할 코드의 사람은 `wbs-schedule.md` §1.1·§1.2.

| # | 자산 | 증거 | 방법 | 수집 | 비고 |
| --- | --- | --- | --- | --- | --- |
| E1 | `SKY-PC01` | 메모리 | VMware 스냅샷(메모리 포함) → `.vmem`·`.vmsn` 복사 | 노트북 A 운영자 | Volatility 3 |
| E2 | `SKY-DC01` | 메모리 | 동일 | 노트북 A 운영자 | LSASS·PtH 흔적 |
| E3 | `SKY-PC01`, `SKY-DC01` | 네트워크·프로세스 상태 | `netstat -ano`, `tasklist /v`, `Get-Process` (스냅샷 직후) | 노트북 A 운영자 | 수집 명령 자체를 기록 |
| E4 | 웹 EC2 | 휘발성 (선택) | SSM으로 `ps auxf`, `ss -tanp`, `/proc/<pid>/` 요약 | R-AWS | CloudTrail에 방어자 행위로 남음 |
| E5 | 웹 EC2 | 디스크 | `sudo sync` → EBS 스냅샷 → `State == completed` → `chain_of_custody.csv` S3 업로드 | R-AWS | 완료 전 원복 금지 |
| E6 | `SKY-PC01`, `SKY-DC01` | 디스크 | VM 종료 후 `.vmdk` 복제, 또는 KAPE 타깃 수집 (`$MFT`, `$J`, Prefetch, Amcache, EVTX, 레지스트리 하이브, 사용자 폴더) | 노트북 A 운영자 | EZ Tools |
| E7 | `SKY-DB01`, `SKY-API01` | 로그·디스크 | `general.log`, `auth.log`, `audit.log`, `api.log` 복사 + VM 스냅샷 | 노트북 A 운영자 | |
| E8 | `SKY-FW01` | 경계 로그 | `filterlog` 원본, Suricata `eve.json` (인터페이스별), 설정 백업 | 노트북 A 운영자 | |
| E9 | `SKY-SIEM01` | 중앙 로그 | `alerts.json`, `archives.json` 해당 기간 분할 + 인덱스 스냅샷(선택) | 노트북 B 운영자 | 원본 삭제된 로그의 사본 |
| E10 | AWS S3 | 클라우드 로그 | `alb-access/`, `alb-conn/`, `vpc-flow-web/`, `vpc-flow-gw/`, `r53-query/`, `cloudtrail/` 기간 다운로드 | R-AWS | |
| E11 | 메일 | 피싱 원문 | hMailServer 로그 + 수신 메일 `.eml` + 첨부 `.zip` (격리 보관) | 노트북 A 운영자 | 악성 파일 분석 |
| E12 | 포털·결산 파일 | 변조본 | 변조 `skylogis_waybill_form.zip`, 오염 결산 파일 사본 | R-AWS (결산 파일은 노트북 A 운영자) | 무결성 분석 |

## 3. 증거 관리 (Chain of Custody)

- 증거 ID: `EV-<YYYYMMDD>-<자산>-<순번>` (예: `EV-20261216-PC01-001`)
- 대용량 원본(`.vmem`, `.vmdk`, `.raw`, `.pcap`, `.evtx`, `.zip`)은 **Git에 올리지 않는다**(`.gitignore`). 팀 합의 증거 보관소(외장 드라이브 등)에 두고, 레포에는 해시 대장만 둔다.
- 사본에서만 분석하고, 원본 해시를 수집 직후와 분석 전에 두 번 대조한다.

| 증거 ID | 자산 | 종류 | 원본 경로 / 식별자 | 수집 UTC | 수집자 | SHA-256 | 보관 위치 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| EV-…-WEB-001 | `skylogis-web-ec2` | EBS 스냅샷 | `snap-<ID>` / `vol-<ID>` | | | (스냅샷 ID로 대체) | AWS |
| EV-…-PC01-001 | `SKY-PC01` | 메모리 | `SKY-PC01-Snapshot*.vmem` | | | | 증거 드라이브 |
| … | | | | | | | |

## 4. 시각 정규화

- 모든 타임라인은 **UTC**. 출처별 시각 필드는 `01-infra/onprem-wazuh-siem.md` §4와 아래를 따른다.

| 출처 | 사용할 시각 | 주의 |
| --- | --- | --- |
| Windows 이벤트 | `systemTime` (UTC) | Wazuh 바깥 `timestamp`는 수신 시각 |
| Sysmon | `UtcTime` | |
| Nginx | `timestamp` (`$time_iso8601`, 요청 종료 시각) | 요청 시작은 ALB `request_creation_time` |
| `app.log` | 행 선두 `…Z` | |
| auditd | `msg=audit(<epoch>…)` | epoch → UTC 변환 |
| MySQL `general.log` | 행 선두 시각 (`default-time-zone='+00:00'`) | |
| pfSense | RFC 5424 타임스탬프 | |
| VPC Flow | `start`/`end` epoch | 집계 창 단위 |

공격 직전 기록한 자산별 시각 오프셋을 보정값으로 쓴다(`master-timeline-ioc.md` §1).

## 5. Wazuh 상관분석 쿼리 (대시보드 DQL)

`wazuh-archives-*`(전체) 또는 `wazuh-alerts-*`(경보)에서 실습 시간 범위를 먼저 지정한다.

| 단계 | 목적 | 쿼리 |
| --- | --- | --- |
| 1 | JNDI 주입 | `agent.name:"skylogis-web-ec2" and (data.api_version_hdr:*jndi* or data.user_agent:*jndi* or data.uri:*jndi* or data.uri:*24%7B*)` |
| 1 | RCE 후 실행 체인 | `agent.name:"skylogis-web-ec2" and data.audit.key:"web_app_exec"` |
| 1 | 자격증명 파일 열람 | `data.audit.key:"skylogis_cred_access"` |
| 1 | 웹발 DB 조회 | `agent.name:"SKY-DB01" and full_log:*webapp_user* and full_log:*employees*` |
| 2 | 피싱 메일 수신 | `agent.name:"SKY-DC01" and location:*hMailServer* and full_log:*lee.jh@skylogis.co*` |
| 2 | WinRAR 실행 체인 | `data.win.system.eventID:"1" and data.win.eventdata.parentImage:*WinRAR.exe*` |
| 2 | PowerShell 스크립트 | `data.win.system.eventID:"4104" and agent.name:"SKY-PC01"` |
| 3 | LDAP 대량 질의 | `agent.name:"SKY-DC01" and data.win.system.eventID:"4662"` → 시간 히스토그램 |
| 3 | Kerberoasting | `data.win.system.eventID:"4769" and data.win.eventdata.ticketEncryptionType:"0x17"` |
| 3 | LSASS 접근 | `data.win.system.eventID:"10" and data.win.eventdata.targetImage:*lsass.exe*` |
| 3 | PtH | `data.win.system.eventID:"4624" and data.win.eventdata.logonType:"3" and data.win.eventdata.authenticationPackageName:"NTLM"` |
| 4 | 포털 파일 변조 | `syscheck.path:*skylogis_waybill_form.zip*` |
| 4 | 변조 파일 다운로드 | `data.uri:"/downloads/skylogis_waybill_form.zip"` |
| 5 | 대량 유출 쿼리 | `agent.name:"SKY-DB01" and full_log:*shipment_recipients*` |
| 5 | `.SKYLOCK` | `data.win.system.eventID:"11" and data.win.eventdata.targetFilename:*.SKYLOCK` |
| 5 | 로그 삭제 | `data.win.system.eventID:"1102" or data.win.system.eventID:"104"` |
| 경계 | 차단 패킷 | `location:*10.20.40.1* and full_log:*block*` |
| 경계 | Suricata 경보 | `data.event_type:"alert"` |

쿼리 원문·결과 건수·캡처는 `dfir/wazuh-logs/correlation-queries.md`에 실행 UTC와 함께 남긴다. 필드명은 디코더 결과에 따라 다를 수 있으므로 첫 실행 시 실제 필드명으로 이 표를 고친다.

## 6. ATT&CK 매핑 작업표

| 증거 ID | UTC | 자산 | 관측 사실 | ATT&CK | 단계 | 신뢰도 (확정/추정) |
| --- | --- | --- | --- | --- | --- | --- |
| | | | | | | |

확정된 행은 `master-timeline-ioc.md`로 옮긴다.

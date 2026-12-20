# 마스터 타임라인 · IOC

> **담당:** R-DFIR (취합) · **입력:** `triage-and-wazuh-logs.md`, `memory-vol3-and-disk-eztools.md`, `integrity-wateringhole.md`, `04-ai/` 초안 · **출력:** 분석 보고서(산출물 5) 침입 경로·타임라인 장
> 분석 결과 문서는 비공개 레포 [`skylogis-forensic`](https://github.com/skylogis-project/skylogis-forensic)에 있다(위치와 두 문서의 차이는 [`triage-and-wazuh-logs.md` §2.4](triage-and-wazuh-logs.md#24-포렌식-분석-문서-skylogis-forensic-2026-12-20-확인), 2026-12-20 확인). 아래 표에는 아직 옮기지 않았다.
> 공격 수행(룰 OFF) 후 채운다. 모든 행에 **근거 증거 ID**가 있어야 하며, AI가 제안한 행은 사람이 원본으로 확인한 뒤에만 "확정"으로 바꾼다(ONP-09).

## 1. 시각 기준 기록 (공격 직전)

| 자산 | 측정 UTC | 기준원 | 오프셋 | 측정 명령 |
| --- | --- | --- | --- | --- |
| `skylogis-web-ec2` | | `169.254.169.123` | | `chronyc tracking` |
| `skylogis-gw-ec2` | | `169.254.169.123` | | `chronyc tracking` |
| `SKY-FW01` | | NTP 풀 | | `Status > NTP` |
| `SKY-PC01` | | `SKY-DC01` | | `w32tm /query /status` |
| `SKY-DC01` | | `10.20.30.1` | | `w32tm /stripchart` |
| `SKY-DB01` / `SKY-API01` | | `10.20.30.1` | | `chronyc tracking` |
| `SKY-SIEM01` / `SKY-AI01` | | `10.20.40.1` | | `chronyc tracking` |

## 2. 실습 세션 기록

| 세션 | 날짜 | 룰 상태 | 안전 점검(시작/종료) | 비고 |
| --- | --- | --- | --- | --- |
| S-OFF-1 | 2026-12-14 | OFF | ☐ / ☐ | 1~2단계 |
| S-OFF-2 | 2026-12-15 | OFF | ☐ / ☐ | 3~4단계 |
| S-OFF-3 | 2026-12-16 | OFF | ☐ / ☐ | 5단계 |
| S-ON-1 | 2026-12-22~23 | ON | ☐ / ☐ | 재수행 |

## 3. 마스터 타임라인 (UTC)

```mermaid
flowchart LR
  L["Wazuh 상관분석"] --> N["UTC 정규화<br/>오프셋 보정"]
  M["메모리 · 디스크 분석"] --> N
  I["무결성 분석"] --> N
  AI["AI 타임라인 초안"] --> V{"근거 증거 ID 확인"}
  V -->|확정| N
  V -->|기각| X["환각 사례 기록"]
  N --> T["마스터 타임라인"]
  T --> IOC["IOC 표"]
  T --> RC["근본 원인"]
  RC --> REP["분석 보고서 · 산출물 5"]
```

| # | UTC | 자산 | 사건 | ATT&CK | 단계 | 근거 증거 ID | 출처 (로그/메모리/디스크) | 작성 (사람/AI) | 상태 (확정/추정/미확인) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | | `skylogis-web-ec2` | 최초 JNDI 문자열 포함 요청 수신 | T1190 | 1 | | Nginx JSON | | |
| 2 | | `skylogis-web-ec2` | `java`가 셸 실행 | T1059.004 | 1 | | auditd | | |
| 3 | | `skylogis-web-ec2` | `application.properties` 열람 | T1552.001 | 1 | | auditd | | |
| 4 | | `SKY-DB01` | `webapp_user@10.30.20.10` `employees` 조회 | T1213 | 1 | | general.log | | |
| 5 | | `SKY-DC01` | `lee.jh@skylogis.co` 발신 위조 메일 수신 | T1566.001 | 2 | | hMailServer | | |
| 6 | | `SKY-PC01` | `WinRAR.exe` → `cmd.exe` → `powershell.exe` | T1203 | 2 | | Sysmon 1 | | |
| 7 | | `SKY-PC01` | Kali로 아웃바운드 연결 | T1071.001 | 2 | | Sysmon 3, Suricata | | |
| 8 | | `SKY-DC01` | 4662 대량 발생 (SharpHound) | T1087.002 | 3 | | Security | | |
| 9 | | `SKY-DC01` | 4769 `0x17` (`EMP-011`, `svc_backup`) | T1558.003 | 3 | | Security | | |
| 10 | | `SKY-PC01` | `lsass.exe` 접근 | T1003.001 | 3 | | Sysmon 10, 메모리 | | |
| 11 | | `SKY-DC01` | 4624 Type 3 NTLM (출발 `10.20.20.10`) | T1550.002 | 3 | | Security | | |
| 12 | | `skylogis-web-ec2` | `skylogis_waybill_form.zip` 변경 | T1189 | 4 | | FIM, auditd | | |
| 13 | | `skylogis-web-ec2` | 거래처 IP 변조 파일 다운로드 (첫 건) | T1189 | 4 | | Nginx, ALB | | |
| 14 | | `\\SKY-FS01\Finance` (D-54) | 결산 파일 오염 | T1565.001 | 4 | | FS01 Samba `full_audit`, FIM | | |
| 15 | | `SKY-DB01` | `shipment_recipients` 대량 SELECT | T1005 | 5 | | general.log | | |
| 16 | | `SKY-FW01` | 내부 → 외부 대용량 전송 | T1048 | 5 | | Suricata, filterlog | | |
| 17 | | `SKY-PC01` | `.SKYLOCK` 대량 이름 변경 시작 | T1486 | 5 | | Sysmon 11, `$J` | | |
| 18 | | `SKY-PC01`, `SKY-DC01` | 1102 로그 삭제 | T1070.001 | 5 | | Security, Wazuh 사본 | | |
| 19 | | `SKY-PC01` | `$MFT` SI↔FN 불일치 파일 | T1070.006 | 5 | | MFTECmd | | |

> 위 행은 **분석 질문 틀**이다. 실제 분석에서 발견한 순서·사건으로 덮어쓰고, 관측되지 않은 행은 "미확인"으로 남긴다(삭제하지 않음).

## 4. IOC

| # | 유형 | 값 | 최초 관측 UTC | 자산 | 근거 증거 ID | 비고 |
| --- | --- | --- | --- | --- | --- | --- |
| I-01 | 공격자 IP | `<Kali 공인 IP — 보고서에서 마스킹>` | | ALB·Nginx | | |
| I-02 | 콜백 주소 | `<LDAP/HTTP 콜백 IP:포트>` | | 웹 EC2 | | |
| I-03 | 문자열 패턴 | `${jndi:ldap://` (및 인코딩 변형) | | Nginx·app.log | | |
| I-04 | 이메일 | 발신 위조 `lee.jh@skylogis.co` (실제 발신 IP `<x>`) | | hMailServer | | |
| I-05 | 파일명 | `2026년 12월 결산 제출 패키지.zip` | | `SKY-PC01` | | |
| I-06 | 해시 | 피싱 ZIP SHA-256 `<x>` | | | | |
| I-07 | 해시 | 변조 `skylogis_waybill_form.zip` SHA-256 `<x>` | | 웹 EC2 | | |
| I-08 | 계정 | `EMP-011`, `svc_backup` (Kerberoasting 대상) | | DC | | |
| I-09 | 확장자 | `.SKYLOCK`, 랜섬노트 `README_SKYLOCK.txt` | | `SKY-PC01` | | |
| I-10 | 도구 | SharpHound 수집 파일명, 덤프 도구 해시 `<x>` | | `SKY-PC01` | | |
| I-11 | 네트워크 | 유출 목적지 `<x>`, 포트·프로토콜 | | `SKY-FW01` | | |

보고서·발표에 쓸 때 실제 공인 IP는 마스킹한다(`00-ssot/safety-checklist.md` S-10).

## 5. 근본 원인 (분석 후 확정)

| 층 | 근본 원인 | 근거 사건 # | 성격 | 대응방안 문서 |
| --- | --- | --- | --- | --- |
| 초기 침투 | Log4j 2.14.1 미패치 | 1–2 | 기술(패치) | `secure-coding-and-hardening.md` §1 |
| 자격증명 | 설정파일 평문 DB 계정 | 3 | 설정 | 동일 §1 |
| 클라우드→내부 | 웹 계정의 과도한 DB 권한(`employees`) | 4 | 설정 | 동일 §3 |
| 사회공학 | 내부 발신 위조 허용, 취약 WinRAR | 5–6 | 관리·기술 | 동일 §4 |
| AD 장악 | 퇴사자 계정·서비스 계정 약한 암호·RC4·DA 권한 | 8–11 | 설정·관리 | 동일 §5 |
| 확산 | 웹 계정의 다운로드 폴더 쓰기 권한, 무결성 검증 부재 | 12–14 | 설정 | 동일 §2 |
| 유출·은폐 | 예약작업 평문 credential 보관 · `backup_admin` 과도 권한 (D-39), 로컬 로그 삭제 가능 | 15–19 | 관리 | 동일 §6 |

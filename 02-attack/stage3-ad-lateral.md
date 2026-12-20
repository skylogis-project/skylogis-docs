# 3단계 — 내부 이동 · AD 장악 (③)

> **담당:** R-ATK (+ R-WIN 지원) · **코드:** [`skylogis-killchain/stage3-ad-lateral/`](https://github.com/skylogis-project/skylogis-killchain/tree/main/stage3-ad-lateral) (`01-kerberoast-impacket.sh`, `02-crack-tgs.sh`, `sharphound-collect.ps1`) · **근거:** `project-plan.md` §3 · **상태:** 설계 확정, 2026-12-10 실행(WBS 3.3 ✅, [`killchain-overview.md` §5.1](killchain-overview.md#51-2026-12-10-실행-기록-룰-off)) (기준일 2026-12-20)
> **ATT&CK:** T1087.002, T1069.002, T1018, T1558.003, T1003.001, T1550.002, T1021.002, T1078.002
> CVE가 아니라 **설정·권한 관리 미흡**으로 도메인을 장악한다 (Windows Server 2022, 기능 수준 2016).

## 1. 목표와 성공 조건

| # | 목표 | 성공 조건 |
| --- | --- | --- |
| 1 | AD 권한 경로 정찰 | SharpHound 수집 → BloodHound에서 Kerberoastable 계정 `EMP-011`, `svc_backup`(Domain Admins) 경로 확인 |
| 2 | 서비스 티켓 크랙 | `EMP-011`·`svc_backup` TGS(RC4, `0x17`) 오프라인 크랙 성공 |
| 3 | 자격증명 덤프 | `SKY-PC01` LSASS에서 NT 해시 획득 |
| 4 | 횡적 이동·장악 | PtH(NTLM)로 `SKY-DC01` 접근, Domain Admin 권한 명령 실행 |

## 2. 전제 조건

| 항목 | 상태 |
| --- | --- |
| 2단계 리버스셸 (도메인 사용자 권한) | 2단계 결과 |
| `WORK` W3: PC → DC `P_AD`(53·88·135·389·445·636·3268·RPC) 허용 | 기준선 |
| `EMP-011` 활성 + SPN + RC4 + rockyou 암호, `svc_backup` Domain Admins + SPN + RC4 + rockyou 암호 | `accounts-registry.md` §1.2~1.3 |
| DC 감사 정책 4769·4662·4624·4776 | `onprem-servers-dc-db-api.md` §1.3 |
| `GG_ITOps` → `SKY-PC01` 로컬 Administrators (D-35, GPO 제한 그룹) | 확정. Kerberoasting으로 크랙한 `EMP-011`(`GG_ITOps`)의 자격증명으로 `runas` → 로컬 관리자 획득 |
| Defender 실시간 보호 끔 (D-34, GPO `DisableRealtimeMonitoring`) | 확정 |

## 3. 수행 절차 (권장 순서)

```mermaid
flowchart LR
  U["피싱 수신자 세션<br/>Domain Users"] -->|"A3-01 SharpHound"| BH["BloodHound 그래프"]
  BH -->|"Kerberoastable 식별"| KR["A3-03 TGS 요청 · RC4"]
  KR --> HC["A3-04 hashcat 오프라인 크랙"]
  HC --> K11["EMP-011 암호"]
  HC --> SB["svc_backup 암호<br/>Domain Admins"]
  K11 -->|"EMP-011 GG_ITOps<br/>로컬 Administrators D-35"| LS["A3-05 LSASS 덤프"]
  LS --> NT["NT 해시"]
  NT -->|"A3-06 Pass-the-Hash"| DC["SKY-DC01"]
  SB -->|"A3-06 PtH 또는 로그온"| DC
  DC --> DA(("도메인 장악"))
```

| 행위 ID | 행위 | 도구 | 경로 |
| --- | --- | --- | --- |
| A3-01 | 도메인 정찰 (`All` 수집) | SharpHound | `SKY-PC01` → `SKY-DC01` LDAP 389 / SMB 445 |
| A3-02 | 수집 결과를 Kali BloodHound로 분석 (Kerberoastable·Shortest Path to DA) | BloodHound | Kali (오프라인) |
| A3-03 | SPN 계정 TGS 요청 (RC4) | Rubeus `kerberoast` 또는 Impacket `GetUserSPNs` | `SKY-PC01` → DC 88 |
| A3-04 | 오프라인 크랙 (hashcat mode 13100, rockyou) | hashcat | Kali (오프라인) — 네트워크 증거 없음, 시각만 기록 |
| A3-05 | `EMP-011`(`GG_ITOps` → 로컬 Administrators, D-35)로 `runas` 후 LSASS 덤프 | Mimikatz `sekurlsa::logonpasswords` (또는 덤프 후 오프라인 분석) | `SKY-PC01` 로컬 |
| A3-06 | PtH로 DC 접근 (`svc_backup` 또는 획득한 관리자 해시) | Mimikatz `sekurlsa::pth` / Impacket `wmiexec`·`psexec` | `SKY-PC01` → DC 445/135 |
| A3-07 | 도메인 장악 확인: `whoami /groups`, `net group "Domain Admins" /domain`, DC 공유 열람 | — | DC |

> `svc_backup` 암호를 A3-04에서 크랙하면 그 자체로 Domain Admin이다. 계획(`../00-ssot/project-plan.md` §3)은 Mimikatz·PtH도 재현 대상이므로 **A3-05~A3-06을 생략하지 않는다**(증거 4종을 모두 남기는 것이 분석 과제).

## 4. 남는 증거

| 위치 | 이벤트 / 아티팩트 | 확인 포인트 |
| --- | --- | --- |
| `SKY-DC01` Security | **4662** | 짧은 시간 대량 디렉터리 개체 읽기, 요청 계정 = 피싱 수신자 |
| `SKY-DC01` Security | **4769** | `ServiceName` = `EMP-011`·`svc_backup`, `TicketEncryptionType = 0x17`, `IpAddress = 10.20.20.10`, 짧은 간격 연속 |
| `SKY-PC01` Sysmon | **10** | `TargetImage=lsass.exe`, `GrantedAccess` `0x1010`/`0x1410` 등, `SourceImage` = 덤프 도구 |
| `SKY-PC01` Sysmon | 1 / 11 | SharpHound 실행, 수집 `.zip`·`.json` 생성 |
| `SKY-DC01` Security | **4624 Type 3** + **4776** | `AuthenticationPackageName=NTLM`, 출발 `10.20.20.10`, 계정 = PtH 대상 |
| `SKY-DC01` Security | 7045 / 4697 (psexec 사용 시), 4672 | 서비스 설치, 특수 권한 로그온 |
| `SKY-FW01` Suricata `WORK` | krb5, smb, ldap(가능 시) 이벤트 | TGS-REQ 다수, SMB `ADMIN$`/`IPC$` 접근 |
| 메모리 (`SKY-PC01`) | Volatility 3 | 덤프 도구 프로세스, `lsass` 핸들 |
| 디스크 (`SKY-PC01`) | Prefetch·Amcache | SharpHound·덤프 도구 실행 흔적 |

## 5. 기대 결과와 검증 연계

| 시험 ID | 행위 | 룰 OFF 기대 | 룰 ON 기대 |
| --- | --- | --- | --- |
| V3-01 | SharpHound 수집 | 수집 성공 | 4662 대량 질의 경보(`100301`) |
| V3-02 | Kerberoasting | RC4 티켓 획득·크랙 | `EMP-011` 비활성·SPN 제거, `svc_backup` gMSA/강한 암호·AES 전용 → 크랙 실패 + 4769 `0x17` 경보(`100302`) |
| V3-03 | LSASS 덤프 | NT 해시 획득 | Sysmon 10 경보(`100303`) + Credential Guard/LSA 보호로 실패 |
| V3-04 | PtH → DC | 관리자 세션 | 4624 Type 3 NTLM 이상 경보(`100304`) + Suricata 경보 |

## 6. 안전 수칙

- 크랙은 Kali에서 오프라인으로만 한다. 해시·크랙 결과는 레포에 커밋하지 않고 실습 종료 시 삭제한다.
- DC에서 계정 생성·GPO 변경 등 지속성 행위는 하지 않는다(프로젝트 범위 외). 필요 시 별도 합의 후 수행하고 원복 절차를 기록한다.

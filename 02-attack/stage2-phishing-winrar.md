# 2단계 — 결산 사칭 표적 피싱 · 업무 PC 거점 확보 (②)

> **담당:** R-ATK (+ R-WIN 지원) · **코드:** [`skylogis-killchain/stage2-phishing-winrar/`](https://github.com/skylogis-project/skylogis-killchain/tree/main/stage2-phishing-winrar) (`01-build-cve-2023-38831.py`, `02-c2-listener.sh`, `03-swaks-send-phishing.sh`, `payload.bat`) · **근거:** `project-plan.md` §3 · **상태:** 설계 확정, 2026-12-10 실행(WBS 3.2 ✅, [`killchain-overview.md` §5.1](killchain-overview.md#51-2026-12-10-실행-기록-룰-off)) (기준일 2026-12-20)
> **ATT&CK:** T1566.001, T1204.002, T1203, T1036.007, T1059.001, T1059.003, T1071.001

## 1. 시나리오

| 항목 | 값 |
| --- | --- |
| 사칭 발신자 | 물류운영팀 이준호 `lee.jh@skylogis.co` (`EMP-001`) — 1단계 `employees`에서 수집 |
| 피해자 역할 (사람) | `SKY-PC01` 앞에서 메일을 열고 압축을 실행하는 팀원. 공격 실행자와 다른 사람이 맡는다(`../00-ssot/wbs-schedule.md` §1.4) |
| 수신자 | 경영지원팀 강현우 `kang.hw@skylogis.co` (`EMP-014`, D-33), `SKY-PC01` 일상 로그온 사용자 |
| 프리텍스트 | "하늘그룹 재무팀에서 결산 누락분 긴급 요청 — 첨부 패키지 확인 후 오늘 중 회신 바랍니다" (모기업 `finance@skygroup.co` 요청을 전달하는 형식) |
| 첨부 | `2026년 12월 결산 제출 패키지.zip` |
| 취약점 | WinRAR 6.22 **CVE-2023-38831** — 압축 안의 무해해 보이는 파일(예: `결산 요청서.pdf `)과 같은 이름의 폴더에 실행 스크립트를 넣어, 사용자가 파일을 더블클릭하면 스크립트가 실행되는 확장자 스푸핑 |

## 2. 전제 조건

| 항목 | 상태 |
| --- | --- |
| `SKY-PC01` WinRAR 6.22, Thunderbird ↔ hMailServer | `onprem-workstation-sky-pc01.md` |
| hMailServer 로컬→로컬 인증 미요구 (발신 위조 허용) | `onprem-servers-dc-db-api.md` §1.4 |
| 피싱 메일 전달: 웹 EC2 경유 (D-36) | 확정. 1단계 셸(`skylogis@10.30.20.10`)에서 `swaks` → `10.20.30.10:25`. `OPT_WG` G3-1 허용, hMailServer IP 범위에 `10.30.20.10` 추가 |
| Defender 실시간 보호 끔 (D-34, GPO `DisableRealtimeMonitoring`) | 확정 |
| C2 출구: `WORK` W6(인터넷 허용) → Kali 리스너 | 기준선 |

## 3. 모사 파일 제작 원칙

- 실행 스크립트는 **무해한 동작만**: 실행 표식 파일 생성(`%TEMP%\skylogis_stage2_marker.txt`) + 랩 내부 리스너로 리버스셸 연결. 파괴·확산·지속성 기능 금지.
- 미끼 문서는 더미 결산 PDF 1개. 실제 회사 서식·로고 사용 금지(가상 `Sky Group` 로고만).
- 생성물 SHA-256을 `03-dfir/master-timeline-ioc.md` IOC 표에 미리 기록(분석 후 대조용, 분석팀은 분석 완료 전 열람 금지).
- `.zip`은 레포에 커밋하지 않는다(`.gitignore`).

## 4. 수행 절차

```mermaid
sequenceDiagram
  autonumber
  participant K as Kali
  participant M as hMailServer SKY-DC01
  participant U as 경영지원팀 사용자
  participant PC as SKY-PC01
  participant FW as SKY-FW01
  K->>M: swaks 발송 From lee.jh<br/>웹 EC2 셸에서 실행 (D-36)
  M-->>U: 결산 누락분 긴급 요청 메일
  U->>PC: 첨부 zip 저장 · MOTW
  U->>PC: WinRAR 6.22로 열고 미끼 파일 더블클릭
  PC->>PC: 임시 폴더 추출 → 숨은 스크립트 실행
  PC->>PC: WinRAR.exe → cmd.exe → powershell.exe
  PC->>FW: 아웃바운드 · WORK W6 허용
  FW->>K: 리버스셸 연결
  K->>PC: whoami · nltest · net group
```

| 행위 ID | 행위 | 경로 | 비고 |
| --- | --- | --- | --- |
| A2-01 | 모사 압축 생성, 해시 기록 | Kali | 공개 PoC 구조 참고, 페이로드는 위 원칙 |
| A2-02 | C2 리스너 기동 | Kali | 포트·프로토콜 기록 |
| A2-03 | `swaks`로 사칭 메일 발송 (`From: lee.jh@skylogis.co`, `To: kang.hw@skylogis.co`, 첨부) | 웹 EC2 셸 → `10.20.30.10:25` (D-36, `OPT_WG` G3-1) | SMTP 세션 로그가 hMailServer에 남음. 출발지 `10.30.20.10` |
| A2-04 | 수신자가 Thunderbird에서 첨부 저장 → WinRAR로 열기 → 미끼 파일 더블클릭 | `SKY-PC01` (사용자 역할 팀원이 수행) | 시각 기록 |
| A2-05 | `WinRAR.exe` → `cmd.exe` → `powershell.exe` 실행 체인, 리버스셸 연결 | `SKY-PC01` → `SKY-FW01` WAN → Kali | Suricata `WORK`에서 관측 |
| A2-06 | 셸 정찰: `whoami /all`, `ipconfig /all`, `nltest /dclist:skylogis.local`, `net group "Domain Admins" /domain` | `SKY-PC01` → `SKY-DC01` | 4688·4104·LDAP/SMB |
| A2-07 | 자격증명 확보 시도: `cmdkey /list`로 저장된 자격증명 확인, Thunderbird 프로필 패스워드 파일(`logins.json`, `key4.db`) 존재 확인 | `SKY-PC01` | LSASS 덤프는 3단계(로컬 관리자 필요, D-35) |

## 5. 남는 증거

| 위치 | 로그 / 아티팩트 | 확인 포인트 |
| --- | --- | --- |
| `SKY-DC01` | hMailServer SMTP·IMAP 로그 | 발신 IP, `MAIL FROM:<lee.jh@skylogis.co>`, 수신 시각, 수신자 IMAP 다운로드 시각 |
| `SKY-PC01` | Thunderbird 프로필 (메일 원문 `.eml`/mbox) | 헤더 `Received:` 체인 → 실제 발신 IP가 `lee.jh`의 PC가 아님 |
| `SKY-PC01` | 저장된 `.zip`의 `Zone.Identifier` (MOTW), Sysmon 15 | `ZoneId=3` 여부 (Thunderbird MOTW 부착은 PC-03에서 사전 확인) |
| `SKY-PC01` | Sysmon 1 | `ParentImage=…\WinRAR.exe` → `cmd.exe` → `powershell.exe`, 명령줄에 `%TEMP%\Rar$DI…` 경로 |
| `SKY-PC01` | Sysmon 11 | `%TEMP%\Rar$DI*\` 임시 추출 폴더에 스크립트 생성 |
| `SKY-PC01` | Sysmon 3 / 22 | PowerShell → Kali IP:포트, DNS 질의 |
| `SKY-PC01` | 4104 / 4688 | 스크립트 블록 원문, 명령줄 |
| `SKY-PC01` 디스크 | Prefetch (`WINRAR.EXE`, `CMD.EXE`, `POWERSHELL.EXE`), Amcache, `$MFT` | 실행 시각·횟수 |
| `SKY-FW01` | Suricata `WORK` EVE, `filterlog` | `10.20.20.10` → Kali 아웃바운드 세션, (SMTP 경로에 따라) `smtp` 이벤트 |
| `SKY-PC01` 메모리 | Volatility 3 | `powershell.exe` 부모·네트워크 연결 |

## 6. 기대 결과와 검증 연계

| 시험 ID | 행위 | 룰 OFF 기대 | 룰 ON 기대 |
| --- | --- | --- | --- |
| V2-01 | 내부 주소 위조 메일 발송 | 수신함 도착 | hMailServer 인증 요구로 거부 또는 Wazuh 경보(`100200`대) |
| V2-02 | WinRAR 확장자 스푸핑 실행 | 스크립트 실행 | WinRAR 패치로 미끼 파일만 열림 + `WinRAR→cmd/PS` 경보(`100201`) |
| V2-03 | C2 아웃바운드 | 셸 연결 | Suricata 경보/차단 + `filterlog` 차단 |

## 7. 안전 수칙

- 메일은 랩 내부 hMailServer로만 보낸다. 외부 실제 메일 주소로 보내지 않는다.
- 미끼·모사 압축은 팀 내부 메신저·클라우드 드라이브로 공유하지 않는다(USB 또는 랩 내부 전달만).

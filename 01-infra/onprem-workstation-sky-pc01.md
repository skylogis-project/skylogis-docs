# 업무망 단말 — SKY-PC01 (경영지원팀 업무 PC)

> **담당:** R-WIN · **코드:** `infra/onprem/workstation/sky-pc01/` (`sysmon-config.xml`, `winrar-6.22-setup.ps1`, `thunderbird-setup.md`) · **상태:** Sysmon ProcessCreate exclude 방식 적용 (기준일 2026-12-10)
> 2단계 피싱 표적이자 3단계 내부 이동 거점. 단말 증거(메모리·디스크·이벤트 로그)의 주 수집 대상이다.

## 1. 기본 사양

| 항목 | 값 |
| --- | --- |
| 호스트명 | `SKY-PC01` (도메인 `skylogis.local` 가입) |
| OS | Windows 10 22H2 (Pro 또는 Enterprise) — EOL 운영 자체가 진단 대상 |
| 자원 | 2 vCPU / 6GiB / 80GB (노트북 A) |
| 네트워크 | `10.20.20.10/24`, GW `10.20.20.1`, DNS `10.20.30.10` (D-13) |
| 사용자 | 경영지원팀 강현우 `EMP-014` / `kang.hw@skylogis.co` (`GG_Finance`, D-33) — 일상 로그온 |
| 주 사용 관리자 | `SKYLOGIS\Administrator` (도메인). 평상시 주 로그온 (`accounts-registry.md` §4) |
| 로컬 관리자 (보조) | `localadmin` (로컬, `accounts-registry.md` §4). `GG_ITOps` → 로컬 Administrators (GPO 제한 그룹, D-35). 크랙한 `EMP-011`(`GG_ITOps`)로 권한 획득 |

## 2. 의도적 취약 구성 (룰 OFF 기준선)

| 항목 | 기준선 | 시나리오 연결 | 5단계 조치 |
| --- | --- | --- | --- |
| WinRAR | **6.22** (CVE-2023-38831, 6.23에서 수정) | 2단계 확장자 스푸핑 실행 | 최신 버전 업그레이드 |
| 메일 클라이언트 | Thunderbird → `SKY-DC01` hMailServer (IMAP 143 / SMTP 587) | 피싱 수신 | 첨부 차단 정책 |
| Credential Guard / LSA 보호 | 미적용 | 3단계 Mimikatz LSASS | 적용 |
| Microsoft Defender | GPO `DisableRealtimeMonitoring = 1` — **실시간 보호 끔** (D-34). 보안 솔루션 미도입 중소기업 재현 | Mimikatz·SharpHound 등 도구 실행 가능 (2~3단계) | 실시간 보호 복원 + GPO 감사 |
| 로컬 관리자 | `GG_ITOps` → 로컬 Administrators (D-35, GPO 제한 그룹). 크랙한 `EMP-011`로 `runas` | LSASS 접근 | LAPS·권한 축소 + `GG_ITOps` 제거 |
| SMB 서명·NTLM | 기본값 (NTLM 허용) | 3단계 PtH | NTLM 제한 |

> WinRAR 6.22 설치 파일은 공식 배포 아카이브에서 받고 SHA-256을 기록한 뒤 설치한다. 설치 파일은 레포에 커밋하지 않는다.

## 3. 로깅 구성

```mermaid
flowchart LR
  subgraph PC["SKY-PC01"]
    SEC["Security<br/>4624 · 4688 · 1102"]
    SYS["Sysmon/Operational<br/>1 · 3 · 10 · 11 · 15 · 22"]
    PS["PowerShell/Operational<br/>4104"]
    SYST["System<br/>104 · 7045"]
    FIM["syscheck<br/>결산 폴더"]
    AG["Wazuh Agent"]
    SEC --> AG
    SYS --> AG
    PS --> AG
    SYST --> AG
    FIM --> AG
  end
  GPO["SKY-DC01 GPO<br/>SKY-Audit-Workstation"] -.->|감사 정책 배포| SEC
  AG -->|"1514/TCP · WORK W1"| WZ["SKY-SIEM01"]
```

### 3.1 Sysmon

| 항목 | 값 |
| --- | --- |
| 버전 | Sysmon 최신 (설치 시 버전 기록) |
| 설정 | `sysmon-config.xml` — 킬체인 전 단계 가시성 확보를 위해 ProcessCreate를 exclude 방식으로 변경 (2026-12-10) |
| 필수 이벤트 | **1** 프로세스 생성 (전체, `conhost.exe`·`wermgr.exe`·`backgroundTaskHost.exe`만 제외), **3** 네트워크 연결 (C2), **5** 프로세스 종료, **10** 프로세스 접근 (`lsass.exe` 대상, GrantedAccess 기록), **11** 파일 생성 (`.SKYLOCK` 등), **12/13** 레지스트리, **15** FileCreateStreamHash (Zone.Identifier/MOTW), **22** DNS 질의 |
| ProcessCreate 제외 | `conhost.exe`, `wermgr.exe`, `backgroundTaskHost.exe` (노이즈 감소) |

### 3.2 Windows 감사 정책 (GPO `SKY-Audit-Workstation`, `SKY-DC01`에서 배포)

| 범주 | 설정 | 이벤트 |
| --- | --- | --- |
| 로그온/로그오프 | 성공·실패 | 4624, 4625, 4648 |
| 프로세스 생성 | 성공 + 명령줄 포함 | 4688 |
| 특수 로그온 | 성공 | 4672 |
| 감사 정책 변경 / 로그 삭제 | 성공 | 4719, **1102** |
| PowerShell | Script Block Logging 켬, Module Logging 켬 | **4104**, 4103 |

### 3.3 Wazuh Agent (`SKY-PC01`)

```xml
<!-- C:\Program Files (x86)\ossec-agent\ossec.conf 추가 블록 -->
<localfile>
  <location>Security</location>
  <log_format>eventchannel</log_format>
</localfile>
<localfile>
  <location>Microsoft-Windows-Sysmon/Operational</location>
  <log_format>eventchannel</log_format>
</localfile>
<localfile>
  <location>Microsoft-Windows-PowerShell/Operational</location>
  <log_format>eventchannel</log_format>
</localfile>
<localfile>
  <location>System</location>
  <log_format>eventchannel</log_format>
</localfile>
```

- 매니저 `10.20.40.10`, 에이전트 이름 `SKY-PC01`, 버전 `<= 4.14.11`.
- Security 채널에 이벤트 ID 필터를 걸지 않는다(4104·1102·4688 누락 방지).
- syscheck: `C:\Users\Public\Documents\결산`(랜섬웨어 모사 대상 더미 폴더) realtime.

## 4. 시나리오용 더미 데이터

| 항목 | 위치 | 용도 |
| --- | --- | --- |
| 결산 업무 문서 (더미 `.xlsx`·`.docx`·`.pdf` 30~50개) | `C:\Users\Public\Documents\결산\` | 5단계 `.SKYLOCK` 확장자 변경 대상 |
| 정상 결산 메일 1~2건 (모기업 요청·회신 형식) | Thunderbird 받은편지함 | 피싱 프리텍스트의 정상 기준선 |
| 브라우저 기록 (포털 `https://skylogis.co` 방문) | Edge/Chrome 프로필 | 디스크 분석 정상 활동 |
| 모기업 제출 결산 파일 (D-54) | `\\SKY-FS01\Finance` (SMB 공유) | 4단계 공급망 오염 대상. PC에서 `net use` 또는 UNC 경로로 접근 |

## 5. 증거 수집 준비

| 증거 | 수집 방법 (기본안) | 비고 |
| --- | --- | --- |
| 메모리 | VMware 스냅샷(메모리 포함) 또는 일시정지 → `.vmem`/`.vmsn` 복사 | 게스트에 도구 설치 불필요, Volatility 3 입력 |
| 디스크 | VM 종료 후 `.vmdk` 복제 또는 KAPE 타깃 수집(`$MFT`, Prefetch, Amcache, EVTX, 사용자 폴더) | EZ Tools 입력 |
| 이벤트 로그 | `wevtutil epl` (Security, Sysmon, PowerShell, System) | 5단계 `wevtutil cl` 전 Wazuh 사본과 대조 |

수집 절차·해시 기록은 `03-dfir/triage-and-wazuh-logs.md` §3을 따른다.

## 6. 구축 검수

| ID | 시험 | 합격 기준 |
| --- | --- | --- |
| PC-01 | 도메인 가입 후 피싱 수신자 계정 로그온 | 4624(Type 2) PC·DC 양쪽 + Wazuh 수신 (ONP-01) |
| PC-02 | 무해한 PowerShell 명령 실행 | Sysmon 1 + 4104 Wazuh 수신 |
| PC-03 | 테스트 메일(정상 첨부 `.zip`) 수신 → 저장 | Zone.Identifier(MOTW) 존재 여부 기록 (Thunderbird가 MOTW를 붙이는지 확인) |
| PC-04 | WinRAR 버전 | `6.22` 확인 화면 캡처 (`assets/infra/`) |
| PC-05 | Process Explorer로 `lsass.exe` 속성 열기 등 무해한 프로세스 접근 | Sysmon 10(`TargetImage=lsass.exe`) Wazuh 수신 |
| PC-06 | 시각 | `w32tm /query /status` 소스 = DC, 오프셋 `< 1s` |
| PC-07 | 기준선 스냅샷 | VM 스냅샷 ID 기록 (`SKY-PC01-baseline`) |

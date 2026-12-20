# 메모리(Volatility 3) · 디스크(EZ Tools) · 악성 파일 분석

> **담당:** R-DFIR (웹 EC2 디스크는 R-AWS 담당자) · **코드:** `dfir/memory-vol3/vol3-analysis.sh`, `dfir/disk-eztools/eztools-parse.ps1` · **근거:** `../00-ssot/project-plan.md` §5.1
> 분석은 증거 **사본**에서만 한다. 원본 해시는 `triage-and-wazuh-logs.md` §3 대장과 대조한다.

```mermaid
flowchart LR
  subgraph IN["증거 사본"]
    MEM["vmem 메모리"]
    DSK["vmdk · KAPE 수집"]
    ZIP["피싱 zip · 변조 파일"]
    LNX["웹 EC2 증거 볼륨"]
  end
  MEM -->|Volatility 3| M1["프로세스 트리 · 명령줄<br/>연결 · LSASS 핸들"]
  DSK -->|EZ Tools| D1["MFT · UsnJrnl · Prefetch<br/>Amcache · EVTX · 레지스트리"]
  ZIP -->|"정적 · 동적"| Z1["CVE-2023-38831 구조<br/>페이로드 IOC"]
  LNX -->|"ro 마운트 · find · ausearch"| L1["ctime · 드롭 파일 · 실행 체인"]
  M1 --> TL["Timeline Explorer<br/>단말 UTC 타임라인"]
  D1 --> TL
  TL --> MT["master-timeline-ioc.md"]
  Z1 --> MT
  L1 --> MT
```

## 1. 분석 환경

| 항목 | 값 |
| --- | --- |
| 분석 호스트 | 랩 분석용 Windows/Linux (인터넷 차단 권장) |
| Volatility 3 | 버전 기록, Windows 심볼 테이블(ISF)을 **사전에 오프라인 준비** (분석 시 인터넷 없이 동작) |
| EZ Tools | MFTECmd, PECmd, AmcacheParser, EvtxECmd, RECmd, Timeline Explorer (버전 기록) |
| 수집 보조 | KAPE (`!SANS_Triage` 또는 필요한 타깃) |
| 기록 | 실행한 명령·플러그인·결과 파일 해시를 분석 노트에 남김 |

## 2. 메모리 분석 (Volatility 3)

| 질문 | 플러그인 | 기대 관측 (단계) |
| --- | --- | --- |
| 어떤 프로세스가 비정상 부모를 가졌나 | `windows.pstree`, `windows.pslist`, `windows.psscan` | `WinRAR.exe` → `cmd.exe` → `powershell.exe` (2) |
| 어떤 명령이 실행됐나 | `windows.cmdline` | PowerShell 리버스셸 인자, SharpHound·덤프 도구 인자 (2·3) |
| 외부 연결은 | `windows.netscan` | `powershell.exe` → Kali IP:포트 (2) |
| 코드 인젝션이 있나 | `windows.malfind` | RWX 영역, PE 헤더 (사용 도구에 따라) |
| LSASS 접근 흔적 | `windows.handles --pid <lsass>` / 덤프 도구 프로세스의 `lsass` 핸들, `windows.dlllist` | 덤프 도구 프로세스 (3) |
| 자격증명 노출 범위 | `windows.hashdump`, `windows.lsadump` (분석 목적, 결과는 레포 금지) | 공격자가 얻을 수 있었던 해시 범위 확인 (3) |
| 파일 객체 | `windows.filescan` | `%TEMP%\Rar$DI*`, `.SKYLOCK`, 수집 `.zip` |

결과 해석은 Sysmon 1·3·10과 시각·PID로 교차 확인한다(메모리 단독 판정 금지).

## 3. 디스크·엔드포인트 분석 (EZ Tools)

| 아티팩트 | 도구 | 확인 내용 | 단계 |
| --- | --- | --- | --- |
| `$MFT` | MFTECmd | 첨부 저장·임시 추출 파일 생성 시각, **`Zone.Identifier` ADS(MOTW)**, `.SKYLOCK` 대량 이름 변경, **SI↔FN 시각 불일치(타임스톰핑)** | 2·5 |
| `$UsnJrnl:$J` | MFTECmd | 이름 변경(`RenameNewName`) 연속, 삭제 기록 | 5 |
| Prefetch | PECmd | `WINRAR.EXE`, `CMD.EXE`, `POWERSHELL.EXE`, SharpHound·덤프 도구 실행 시각·횟수·참조 파일 | 2·3 |
| Amcache | AmcacheParser | 실행 파일 SHA-1, 최초 실행 | 2·3 |
| EVTX | EvtxECmd | 로컬 남은 이벤트 + 1102·104 (삭제 직전 기록) | 2~5 |
| 레지스트리 | RECmd (UserAssist, ShellBags, RecentDocs, WinRAR `ArcHistory`) | 사용자가 연 압축 파일·폴더 | 2 |
| 종합 | Timeline Explorer | 위 결과를 UTC로 합쳐 단말 타임라인 작성 | 전체 |

### 3.1 타임스톰핑 판정 기준

| 지표 | 의미 |
| --- | --- |
| `$STANDARD_INFORMATION` 생성 시각 < `$FILE_NAME` 생성 시각 | SI 조작 의심 (FN은 사용자 API로 바꾸기 어려움) |
| SI 시각의 초 이하가 `.0000000` | 도구로 설정한 값 의심 |
| `$J` 기록·Prefetch 시각과 SI 시각의 모순 | 조작 확정 근거 |

## 4. 악성 파일 분석 (피싱 압축)

| 구분 | 방법 | 확인 내용 |
| --- | --- | --- |
| 정적 | `7z l -slt`, `zipinfo`, 헥스 뷰어 | 파일명 끝 공백(`결산 요청서.pdf `)과 **같은 이름의 폴더** 안 `.cmd`/`.bat` — CVE-2023-38831 구조, 각 엔트리 해시 |
| 정적 | 스크립트 원문 열람 (실행 금지) | 리버스셸 주소·포트, 표식 파일 경로 → IOC |
| 동적 | 격리된 분석 VM 또는 Sysmon 로그 재구성 | WinRAR가 임시 폴더에 둘 다 추출 → `ShellExecute`가 스크립트 실행 → `cmd`→`powershell` |
| 비교 | 패치된 WinRAR(6.23+)에서 같은 파일 열기 | 미끼 파일만 열리는지 (재발방지 근거) |
| 포털 교체 파일 | 위와 동일 + 승인 원본과 엔트리 비교 | `integrity-wateringhole.md` |

## 5. 리눅스 호스트 (웹 EC2 · DB · API)

| 대상 | 방법 | 확인 내용 |
| --- | --- | --- |
| 웹 EC2 디스크 | 임시 `t3.small`(ap-northeast-2a, 태그 필수)에 증거 볼륨 `mount -o ro,noload` (장착 중 재부팅 금지) → 파일 해시 + `find / -xdev -printf '%T@ %C@ %A@ %u %m %p\n'` 메타데이터 타임라인 | `downloads/` ctime, `/tmp`·`/dev/shm` 드롭 파일, `skylogis` 홈 기록, 분석 후 임시 자원 즉시 삭제 |
| auditd | `ausearch -k web_app_exec -i`, `ausearch -k skylogis_cred_access -i`, `aureport -x` | `java` 자식 프로세스 체인, 열람 시각 |
| `SKY-DB01` | `general.log` 구간 추출 | 접속 계정·출발 IP·쿼리 |
| `SKY-API01` | `api.log`, `ausearch -k skylogis_api_cred` | 5단계 경로가 API 경유인지 |

## 6. 결과 정리

분석 결과는 출처 증거 ID와 함께 `master-timeline-ioc.md`의 타임라인·IOC 표에 옮긴다. 메모리·디스크 분석으로만 확인되고 로그에 없는 사실은 "단말 단독 근거"로 표시한다.

분석 절차·명령어(방법론)는 비공개 레포 `skylogis-forensic`의 [`analysis/01-windows.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/01-windows.md)·[`analysis/02-linux.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/02-linux.md)·[`analysis/04-killchain-howto.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/04-killchain-howto.md)·[`docs/05-manual-analysis-guide.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/05-manual-analysis-guide.md)에 있다(2026-12-20 확인, 목록은 [`triage-and-wazuh-logs.md` §2.4](triage-and-wazuh-logs.md#24-분석-절차명령어-문서-skylogis-forensic-2026-12-20-확인)). `04-killchain-howto.md` A절의 확정 킬체인(타임라인·IOC)은 [`master-timeline-ioc.md`](master-timeline-ioc.md)에 옮겼다(2026-12-20). 메모리·디스크 분석 결과는 로컬 증거 보관소에 있으며 이 분석(WBS 4.3)은 완료 전이다.

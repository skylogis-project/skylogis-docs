# 초동대응 · 증거 수집 · Wazuh 로그 상관분석

> **담당:** R-DFIR (증거 수집은 자산 운영자별, 로그 상관분석은 R-DFIR 정·부 공동 — `wbs-schedule.md` §1.4) · **코드:** `dfir/triage/` (통합 예정), `dfir/wazuh-logs/` (`correlation-queries.md`, `sample-alerts/`), 현재 실행본은 `windows-ir-collector/Invoke-IRCollect.ps1`·`linux-ir-collector/collect-ir.sh` · **근거:** `../00-ssot/project-plan.md` §4(4단계)·§5.1, 수집기 커밋·VM 시험 기록(§2.2) · **상태:** 초동·추가 수집물 확보 및 분석 자료 정리, 분석 준비 단계 (기준일 2026-12-14). 사전 시험은 §2.2, 본 수집 진행상황은 §2.3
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
| E1 | `SKY-PC01` | 메모리 | Windows 수집기의 WinPmem 라이브 획득 → `30_memory/memory.raw` 보존. 기존 메모리 포함 스냅샷은 별도 시점 자료로 관리 | 노트북 A 운영자 | Volatility 3 |
| E2 | `SKY-DC01` | 메모리 | Windows 수집기의 WinPmem 라이브 획득 → `30_memory/memory.raw` 보존 | 노트북 A 운영자 | LSASS·PtH 흔적 |
| E3 | `SKY-PC01`, `SKY-DC01` | 네트워크·프로세스 상태 | 메모리 획득 후 Windows 수집기(§2.1)의 `netstat -ano`, `tasklist /v`, `Get-Process` | 노트북 A 운영자 | 수집 명령 자체를 기록 |
| E4 | 웹 EC2 | 휘발성 (선택) | SSM으로 `ps auxf`, `ss -tanp`, `/proc/<pid>/` 요약 | R-AWS | CloudTrail에 방어자 행위로 남음 |
| E5 | 웹 EC2 | 디스크 | `sudo sync` → EBS 스냅샷 → `State == completed` → `chain_of_custody.csv` S3 업로드 | R-AWS | 완료 전 원복 금지 |
| E6 | `SKY-PC01`, `SKY-DC01` | 디스크 | Windows 수집기 또는 KAPE 타깃 수집 (`$MFT`, `$J`, Prefetch, Amcache, EVTX, 레지스트리 하이브, 사용자 폴더). 전체 디스크가 필요하면 VM 종료 후 `.vmdk` 별도 복제 | 노트북 A 운영자 | EZ Tools |
| E7 | `SKY-DB01`, `SKY-API01` | 원본 로그·호스트 자료 | DB는 `db` In-depth로 MariaDB·인증·감사 로그를 확보한다. API는 API 요청·인증·감사 원본 로그와 회전본을 보존한다. | 노트북 A 운영자 | 휘발성 자료는 Initial, API 추가 호스트 자료는 `api` In-depth, 전체 디스크 상태가 필요하면 VM 스냅샷 |
| E8 | `SKY-FW01` | 경계 로그 | `filterlog` 원본, Suricata `eve.json` (인터페이스별), 설정 백업 | 노트북 A 운영자 | |
| E9 | `SKY-SIEM01` | 중앙 로그 | `alerts.json`·`archives.json`과 사건 UTC 구간에 걸치는 회전본 보존. 인덱스 스냅샷 선택 | 노트북 B 운영자 | SIEM 자체 침해·로그 훼손 의심 시 호스트 수집 검토 |
| E10 | AWS S3 | 클라우드 로그 | `alb-access/`, `alb-conn/`, `vpc-flow-web/`, `vpc-flow-gw/`, `r53-query/`, `cloudtrail/` 기간 다운로드 | R-AWS | |
| E11 | 메일 | 피싱 원문 | hMailServer 로그 + 수신 메일 `.eml` + 첨부 `.zip` (격리 보관) | 노트북 A 운영자 | 악성 파일 분석 |
| E12 | 웹 포털·`Finance` 공유 | 변경 파일·파일 서버 로그 | 포털 배포 파일 `skylogis_waybill_form.zip`은 웹에서 확보한다. 결산 파일은 실제 `Finance` 공유에서 복사해 크기·SHA-256을 기록한다. FS 이전 완료 후에는 `SKY-FS01`의 Samba 접근·감사 로그도 보존한다. | R-AWS (Finance는 노트북 A 운영자) | 무결성 분석. 실제 공유 서버와 경로 기록 |

### 2.1 VM 수집기 실행과 산출물

수집기를 실행할 VM의 호스트 PC에서 수집기 저장소를 `git pull --ff-only`로 갱신하고 `git log -1 --oneline`으로 실행할 커밋을 기록한다. 사전 시험 버전은 §2.2, 이후 보완 사항과 본 수집 결과는 §2.3에 있다. VMware에 도구용 `IR-Tools`를 읽기 전용으로, 결과용 `IR-Windows-Evidence`·`IR-Linux-Evidence`를 해당 VM에서 쓰기 가능하게 연결한다. 명령의 `CaseId`/`--case`에는 사건 또는 시험 ID를 넣고 재시험에는 새 ID를 사용한다.

| 자산 | 프로필·모드 | 수집 범위 |
| --- | --- | --- |
| `SKY-PC01` | Windows `PC` | 프로세스·네트워크, EVTX, NTFS 메타데이터, Amcache·Prefetch, 시스템·사용자 하이브 및 사용자별 Thunderbird·Downloads·Documents·Temp |
| `SKY-DC01` | Windows `DC` | 공통 Windows 증거, Directory Service EVTX, hMailServer 로그·메일 저장소. hMailServer의 `LogFolder`·`DataFolder`로 원본 경로 확인. DC의 `Finance` 산출물은 DC가 실제 공유 원본인 동안 유효 |
| `SKY-DB01` | Linux `db` | In-depth로 MariaDB·시스템 원본 로그와 기본 휘발성 상태 확보. 휘발성 자료를 즉시 확보해야 하면 Initial 추가 |
| `SKY-API01` | E7 원본 로그 보존, 필요 시 Linux `api` | API·인증·감사 원본 로그와 회전본 보존. 추가 호스트 자료나 휘발성 자료가 필요한 경우 수집기 실행 |
| `SKY-FS01` | Linux `fs` 및 E12 원본 보존 | Initial과 메모리 획득 후 실제 공유 파일·Samba·시스템 로그 및 설정 별도 보존 |
| `SKY-SIEM01` | E9 중앙 로그 보존 | 원본·회전본 보존. SIEM 자체 침해나 로그 훼손이 의심되면 Linux `siem` 프로필을 별도 검토 |
| `SKY-FW01` | E8 경계 로그 보존 | pfSense·Suricata 로그 및 설정 백업 |

VM별 실행은 [실전 명령서](collector-runbook.md), API·FS·SIEM·FW의 별도 확보는 [실전 명령서 §6](collector-runbook.md#6-원본-파일과-로그-별도-보존), 최초 장비 확인은 [VM별 최종 시험](collector-vm-checklist.md)을 따른다.

Windows는 관리자 64비트 Windows PowerShell 5.1에서 실행한다. 현재 PC·DC 프로필은 수집기 내부에서 메모리를 먼저 획득한다. 스냅샷은 필수 선행 조건이 아니다. 아래 예시는 `SKY-PC01`용이며 DC에서는 `-Profile DC`와 해당 사건 또는 시험 ID를 쓴다. `Test-Path`가 `True`를 반환하면 다음 줄부터 실행한다.

```powershell
$repo = '\\vmware-host\Shared Folders\IR-Tools\windows-ir-collector'
$out = '\\vmware-host\Shared Folders\IR-Windows-Evidence'
Test-Path "$repo\Invoke-IRCollect.ps1"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$repo\Invoke-IRCollect.ps1" -Profile PC -CaseId LAB-PC-002 -Operator tester -OutputPath $out
$LASTEXITCODE
```

Linux는 `/mnt/hgfs`에 공유가 마운트된 Ubuntu 24.04 게스트에서 실행한다. Windows 호스트에서도 저장소의 LF 줄바꿈 설정을 따르는 체크아웃을 공유한다. 아래는 `SKY-DB01`의 In-depth 예시다. Initial을 먼저 실행하지 않아도 된다.

```bash
cd /mnt/hgfs/IR-Tools/linux-ir-collector
sudo bash ./collect-ir.sh --profile db --mode in-depth --memory --days 7 \
  --output-dir /mnt/hgfs/IR-Linux-Evidence --media hgfs \
  --case LAB-DB-FINAL-01-D --operator tester --summary test
echo $?
```

- 두 수집기의 최종 종료 코드는 `0=COMPLETE`, `2=PARTIAL`, `1=FAILED`다. Windows는 콘솔의 `OverallStatus`와 `80_report/summary.txt`·`collection_log.csv`, Linux는 `status.txt`와 압축본 내부 `results.tsv`·`09_logs/required_logs.tsv`를 확인한다. Windows 요약은 해시 생성 전 상태를 담으므로 마지막 콘솔 상태·종료 코드도 함께 확인한다.
- Windows의 `80_report/evidence_hashes.csv`는 수집 사본의 크기와 SHA-256 대장이다. 결과 폴더 전체를 대상으로 준비 호스트에서 `tests/Verify-Evidence.ps1 -Root <결과 폴더>`를 실행한다. MOTW는 `Zone.Identifier`를 별도 파일로 보존하며 `23_scenario_artifacts/scenario_files.csv`의 `SourcePath`·`ZoneIdentifierFile`로 대응한다.
- Linux는 출력 폴더에서 생성된 `.tar.gz.sha256`을 `sha256sum -c`에 넘겨 압축본을 확인한다. 분석 사본으로 압축을 푼 뒤 내부 `SHA256SUMS`와 `evidence.tsv`의 파일 크기·해시를 대조한다. 필수 증거 확보 여부와 해시 일치 여부를 각각 증거 대장에 남긴다.

### 2.2 수집기 수정 및 사전 시험 (2026-12-07)

| 수집기 | 적용 커밋 | 반영 내용 |
| --- | --- | --- |
| Windows `1.2.2-skylogis` | `6193b21`, `29ddea1`, `2783560`, `ffb3b74`, `5755b8c`, `4518261` | PC·DC 프로필 추가. 필수 증거를 원본·사용자별 산출물로 판정하고 전체 종료 상태를 구분. 확인된 시스템 경로와 전체 채널 로그 중심으로 수집. PowerShell 5.1 여유 공간 검사, 정상 빈 ARP 값 및 MOTW 스트림 부재 처리 보완. 긴 MOTW 경로는 짧은 파일명으로 저장하고 개별 오류 후에도 나머지 파일을 수집 |
| Linux `5.2.3` | `ebc432c`, `6a53771`, `8846f5b`, `2904233` | 역할별 필수 로그와 파일 목록·대장 분리. HGFS의 임시 `.fuse_hidden*` 파일을 패키징에서 제외하고 사전 점검한 GNU tar 사용. 상세 조사에서 도구 출처를 항목 단위로 기록. In-depth 기본 후보·상세 목록 한도 10,000개 및 상세 조사 600초 적용. 한도 초과는 `PARTIAL`로 기록 |

| 자산·시험 | 결과 | 확인 근거 |
| --- | --- | --- |
| `SKY-DC01` `LAB-DC-003` (`1.2.1-skylogis`) | `COMPLETE/0`, 필수 증거 확보 | 최종 출력·요약 및 결과 ZIP 대조. 해시 대상 113개 크기·SHA-256 일치, EVTX 13개, 레지스트리·Amcache·MFT, hMailServer 로그·메일 및 Finance 사본 확인. 대상 MOTW 4건은 `ABSENT` |
| `SKY-PC01` `LAB-PC-001` (`1.2.1-skylogis`) | `PARTIAL/2`, 필수 항목 확보 | 결과 ZIP의 해시 대상 531개 일치, Prefetch 185개와 Thunderbird 파일 57개 확인. Thunderbird는 MOTW 폴더 생성 오류로 중단. 미로드 사용자 하이브의 실시간 조회 및 Documents 재분석 지점 제외도 `PARTIAL`로 기록 |
| `SKY-API01` `API-I-03` Initial (`5.2.2`) | `COMPLETE`, 실패 0건, 18초 | 결과 압축본 해시, 내부 42개 해시 및 증거 대장 38건 대조 |
| `SKY-API01` `API-D-001` In-depth (`5.2.2`) | `PARTIAL`, 240초, 실패 2건 | 후보 1,000개 상한·상세 조사 시간 초과 확인. API·인증·감사 필수 로그 확보. 압축본 해시, 내부 88개 해시 및 증거 대장 확보 141건 대조 |
| `SKY-PC01`·`SKY-API01` 수정본 재시험 | 운영자 정상 동작 보고 | 2026-12-07 운영자 응답. 해당 재시험의 종료 코드·산출물·해시 독립 대조는 미확인 |

개발 환경에서 Windows 구문·인코딩과 회귀 검사 144개, Linux 모의 수집·패키징·해시·종료 코드 및 1,101개 파일 상세 목록 시험을 확인했다. 운영자 VM 시험과 별도 기록이다. 당시 DB 개별 프로필 시험은 증빙 확인 대기였으며 이후 본 수집 결과는 §2.3에 기록한다. 실제 MOTW 스트림이 있는 파일의 수집, 대용량 USN·긴 경로·공간 부족의 별도 인수 시험은 증빙 확인 대기다. SIEM 호스트 프로필의 실측 기록도 없으며 이번 본 수집과 최종 시험에서는 E9 중앙 로그 보존을 수행한다.

### 2.3 본 수집 및 분석 준비 진행상황 (2026-12-14)

2026-12-11 초동 수집과 2026-12-12 추가 수집을 수행했다. 분석 입력은 Windows 초동 결과, Linux 초동·원본 보존 결과, PC·DC·DB·FS 추가 자료, SIEM·FW 자료 및 AWS 수집물로 구성한다. 전체 VM 폴더·가상 디스크 백업은 별도로 보관한다. 아래 시각은 원본 획득 기록의 UTC이며, ZIP 다운로드·재압축 시각과 구분한다.

**수집기 보완:** Windows `1.3.0-skylogis`는 WinPmem 메모리 획득, 긴 경로의 짧은 저장 경로 대응 및 검증기 보완을 반영했다(현재 `main`: `6bc3371`). Linux `5.2.8`은 AVML 메모리 획득, 제한 시간·실패 후 나머지 수집 지속, HGFS의 `.fuse_hidden*` 제외와 GNU tar·GNU du 사용을 보완했다(현재 `main`: `74bd9ce`). 이 해시는 문서 갱신 시 확인한 소스 기준이며, 각 획득본의 실행 버전·도구 기록은 해당 산출물을 따른다.

| 구분 | 수행·확보 결과 | 진행상황을 확인한 산출물 |
| --- | --- | --- |
| PC·DC 초동 | PC `2026-12-11T00:16:00Z`, DC `2026-12-11T00:17:11Z` 시작. 각각 5 GiB 메모리와 프로세스·연결 상태, EVTX, NTFS·레지스트리·실행 흔적 및 사용자·메일 자료 확보 | PC `0001_SKY-PC01_20261211T001600Z`의 EVTX 10개, DC `0001_SKY-DC01_20261211T001711Z`의 EVTX 13개·EML 17개. DC 요약은 `COMPLETE/0`. 전일 PC 시험본은 본 수집과 분리 |
| DB 초동 | `2026-12-11T02:00:10Z` 시작, In-depth와 LiME 메모리 확보. 최종 실행 `COMPLETE`, 총 449초 | `0003-D_sky-db01_20261211T020010Z_in-depth_6bhBWX7M`, 메모리 2,146,951,232바이트, 상태·모듈 결과·로그·해시 자료 |
| API 초동·원본 | `2026-12-11T02:04:57Z` Initial 시작, `COMPLETE`, 총 111초. `2026-12-11T02:07:09Z` 원본 보존 시작 | LiME 메모리 4,212,780,960바이트, `api.log`, 인증 로그 현재본·회전본, audit 로그 및 획득 기록. 원본 보존 결과 `COMPLETE` |
| FS 초동·원본 | `2026-12-11T02:05:06Z` Initial 시작, `COMPLETE`, 총 66초. `2026-12-11T02:06:20Z` 원본 보존 시작 | LiME 메모리 1,073,207,360바이트, `/srv/samba/finance`·`downloads` 파일, Samba·시스템 로그, 저널·Samba 설정. 원본 보존 결과 `COMPLETE` |
| PC·DC 추가 수집 | PC `2026-12-12T03:25:36Z`, DC `2026-12-12T03:36:34Z` 시작. PC 7개·DC 10개 EVTX 내보내기 성공, DC hMailServer 로그 6개 복사 | `export-results.txt`, `acquisition.txt`, `hashes.csv`, DC `hmail-copy.txt`. PC 9개·DC 19개 대상 파일의 크기·해시 대조 일치 |
| DB·FS 추가 수집 | DB `2026-12-12T03:44:46Z`, FS 재수집 `2026-12-12T05:13:26Z` 시작. 저널 export와 로그·설정 tar 확보 | DB의 MariaDB·audit·인증·시스템 로그 및 `/etc/mysql`, FS의 Samba·audit·인증·시스템 로그 및 `/etc/samba`. 두 수집본의 저널·tar·gzip 검사 종료 코드 0 |
| SIEM 보존 | `2026-12-11T07:31:54Z`부터 Wazuh 자료 보존, 이후 운영 저널·서비스 상태·rsyslog 설정·syslog 추가 확보 | `archives`·`alerts` 현재본·회전본, Wazuh 설정·룰·디코더·audit-keys 및 운영 로그. 라이브 수집 중 변경 경고는 아래 참고 |
| FW 보존 | `2026-12-11T09:29:00Z`~`2026-12-11T09:29:05Z`, pfSense 웹 화면에서 명령 실행 후 다운로드 | `filter.log`·회전본, 인터페이스별 Suricata EVE·경보, `config.xml`, 네트워크·pf 상태, 해시·종료 기록. tar 종료 코드 0 |
| AWS 자료 인계 | 사건 `IR-20261211-01`의 SSM 휘발성 결과·LiME 메모리·수집기 결과, CloudTrail·VPC Flow·Route 53·ALB 로그, 스냅샷·이미지 획득·이관 기록 확보 | AWS 수집 묶음에 포함된 `verify_local_copy.log`의 수집기 54개 파일 일치 및 이미지 검증 완료 기록. 실제 디스크 이미지는 별도 보관 |

**SIEM 점검 진행:** DB01의 `general.log` 테스트 쿼리가 중앙 `archives.json`에서 실제 DB 에이전트와 해당 `location`으로 수신되는 것을 확인했다. 웹 가시화 룰 `100090`·`100091`은 수정 후 `wazuh-logtest`에서 각각 level 3 매칭을 확인했다. `audit-keys`에는 프로젝트 키 7개를 추가했다. 이는 전체 호스트의 수집 공백 해소나 공격 탐지 룰 전체의 운영 검증 완료를 뜻하지 않는다. 에이전트 ID와 수집 설정의 정본은 [Wazuh 문서](../01-infra/onprem-wazuh-siem.md)다.

**다음 작업:** 확보본의 분석 사본을 기준으로 Windows 메모리·EVTX·NTFS·레지스트리와 Linux·Samba·DB 로그를 분석하고, SIEM·FW·AWS 시각을 연결한다. Linux 메모리는 획득 커널에 맞는 심볼을 준비한다. 분석 방법은 [메모리·디스크 분석](memory-vol3-and-disk-eztools.md), 결과 기록은 [마스터 타임라인·IOC](master-timeline-ioc.md)를 따른다. 현재 단계는 분석 자료 확보·준비이며 사건 원인, 피해 범위 및 분석 보고서의 완성을 판정한 상태가 아니다.

<details>
<summary>수집·보존 과정에서 분석 시 구분할 사항</summary>

- 초기 Linux 실행의 메모리 실패·상세 조사 한도·HGFS 임시 파일 및 GNU 도구 선택 문제로 재수집했다. 최종 `0003` 결과를 기준으로 사용하고 앞선 실패·부분 수집본과 혼합하지 않는다. `COMPLETE`는 수집기 범위의 실행 상태이며 전체 디스크 확보나 분석 성공을 뜻하지 않는다.
- PC의 긴 임시 경로 등 개별 누락·경고는 `collection_log.csv`와 원본 경로 대응 기록으로 구분한다. 이번 목록에 파일이 있다는 사실만으로 모든 사용자 파일의 확보를 판정하지 않는다.
- FS 추가 수집본에는 저널과 로그·설정 tar가 있으나 `SHA256SUMS`와 `boots.txt`는 빈 파일이다. 압축 검사 성공과 파일별 해시 대조 완료를 구분한다.
- SIEM의 `wazuh.tar.gz`는 실행 중인 `archives.json` 변경으로 tar 종료 코드 1을 기록했다. 별도 운영 로그·syslog tar에도 종료 코드 1이 남아 있다. 확보본은 단일 시점의 정지 이미지가 아니며, rsyslog 설정 묶음 자체에는 `/var/log/pfsense-suricata.log` 원문이 없다. 경계 장비 원문은 FW 확보본과 대조한다.
- 호스트 재부팅 이후 추가로 내보낸 로그는 초동 메모리와 획득 시점이 다르다. API는 이후 스냅샷으로 복원했으므로 복원 후 상태를 사건 당시 상태로 사용하지 않는다. 사건 시점 분석에는 복원 전 초동 수집물과 별도 보존 디스크 사본을 사용한다.
- VM 폴더·디스크 백업은 복사하여 별도 보관했고 클라우드 업로드도 수행했다. 업로드 전에 SHA-256을 기록하지 않은 백업은 업로드 성공만으로 원본·원격 사본의 바이트 일치를 판정하지 않는다.

</details>

### 2.4 포렌식 분석 문서 (`skylogis-forensic`, 2026-12-20 확인)

수집물 분석 절차와 결과는 조직의 **비공개** 레포 [`skylogis-forensic`](https://github.com/skylogis-project/skylogis-forensic)에 있다. 아래 링크는 이 레포 접근 권한이 있는 팀원만 열 수 있다. 이 문서는 위치만 적고, 분석 결과 값은 옮기지 않았다.

| 날짜 (커밋) | 문서 | 내용 |
| --- | --- | --- |
| 2026-12-11 | [`docs/01-methodology.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/01-methodology.md), [`docs/02-environment-and-tools.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/02-environment-and-tools.md), [`docs/03-evidence-inventory.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/03-evidence-inventory.md), [`docs/04-report-outline.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/04-report-outline.md) | 분석 원칙, 분석 환경·도구, 증거 패키지 3종·호스트 6대·AWS 로그와 보관·무결성 구조, 보고서 목차와 단계별 증거 매핑 |
| 2026-12-11 | [`analysis/00-runbook.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/00-runbook.md), [`analysis/01-windows.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/01-windows.md), [`analysis/02-linux.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/02-linux.md), [`analysis/03-aws.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/03-aws.md) | 무결성·사본 세팅 런북, Windows(EVTX·레지스트리·실행 흔적·메모리·정적 분석), Linux(트리아지 로그·LiME 메모리), AWS(CloudTrail·ALB·VPC Flow·Route 53·웹 EC2) 분석 명령 |
| 2026-12-12 | [`analysis/04-killchain-howto.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/analysis/04-killchain-howto.md) | 5단계 킬체인 분석 결과(타임라인·IOC)와 단계별 분석 방법. [PR #1](https://github.com/skylogis-project/skylogis-forensic/pull/1)로 2026-12-14 `main`에 병합 |
| 2026-12-14 | [`docs/05-manual-analysis-guide.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/05-manual-analysis-guide.md) (HTML판 포함) | 수동 포렌식 분석 가이드(환경 준비 → 증거 확인 → 로그·아티팩트 분석 → 악성코드 정적 분석 → 타임라인 통합). [PR #1](https://github.com/skylogis-project/skylogis-forensic/pull/1)로 병합 |

- `04-killchain-howto.md`의 타임라인은 UTC로, `05-manual-analysis-guide.md`의 공격 흐름 요약은 KST로 적혀 있고, 일부 세부(암호화 호스트·방식 등)가 두 문서 사이에 다르다. 어느 쪽이 맞는지는 R-DFIR가 원본 증거로 확인한다. 그 전까지 [마스터 타임라인·IOC](master-timeline-ioc.md) 표에는 옮기지 않는다.
- `docs/03-evidence-inventory.md`의 증거 목록 표(증거 ID·SHA-256·수집 시각)는 빈 양식이다. `05-manual-analysis-guide.md` §11.3에 미확인 사항 표가 있다.

## 3. 증거 관리 (Chain of Custody)

- 증거 ID: `EV-<YYYYMMDD>-<자산>-<순번>` (예: `EV-20261216-PC01-001`)
- 대용량 원본(`.vmem`, `.vmdk`, `.raw`, `.pcap`, `.evtx`, `.zip`)은 **Git에 올리지 않는다**(`.gitignore`). 팀 합의 증거 보관소(외장 드라이브 등)에 두고, 레포에는 해시 대장만 둔다.
- 사본에서만 분석한다. 라이브 수집은 확보한 파일의 SHA-256을 수집 직후 대장에 기록하고 분석 전에 사본과 대조한다. 별도로 취득한 원본 이미지는 수집 직후 해시를 기록하고 분석 전에 원본 해시와 사본을 재대조한다. VM·EBS 스냅샷 식별자는 해당 증거 항목에 함께 기록한다.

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

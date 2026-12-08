# 초동대응 수집기 실전 실행 순서

> **담당:** R-DFIR 및 자산별 운영자 · **코드:** `windows-ir-collector/Invoke-IRCollect.ps1`, `linux-ir-collector/collect-ir.sh` · **근거:** [초동대응·증거 수집](triage-and-wazuh-logs.md) §1–3 · **상태:** 시나리오 본 수집용 명령서 (기준일 2026-12-08)

## 바로 실행

Git 갱신은 **Windows 호스트에서 한 번** 한다. 처음이면 [호스트 준비 명령과 공유 연결](collector-vm-checklist.md#1-windows-호스트에서-git-내려받기와-vmware-공유-설정), 준비한 PC라면 [기존 설치 갱신 명령](collector-vm-checklist.md#이미-준비된-노트북-a--기존-설치-갱신)을 사용한다. 준비 후 각 게스트 VM에서 아래 한 줄을 실행한다.

- `SKY-PC01`·`SKY-DC01`은 **Windows 명령**을 각 VM의 관리자 Windows PowerShell 5.1에서 한 번씩 실행한다. PC·DC는 메모리 포함 VMware 스냅샷을 먼저 확보한다.
- `SKY-DB01`·`SKY-API01`·`SKY-FS01`은 **Linux 명령**을 각 VM의 Bash에서 한 번씩 실행한다. [공유가 보이지 않을 때](collector-vm-checklist.md#3-linux-vm-공유와-수집기-점검)

**Windows 실전**

```powershell
& '\\vmware-host\Shared Folders\IR-Tools\windows-ir-collector\Run.cmd'
```

**Linux 실전**

```bash
bash /mnt/hgfs/IR-Tools/linux-ir-collector/run.sh
```

실행 후 사건 ID 입력란에 발급받은 ID를 입력한다. 예를 들어 `IR-20261216-01`을 다섯 VM에 동일하게 사용한다. 수집자명에는 현재 로그인 계정이 자동으로 들어간다. Linux에서 `sudo`가 암호를 물으면 해당 VM의 암호를 입력한다. 같은 VM을 재수집할 때는 `IR-20261216-01-R2`처럼 새 ID를 사용한다.

Linux 기본 실행은 DB In-depth, API 원본 로그와 회전본, FS Samba 공유 파일과 최근 7일 저널 보존이다. DB·API에서 휘발성 자료를 먼저 확보할 때만 다음을 실행한다.

```bash
bash /mnt/hgfs/IR-Tools/linux-ir-collector/run.sh initial
```

API에서 원본 로그 외에 호스트 자료까지 필요하면 다음을 별도로 실행한다.

```bash
bash /mnt/hgfs/IR-Tools/linux-ir-collector/run.sh in-depth
```

`SKY-SIEM01`·`SKY-FW01`은 §6의 별도 로그 보존 절차를 사용한다. 종료 상태, 결과 경로, 해시 대조 결과를 기록한다. Linux 수집기가 만든 압축본 내부의 해시는 §5에서 별도로 대조한다. [최종 시험 명령 전체](collector-vm-checklist.md#시험을-한-줄로-실행)

## 1. VM별 실전 순서

| 호스트 | VM | 실행 순서 |
| --- | --- | --- |
| 노트북 A | `SKY-PC01`, `SKY-DC01` | 메모리 포함 VMware 스냅샷 → 상단 Windows 한 줄 → §5 Windows 검증 |
| 노트북 A | `SKY-DB01` | 상단 Linux 한 줄 → §5 Linux 검증. 휘발성 자료가 필요하면 Initial부터 실행 |
| 노트북 A | `SKY-API01` | 상단 Linux 한 줄로 원본 로그 보존. 추가 호스트 증거는 상단의 `in-depth` 명령 → §5 |
| 노트북 A | `SKY-FS01` | 상단 Linux 한 줄로 Samba 파일·로그 보존 |
| 노트북 B | `SKY-SIEM01` | §6 Wazuh 중앙 로그 보존. SIEM 자체 침해나 로그 훼손이 의심되면 호스트 수집 검토 |
| 노트북 A | `SKY-FW01` | §6 pfSense·Suricata 로그와 설정 보존 |

웹 EC2는 R-AWS가 SSM·EBS로 보존한다. [증거 수집표](triage-and-wazuh-logs.md#2-증거-수집-순서와-방법-휘발성-순)

## 2. 수집 전 준비

1. [VM별 최종 시험](collector-vm-checklist.md)에서 시험한 커밋을 사용한다. [Windows 수집기](https://github.com/fkrdud1125/windows-ir-collector.git)와 [Linux 수집기](https://github.com/fkrdud1125/linux-ir-collector.git)는 노트북 A의 `C:\Initial-Response-Script\IR-Tools`에 있다.
2. 수집 지시가 오면 해당 VM에 필요한 공유만 연결한다. `IR-Tools`는 읽기 전용, `IR-Windows-Evidence`·`IR-Linux-Evidence`는 해당 VM에서 쓰기 가능으로 연결한다. Linux 공유가 안 보이면 [최종 시험 §3](collector-vm-checklist.md#3-linux-vm-공유와-수집기-점검)의 마운트 블록을 실행한다.
3. 발급받은 사건 ID와 사건 시작·종료 UTC를 준비한다. 별도 보존 절차에서 요청하는 수집자명도 기록한다. 같은 사건 ID를 여러 VM에서 사용한다. 같은 VM의 같은 모드를 재수집할 때는 사건 ID에 `-R2` 등을 붙이고 증거 대장에 원래 사건 ID와 재수집 ID를 함께 남긴다.
4. PC·DC는 격리·복구 전에 메모리를 포함한 VMware 스냅샷부터 확보한다. 스냅샷 ID와 획득 UTC를 기록하고 상단 Windows 한 줄을 실행한다. 별도 메모리·디스크 획득은 [증거 수집표 E1·E2·E6](triage-and-wazuh-logs.md#2-증거-수집-순서와-방법-휘발성-순)를 따른다.

## 3. Windows VM | SKY-PC01·SKY-DC01

Windows 한 줄 실행을 수동 재현할 때 사용하는 블록이다. **VM 안**의 관리자 64비트 Windows PowerShell 5.1에서 실행하고 사건 ID와 수집자명을 입력한다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $repo = '\\vmware-host\Shared Folders\IR-Tools\windows-ir-collector'
    $out = '\\vmware-host\Shared Folders\IR-Windows-Evidence'
    $ps51 = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    $kind = switch ($env:COMPUTERNAME) {
        'SKY-PC01' { 'PC' }
        'SKY-DC01' { 'DC' }
        default { throw "대상 VM 이름을 확인하세요. 현재 $env:COMPUTERNAME" }
    }
    if ($PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1 -or -not [Environment]::Is64BitProcess) {
        throw '관리자 64비트 Windows PowerShell 5.1에서 실행하세요.'
    }
    if (-not (Test-Path -LiteralPath "$repo\Invoke-IRCollect.ps1" -PathType Leaf) -or
        -not (Test-Path -LiteralPath "$repo\tools\bin\RawCopy64.exe" -PathType Leaf) -or
        -not (Test-Path -LiteralPath $out -PathType Container)) {
        throw 'VMware 공유 두 개와 RawCopy를 확인하세요. 최종 시험 §1~2를 참고하세요.'
    }
    $caseId = Read-Host '발급받은 사건 ID 또는 재수집 ID'
    $operator = Read-Host '수집자명'
    if ($caseId -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,63}$' -or [string]::IsNullOrWhiteSpace($operator)) {
        throw 'ID는 영문·숫자로 시작하는 영문·숫자·하이픈 1~64자, 수집자명은 필수입니다.'
    }
    $pattern = "${caseId}_${env:COMPUTERNAME}_*"
    if (Get-ChildItem -LiteralPath $out -Directory -Filter $pattern) {
        throw '같은 VM의 실행 ID가 이미 있습니다. 재수집 ID를 사용하세요.'
    }

    & $ps51 -NoLogo -NoProfile -ExecutionPolicy Bypass -File "$repo\Invoke-IRCollect.ps1" -Profile $kind -CaseId $caseId -Operator $operator -OutputPath $out
    $rc = $LASTEXITCODE
    "collector_exit=$rc"
    "run_id=$caseId"
    $r = @(Get-ChildItem -LiteralPath $out -Directory -Filter $pattern)
    if ($r.Count -gt 1) { throw "동일 실행 ID의 결과가 여러 건입니다." }
    if ($r.Count -eq 1) {
        $r = $r[0]
        "result_dir=$($r.FullName)"
        $summary = Join-Path $r.FullName '80_report\summary.txt'
        if (Test-Path -LiteralPath $summary) { Get-Content -LiteralPath $summary }
    }
    if ($rc -notin 0,2) { Write-Warning '콘솔 오류와 남은 결과를 보존하세요.' }
}
```

`OverallStatus`, `collector_exit`, `run_id`, `result_dir`를 기록한다. `summary.txt`에서 `MISSING`·`REVIEW`를 확인하고 §5에서 `run_id`로 해시를 검증한다.

## 4. Linux VM | SKY-DB01·SKY-API01

Linux 한 줄 실행의 호스트 수집 부분을 수동으로 재현할 때 사용하는 블록이다. **VM 안**의 Ubuntu Bash에서 실행한다. DB는 `db`, API는 `api`를 자동 선택한다. 사건 ID·수집자명을 입력하고, 모드 질문에서 **Enter**를 누르면 In-depth, **i**를 입력하면 Initial을 실행한다. 두 모드가 필요하면 Initial 결과를 확인한 뒤 같은 블록으로 In-depth를 실행한다. 사건 ID는 동일하게 입력할 수 있다.

```bash
(
    kit=/mnt/hgfs/IR-Tools/linux-ir-collector
    out=/mnt/hgfs/IR-Linux-Evidence
    host=$(hostname) || exit 1
    case "$(printf '%s' "${host%%.*}" | tr '[:upper:]' '[:lower:]')" in
        sky-db01|skydb01|skydb) role=db ;;
        sky-api01|skyapi01|skyapi) role=api ;;
        *) printf 'DB 또는 API VM에서 실행하세요. 현재 %s\n' "$host" >&2; exit 1 ;;
    esac
    [[ -r "$kit/collect-ir.sh" && -d "$out" ]] ||
        { echo 'IR-Tools와 IR-Linux-Evidence의 마운트를 확인하세요.' >&2; exit 1; }
    case "$(findmnt -n -o FSTYPE -T "$out")" in
        fuse.vmhgfs-fuse|vmhgfs-fuse|vmhgfs|hgfs) ;;
        *) echo '결과 경로가 HGFS에 없습니다.' >&2; exit 1 ;;
    esac
    read -r -p '사건 ID 또는 재수집 ID: ' case_id
    read -r -p '수집자명: ' operator
    read -r -p '모드 (Enter=In-depth, i=Initial): ' choice
    [[ $case_id =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,59}$ && $operator =~ [^[:space:]] ]] ||
        { echo 'ID는 영문·숫자로 시작하는 영문·숫자·하이픈 1~60자이며 수집자명은 필수입니다.' >&2; exit 1; }
    case "$choice" in
        ''|[dD]) mode=in-depth; run_id="$case_id-D" ;;
        [iI]) mode=initial; run_id="$case_id-I" ;;
        *) echo 'Enter 또는 i를 입력하세요.' >&2; exit 1 ;;
    esac

    host=${host//[^a-zA-Z0-9_.-]/_}
    host=${host:0:63}
    shopt -s nullglob
    existing=("$out/${run_id}_${host}_"*)
    (( ${#existing[@]} == 0 )) ||
        { echo '같은 VM의 실행 ID가 이미 있습니다. 재수집 ID를 사용하세요.' >&2; exit 1; }

    sudo bash "$kit/collect-ir.sh" --profile "$role" --mode "$mode" --no-memdump --days 7 \
        --output-dir "$out" --media hgfs --case "$run_id" --operator "$operator" --summary 'SkyLogis incident collection'
    rc=$?
    printf 'collector_exit=%s\nrun_id=%s\nsource_host=%s\n' "$rc" "$run_id" "$host"
    result=("$out/${run_id}_${host}_"*)
    if [[ ${#result[@]} -eq 1 && -f ${result[0]}/status.txt ]]; then
        printf 'result_dir=%s\n' "${result[0]}"
        cat -- "${result[0]}/status.txt"
    fi
    exit "$rc"
)
```

In-depth는 기본 시스템·프로세스·연결 상태와 원본 서비스·시스템 로그를 함께 확보한다. `--days 7`은 최근 파일과 파생 조회 범위다. 원본 로그 수집에는 회전본도 포함된다. 두 모드 모두 메모리를 제외한다.

## 5. 결과 확인과 인수인계

실행 ID를 기준으로 결과를 찾는다. 생성된 폴더 전체 이름이나 압축 파일명을 입력할 필요가 없다.

### Windows | 호스트에서 파일 크기·SHA-256 대조

수집 VM을 실행한 **Windows 호스트**의 PowerShell에 붙여넣는다. 출력된 `run_id`와 수집한 VM 이름만 입력한다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $base = 'C:\Initial-Response-Script'
    $caseId = Read-Host '출력된 case_id 또는 run_id'
    $vm = Read-Host '수집한 VM 이름 (SKY-PC01 또는 SKY-DC01)'
    if ($caseId -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,63}$' -or $vm -notin 'SKY-PC01','SKY-DC01') {
        throw '실행 ID와 VM 이름을 확인하세요.'
    }
    $r = @(Get-ChildItem -LiteralPath "$base\IR-Windows-Evidence" -Directory -Filter "${caseId}_${vm}_*")
    if ($r.Count -ne 1) { throw "실행 ID와 VM에 맞는 결과 폴더가 $($r.Count)개입니다." }
    Get-FileHash -LiteralPath (Join-Path $r[0].FullName '80_report\evidence_hashes.csv') -Algorithm SHA256
    $ps51 = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    & $ps51 -NoLogo -NoProfile -ExecutionPolicy Bypass -File "$base\IR-Tools\windows-ir-collector\tests\Verify-Evidence.ps1" -Root $r[0].FullName
    "verify_exit=$LASTEXITCODE"
}
```

### Linux | 압축본과 내부 파일의 SHA-256 대조

`IR-Linux-Evidence`를 연결한 검증용 Ubuntu의 Bash에 붙여넣는다. 수집 때 출력된 `run_id`와 `source_host`를 입력한다. 압축 해제는 검증 VM의 임시 폴더를 사용한다.

```bash
(
    set -e
    ir_out=/mnt/hgfs/IR-Linux-Evidence
    read -r -p '출력된 run_id (-I 또는 -D 포함): ' run_case
    read -r -p '출력된 source_host: ' source_host
    [[ $run_case =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,63}$ &&
       $source_host =~ ^[A-Za-z0-9][A-Za-z0-9_.-]{0,62}$ ]] ||
      { echo '실행 ID와 호스트명을 확인하세요.' >&2; exit 1; }
    shopt -s nullglob
    dirs=("$ir_out/${run_case}_${source_host}_"*)
    [[ ${#dirs[@]} -eq 1 && -d ${dirs[0]} ]] || { echo '실행 결과를 한 건으로 찾지 못했습니다.' >&2; exit 1; }
    cd -- "${dirs[0]}"
    cat status.txt
    sums=(*.tar.gz.sha256)
    [[ ${#sums[@]} -eq 1 ]] || { echo '압축본 체크섬 파일이 없거나 여러 개입니다.' >&2; exit 1; }
    cat -- "${sums[0]}"
    sha256sum --strict -c -- "${sums[0]}"
    verify_dir=$(mktemp -d)
    printf '검증 사본: %s\n' "$verify_dir"
    tar -xzf "${sums[0]%.sha256}" -C "$verify_dir"
    cd -- "$verify_dir"
    sha256sum --strict -c SHA256SUMS
    cat case.txt collection.txt
    awk -F '\t' 'NR == 1 || $3 == "failed" || $3 == "partial" || $3 == "timeout"' results.tsv
    if [[ -f 09_logs/required_logs.tsv ]]; then cat 09_logs/required_logs.tsv; fi
)
```

- **0 / COMPLETE**이면 필수 결과와 해시를 확인한다. **2 / PARTIAL**이면 확보분을 보존하고 누락·시간 초과·상한과 재수집 필요성을 기록한다. **1 / FAILED** 또는 중단이면 오류와 부분 폴더를 보존한다.
- Windows는 콘솔 상태와 **80_report/summary.txt**, Linux는 압축본 밖 **status.txt**를 확인한다. Linux In-depth는 **09_logs/required_logs.tsv**에서 필수 로그를 확인한다. 수집 상태와 해시 대조 결과를 각각 기록한다.
- 사건 ID, 실행 ID, 호스트, 수집자·UTC, 종료 상태, 산출물 위치와 매니페스트·압축본 해시를 증거 대장에 남긴다. 메모나 화면 기록은 해시된 결과 폴더 밖에 보관한다. 보존본을 이관한 뒤 공유를 분리하고 분석은 검증 사본에서 시작한다.

## 6. 원본 파일과 로그 별도 보존

### SKY-API01 · SKY-FS01 · SKY-SIEM01

해당 **VM 안**에서 [최종 시험 §3](collector-vm-checklist.md#3-linux-vm-공유와-수집기-점검)의 마운트 블록을 실행한 뒤 아래 블록을 붙여넣는다. 호스트명으로 대상을 선택한다. 사건 ID와 수집자명을 입력한다. FS에서만 사건 시작·종료 UTC(예: `2026-12-16T02:00:00Z`)도 입력한다.

| VM | 확보 대상 |
| --- | --- |
| `SKY-API01` | `/home/skyapi/skylogis-api/logs/api.log`, `/var/log/auth.log`, `/var/log/audit/audit.log` 및 회전본 |
| `SKY-FS01` | 실제 Samba `Finance`·`Downloads` 경로, Samba 로그·syslog, 사건 구간 systemd 저널 |
| `SKY-SIEM01` | `/var/ossec/logs/alerts/alerts.json`, `/var/ossec/logs/archives/archives.json` 및 두 폴더의 JSON 회전본 |

현재 공유 용량을 확인한다. 원본 로그와 회전본은 그대로 보존하고 기간 필터링은 사본에서 한다. FS가 아직 이전 전이면 현재 서비스 중인 공유에서 증거를 확보하고 증거 대장에 실제 서버를 기록한다. [파일 서버 구성](../01-infra/onprem-fileserver-sky-fs01.md)

```bash
(
    set -eu
    out=/mnt/hgfs/IR-Linux-Evidence
    case "$(hostname -s | tr '[:upper:]' '[:lower:]')" in
        sky-api01|skyapi01|skyapi) vm=SKY-API01 ;;
        sky-fs01|skyfs01|skyfs) vm=SKY-FS01 ;;
        sky-siem01|skysiem01|skysiem) vm=SKY-SIEM01 ;;
        *) echo 'API·FS·SIEM VM에서 실행하세요.' >&2; exit 1 ;;
    esac
    case "$(findmnt -n -o FSTYPE -T "$out")" in
        fuse.vmhgfs-fuse|vmhgfs-fuse|vmhgfs|hgfs) ;;
        *) echo 'IR-Linux-Evidence를 먼저 연결하세요.' >&2; exit 1 ;;
    esac
    df -h -- "$out"
    read -r -p '사건 ID 또는 시험 ID: ' case_id
    read -r -p '수집자명: ' operator
    [[ $case_id =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,59}$ && $operator =~ [^[:space:]] ]] ||
        { echo 'ID는 영문·숫자로 시작하는 영문·숫자·하이픈 1~60자이며 수집자명은 필수입니다.' >&2; exit 1; }
    from= to=
    if [[ $vm == SKY-FS01 ]]; then
        read -r -p '사건 시작 UTC (YYYY-MM-DDTHH:MM:SSZ): ' from
        read -r -p '사건 종료 UTC (YYYY-MM-DDTHH:MM:SSZ): ' to
        iso='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
        [[ $from =~ $iso && $to =~ $iso ]] || { echo 'UTC 입력 형식을 확인하세요.' >&2; exit 1; }
        start_epoch=$(date -d "$from" +%s)
        end_epoch=$(date -d "$to" +%s)
        (( start_epoch <= end_epoch )) || { echo '종료 UTC가 시작 UTC보다 빠릅니다.' >&2; exit 1; }
    fi
    stamp=$(date -u +%Y%m%dT%H%M%SZ)
    dir=$(mktemp -d "$out/${case_id}_${vm}_${stamp}_originals_XXXXXXXX")
    printf 'result_dir=%s\n' "$dir"
    cd -- "$dir"
    printf 'case=%s\nasset=%s\noperator=%s\nutc=%s\njournal_from=%s\njournal_to=%s\n' \
        "$case_id" "$vm" "$operator" "$stamp" "$from" "$to" > acquisition.txt

    sudo bash -s -- "$vm" > sources.nul 2> sources.stderr <<'SOURCES'
set -eu
cd /
shopt -s nullglob
case "$1" in
    SKY-API01)
        for log in home/skyapi/skylogis-api/logs/api.log var/log/auth.log var/log/audit/audit.log; do
            [[ -f $log ]] || printf '원본 없음: /%s\n' "$log" >&2
            for file in "$log"*; do
                [[ ! -f $file ]] || printf '%s\0' "$file"
            done
        done ;;
    SKY-SIEM01)
        for log in var/ossec/logs/alerts/alerts.json var/ossec/logs/archives/archives.json; do
            [[ -f $log ]] || printf '원본 없음: /%s\n' "$log" >&2
        done
        find var/ossec/logs/alerts var/ossec/logs/archives -type f \( -name '*.json' -o -name '*.json.gz' \) -print0 ;;
    SKY-FS01)
        for share in Finance Downloads; do
            path=$(testparm -s --section-name="$share" --parameter-name=path)
            [[ $path == /* && $path != / && -d $path ]] ||
                { printf 'Samba 공유 경로 확인 실패: %s\n' "$share" >&2; exit 1; }
            printf '%s\0' "${path#/}"
        done
        for path in var/log/samba var/log/syslog*; do
            [[ ! -e $path ]] || printf '%s\0' "$path"
        done ;;
esac
SOURCES

    if [[ -s sources.stderr ]]; then cat sources.stderr >&2; fi
    [[ -s sources.nul ]] || { echo '보존 대상 파일이나 폴더를 찾지 못했습니다.' >&2; exit 1; }
    tr '\0' '\n' < sources.nul > sources.txt
    files=(acquisition.txt sources.nul sources.txt sources.stderr)
    if [[ $vm == SKY-FS01 ]]; then
        sudo testparm -s > samba-config.txt
        sudo journalctl --utc --no-pager -o short-iso-precise --since "@$start_epoch" --until "@$end_epoch" > journal.txt
        files+=(samba-config.txt journal.txt)
    fi
    tar_rc=0
    sudo tar -C / -czf - --null -T - < sources.nul > originals.tar.gz 2> tar.stderr || tar_rc=$?
    printf 'tar_exit=%s\n' "$tar_rc" | tee -a acquisition.txt
    sha256sum -- "${files[@]}" originals.tar.gz tar.stderr > SHA256SUMS
    sha256sum --strict -c SHA256SUMS
    if (( tar_rc != 0 )); then
        cat tar.stderr >&2
        echo '남은 확보분을 보존하고 오류·누락을 기록하세요.' >&2
        exit "$tar_rc"
    fi
    tar -tzf originals.tar.gz > /dev/null
)
```

`sources.txt`와 `sources.stderr`에서 표의 필수 원본을 확인한다. 필수 로그가 누락되면 압축과 해시가 성공했어도 누락으로 기록한다. FS에서는 `samba-config.txt`의 경로를 확인하고 `journal.txt`와 Samba 로그의 대상 시각을 대조한다. 전체 파일 시스템 상태가 필요하다면 VM 스냅샷도 보존한다.

### SKY-FW01

1. pfSense **VM 콘솔의 Shell**에서 원본 로그 위치와 시간을 확인한다.

```sh
date -u '+%Y-%m-%dT%H:%M:%SZ'
ls -l /var/log/filter.log*
find /var/log/suricata -type f -name 'eve.json*' -print
```

2. `filter.log`와 인터페이스별 `eve.json` 및 해당 회전본을 현장에서 승인한 경로로 반출한다. FW 로그의 호스트 반출 경로는 프로젝트 문서에 확정된 값이 없다. EVE 파일이 안 보이면 Suricata의 EVE 출력 설정과 Wazuh 중앙 수신본을 확인한다. 확보한 원본 파일과 중앙 수신본은 출처를 구분해 기록한다. [pfSense·Suricata 운영 문서](../01-infra/onprem-pfsense-suricata.md)
3. pfSense 웹 관리 화면의 **Diagnostics → Backup & Restore**에서 설정 백업을 내려받는다.
4. 아래를 **Windows 호스트** PowerShell에서 실행한다. 열린 사건 폴더로 로그와 설정 백업을 복사한 뒤 PowerShell 창에서 Enter를 누른다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $id = Read-Host '사건 ID 또는 시험 ID'
    if ($id -notmatch '^[A-Za-z0-9][A-Za-z0-9-]{0,63}$') { throw '실행 ID를 확인하세요.' }
    $dest = "C:\Initial-Response-Script\IR-Linux-Evidence\${id}_SKY-FW01"
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    $manifest = "$dest\sha256.csv"
    if (Test-Path -LiteralPath $manifest) { throw '이미 해시 대장이 있습니다. 재수집 ID를 사용하세요.' }
    Invoke-Item -LiteralPath $dest
    Read-Host '로그와 설정 백업을 복사한 뒤 Enter' | Out-Null
    $files = @(Get-ChildItem -LiteralPath $dest -Recurse -File)
    if ($files.Count -eq 0) { throw '사건 폴더에 복사된 파일이 없습니다.' }
    $files | Get-FileHash -Algorithm SHA256 | Export-Csv -LiteralPath $manifest -Encoding UTF8 -NoTypeInformation
    Import-Csv -LiteralPath $manifest | Format-Table -AutoSize
}
```

별도 확보분도 사건 ID, 자산, 원본 경로, 로그 대상 기간, 수집 UTC, SHA-256과 보관 위치를 증거 대장에 기록한다.

# 초동대응 수집기 VM별 최종 시험

> **담당:** R-DFIR 및 자산별 운영자 · **코드:** `windows-ir-collector/Invoke-IRCollect.ps1`, `linux-ir-collector/collect-ir.sh` · **근거:** [사전 시험 기록](triage-and-wazuh-logs.md#22-수집기-수정-및-사전-시험-2026-12-07), 각 수집기의 인수 시험 문서 · **상태:** VM별 최종 시험 절차 (기준일 2026-12-08)

## 시험을 한 줄로 실행

먼저 **노트북 A의 Windows 호스트**에서 §1의 Git 갱신과 공유 설정을 한 번 한다. 아래 명령은 각 **게스트 VM 안에서** 한 번씩 실행한다. 시험 ID와 로그인 계정은 자동으로 정한다. 재시험에도 같은 명령을 쓴다.

| VM | 실행할 곳 | 시험 전 확인 |
| --- | --- | --- |
| `SKY-PC01` | 아래 Windows 명령 · 관리자 PowerShell | §2의 공유·RawCopy 확인과 메모리 포함 스냅샷 |
| `SKY-DC01` | 아래 Windows 명령 · 관리자 PowerShell | §2의 공유·RawCopy 확인과 메모리 포함 스냅샷 |
| `SKY-DB01` | 아래 Linux 명령 · Bash | §3의 공유 마운트와 도구 점검 |
| `SKY-API01` | 아래 Linux 명령 · Bash | §3의 공유 마운트와 도구 점검 |
| `SKY-FS01` | 아래 Linux 명령 · Bash | §3의 공유 마운트와 실제 Samba 공유 준비 |
| `SKY-SIEM01` | §4 Wazuh 로그 보존 시험 | 노트북 B의 결과 공유 연결 |
| `SKY-FW01` | §4 방화벽 로그·설정 보존 시험 | pfSense 콘솔과 웹 관리 화면 |

**Windows PC·DC 시험**은 아래 한 줄을 그대로 입력한다. 닫는 작은따옴표 뒤에 공백 한 칸과 `-Test`가 온다.

```powershell
& '\\vmware-host\Shared Folders\IR-Tools\windows-ir-collector\Run.cmd' -Test
```

**Linux DB·API·FS 시험**은 아래 한 줄을 그대로 입력한다. `run.sh` 뒤에 공백 한 칸과 `test`가 온다.

```bash
bash /mnt/hgfs/IR-Tools/linux-ir-collector/run.sh test
```

DB는 Initial·In-depth, API는 원본 로그 보존과 두 수집 모드, FS는 파일·로그 보존을 시험한다. 출력된 상태·결과 경로·해시를 §5에 기록한다. §2·§3의 긴 수집 블록은 수동 재현용이다. [실전 실행 명령](collector-runbook.md#바로-실행)

## 1. Windows 호스트에서 Git 내려받기와 VMware 공유 설정

### 노트북 A | PowerShell에 한 번 붙여넣기

VM 밖의 **Windows 호스트**에서 실행한다. 처음이면 두 저장소를 clone하고 기존 체크아웃이면 `main`을 fast-forward로 갱신한다. Windows `341398e`와 Linux `c7572b4`가 포함된 커밋을 받는다. 출력된 커밋 두 개와 RawCopy의 `Match=True` 및 `rawcopy_verify_exit=0`을 기록한다. Git이 설치돼 있어야 한다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $base = 'C:\Initial-Response-Script'
    $root = "$base\IR-Tools"
    Get-Command git -ErrorAction Stop | Out-Null
    New-Item -ItemType Directory -Force -Path $root,"$base\IR-Windows-Evidence","$base\IR-Linux-Evidence" | Out-Null
    $kits = @(
        @{ Name = 'windows-ir-collector'; Url = 'https://github.com/fkrdud1125/windows-ir-collector.git'; Minimum = '341398e' }
        @{ Name = 'linux-ir-collector'; Url = 'https://github.com/fkrdud1125/linux-ir-collector.git'; Minimum = 'c7572b4' }
    )

    foreach ($item in $kits) {
        $name = $item.Name
        $kit = Join-Path $root $name
        if (Test-Path -LiteralPath "$kit\.git") {
            $origin = git -C $kit remote get-url origin
            if ($LASTEXITCODE -ne 0) { throw "$name origin을 읽지 못했습니다." }
            $originRepo = $origin.TrimEnd('/') -replace '^git@github\.com:', 'https://github.com/' -replace '\.git$', ''
            if ($originRepo -ne ($item.Url -replace '\.git$', '')) { throw "$name 원격 주소를 확인하세요. 현재 $origin" }
            $branch = git -C $kit branch --show-current
            if ($LASTEXITCODE -ne 0 -or $branch -ne 'main') { throw "$name 브랜치를 확인하세요. 현재 $branch" }
            $changes = git -C $kit status --porcelain --untracked-files=no
            if ($LASTEXITCODE -ne 0 -or $changes) {
                git -C $kit status --short
                throw "$name 로컬 수정이 있습니다. 내용을 보존하고 추적 파일 상태를 정리한 뒤 재실행하세요."
            }
            git -c core.autocrlf=false -C $kit pull --ff-only origin main
        } elseif (Test-Path -LiteralPath $kit) {
            throw "$kit 폴더가 이미 있습니다. 기존 파일을 보존한 뒤 Git 체크아웃을 준비하세요."
        } else {
            git -c core.autocrlf=false clone --branch main -- $item.Url $kit
        }
        if ($LASTEXITCODE -ne 0) { throw "$name Git 준비 실패." }
        git -C $kit merge-base --is-ancestor $item.Minimum HEAD
        if ($LASTEXITCODE -ne 0) { throw "$name 에 필수 수정 커밋 $($item.Minimum)이 없습니다." }
        $commit = git -C $kit rev-parse HEAD
        if ($LASTEXITCODE -ne 0) { throw "$name 커밋을 확인하지 못했습니다." }
        "$name $commit"
    }

    $launchers = @("$root\windows-ir-collector\Run.cmd", "$root\windows-ir-collector\Run.ps1",
                   "$root\linux-ir-collector\run.sh", "$root\linux-ir-collector\modules\skylogis-originals.sh")
    foreach ($launcher in $launchers) {
        if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
            throw "실행 파일이 포함된 커밋을 받아야 합니다. 파일 없음 $launcher"
        }
    }

    $ps51 = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    $setup = "$root\windows-ir-collector\tools\Get-Tools.ps1"
    & $ps51 -NoLogo -NoProfile -ExecutionPolicy Bypass -File $setup -Name RawCopy
    if ($LASTEXITCODE -ne 0) { throw 'RawCopy 준비 실패.' }
    & $ps51 -NoLogo -NoProfile -ExecutionPolicy Bypass -File $setup -Name RawCopy -VerifyOnly
    $rc = $LASTEXITCODE
    "rawcopy_verify_exit=$rc"
    if ($rc -ne 0) { throw 'RawCopy 해시 확인 실패.' }
    Get-PSDrive -Name C | Select-Object Name,Used,Free
}
```

Git의 변경 파일 경고가 나오면 출력된 `git status`에서 로컬 수정본을 확인하고 보존한다. 이후 같은 폴더에서 다시 준비할 수 있다.

### 이미 준비된 노트북 A | 기존 설치 갱신

두 저장소의 clone, RawCopy 준비, VMware 공유 설정을 마친 경우에는 **Windows 호스트 PowerShell**에서 아래 두 줄로 갱신한다. 그다음 VM 안에서 상단의 시험 명령을 쓴다.

```powershell
git -C 'C:\Initial-Response-Script\IR-Tools\windows-ir-collector' pull --ff-only
git -C 'C:\Initial-Response-Script\IR-Tools\linux-ir-collector' pull --ff-only
```

### 노트북 B | Wazuh 결과를 보존할 폴더 생성

**노트북 B의 Windows 호스트** PowerShell에서 실행한다. Wazuh 중앙 로그 파일 보존에 필요한 결과 공유만 연결한다.

```powershell
New-Item -ItemType Directory -Force -Path 'C:\Initial-Response-Script\IR-Linux-Evidence' | Out-Null
Get-PSDrive -Name C | Select-Object Name,Used,Free
```

### 각 VM의 VMware 공유 설정

VMware에서 해당 VM의 **Settings → Options → Shared Folders**를 열고 **Always enabled → Add**를 선택한다. 아래 **호스트 경로**와 **공유 이름**을 그대로 넣고 **Enable this share**를 켠다. 기존 공유가 있으면 이름과 경로를 확인한다.

| VMware 호스트 | 연결할 VM | 호스트 경로 | 공유 이름 | Read-only |
| --- | --- | --- | --- | --- |
| 노트북 A | PC·DC·DB·API·FS | `C:\Initial-Response-Script\IR-Tools` | `IR-Tools` | 체크 |
| 노트북 A | PC·DC | `C:\Initial-Response-Script\IR-Windows-Evidence` | `IR-Windows-Evidence` | 해제 |
| 노트북 A | DB·API·FS | `C:\Initial-Response-Script\IR-Linux-Evidence` | `IR-Linux-Evidence` | 해제 |
| 노트북 B | SIEM | `C:\Initial-Response-Script\IR-Linux-Evidence` | `IR-Linux-Evidence` | 해제 |

PC·DC에서는 `\\vmware-host\Shared Folders`, Ubuntu에서는 `/mnt/hgfs` 아래에 위 이름이 나타난다. 저장 매체의 여유 공간과 4 GiB 초과 파일 지원을 확인한다. 정상 VM 또는 시험 복제본에서 실행한다.

## 2. Windows VM 공유와 수집기 점검

PC와 DC에서 각각 **관리자 64비트 Windows PowerShell 5.1**을 열어 실행한다. PC는 **SKY-PC01 / 19045 / ProductType 1**, DC는 **SKY-DC01 / 20348 / ProductType 2**다. 세 경로 검사가 모두 **True**여야 한다.

```powershell
hostname
(Get-Date).ToUniversalTime().ToString('o')
$PSVersionTable.PSVersion
[Environment]::Is64BitProcess
Get-CimInstance Win32_OperatingSystem | Select-Object Caption,BuildNumber,ProductType
$repo = '\\vmware-host\Shared Folders\IR-Tools\windows-ir-collector'
$out = '\\vmware-host\Shared Folders\IR-Windows-Evidence'
Test-Path -LiteralPath "$repo\Invoke-IRCollect.ps1" -PathType Leaf
Test-Path -LiteralPath "$repo\tools\bin\RawCopy64.exe" -PathType Leaf
Test-Path -LiteralPath $out -PathType Container
```

**False**, **-196608** 또는 파일을 찾을 수 없다는 메시지가 뜨면 UNC 맨 앞의 역슬래시 두 개와 VMware 공유 이름을 확인한다. 수집에는 VM에 기본 설치된 Windows PowerShell 5.1을 사용한다. 그룹 정책이 막으면 팀에서 승인한 서명·실행 경로를 확인한다.

1. 메모리 포함 VMware 스냅샷을 확보한다. 상단의 Windows 시험 한 줄을 실행한다. 개별 수집·결과 조회를 수동 재현할 때 아래 블록을 관리자 창에서 사용한다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $repo = '\\vmware-host\Shared Folders\IR-Tools\windows-ir-collector'
    $out = '\\vmware-host\Shared Folders\IR-Windows-Evidence'
    $ps51 = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    $kind = switch ($env:COMPUTERNAME) {
        'SKY-PC01' { 'PC' }
        'SKY-DC01' { 'DC' }
        default { throw "대상 VM을 확인하세요. 현재 $env:COMPUTERNAME" }
    }
    if ($PSVersionTable.PSVersion.ToString() -notlike '5.1.*' -or -not [Environment]::Is64BitProcess) {
        throw '관리자 64비트 Windows PowerShell 5.1에서 실행하세요.'
    }
    foreach ($file in @("$repo\Invoke-IRCollect.ps1","$repo\tools\bin\RawCopy64.exe")) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "필수 파일 없음 $file" }
    }
    if (-not (Test-Path -LiteralPath $out -PathType Container)) { throw "결과 공유 없음 $out" }
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
    $id = "LAB-$kind-FINAL-$stamp"

    & $ps51 -NoLogo -NoProfile -ExecutionPolicy Bypass -File "$repo\Invoke-IRCollect.ps1" -Profile $kind -CaseId $id -Operator tester -OutputPath $out
    $rc = $LASTEXITCODE
    "collector_exit=$rc"
    "run_id=$id"
    $result = @(Get-ChildItem -LiteralPath $out -Directory -Filter "${id}_${env:COMPUTERNAME}_*")
    if ($result.Count -ne 1) { throw "시험 결과를 한 건으로 찾지 못했습니다. 발견 $($result.Count)건." }
    $root = $result[0].FullName
    "result_dir=$root"
    Get-Content -LiteralPath "$root\80_report\summary.txt"
    Import-Csv -LiteralPath "$root\80_report\acquisition.csv" |
        Where-Object {$_.Method -eq 'RawCopy'} | Select-Object SourcePath,OutputFile,Method,Status
    Get-ChildItem -LiteralPath "$root\21_ntfs_registry" -Recurse -File |
        Where-Object {$_.Name -in 'MFT.bin','UsnJrnl_J.bin','UsnJrnl_Max.bin','LogFile.bin','Secure_SDS.bin'} |
        Select-Object Name,Length,FullName
    $evtx = Get-ChildItem -LiteralPath "$root\20_event_autorun\evtx" -Filter '*.evtx' -File
    $evtx | Select-Object Name,Length
    foreach ($log in $evtx) {
        try { Get-WinEvent -Path $log.FullName -MaxEvents 1 -ErrorAction Stop | Select-Object LogName,Id,TimeCreated }
        catch { Write-Warning ("{0} - {1}" -f $log.Name,$_.Exception.Message) }
    }
    $files = "$root\23_scenario_artifacts\scenario_files.csv"
    if (Test-Path -LiteralPath $files) {
        Import-Csv -LiteralPath $files | Group-Object Target,ZoneIdentifierStatus | Select-Object Name,Count
    }
}
```

2. VM에서 출력한 `run_id`, `collector_exit`, 콘솔의 `OverallStatus`, 요약의 누락 항목을 적어 둔다.
3. [실전 명령 §5](collector-runbook.md#5-결과-확인과-인수인계)의 Windows 해시 검증을 **호스트**에서 실행한다. **PASS**와 **verify_exit=0**을 확인하고 파일 수와 매니페스트 해시를 기록한다.
4. **PC**는 **netstat**, **tasklist**, **Get-Process**, EVTX, Prefetch·Amcache, 시스템·사용자 하이브와 Thunderbird 결과를 확인한다. **DC**는 Directory Service EVTX와 hMailServer 로그·메일도 확인한다. **Finance**가 여전히 DC에서 제공된다면 해당 사본도 확인한다. FS로 이전 후에는 §4에서 실제 공유를 확인한다. RawCopy **SUCCESS** 행과 실제 UNC의 MFT/USN 파일을 같이 본다. EVTX 읽기 경고가 나오면 요약과 수집 로그에서 빈 채널과 실패를 구분한다.
5. 별도 MOTW 실스트림·4 GiB 초과 USN·긴 경로·공간 부족 시험은 Windows 수집기 **tests/acceptance.md**에 따라 격리 복제본과 별도 매체에서 한다. 별도 시험을 하지 못했으면 **미실행**으로 기록한다. **ABSENT**는 해당 파일에 수집할 MOTW 스트림이 없었다는 상태다.

## 3. Linux VM 공유와 수집기 점검

### Ubuntu VM에서 공유 마운트 | DB·API·FS·SIEM 공통

**VM 안의 Bash**에서 아래 블록을 한 번 실행한다. 기존 마운트가 있으면 사용한다. DB·API·FS에서 실행 파일을 쓰려면 도구와 결과 공유가 모두 필요하다. SIEM은 결과 공유만 연결한다.

```bash
(
    set -e
    hostname
    date -u +%FT%TZ
    command -v vmware-hgfsclient >/dev/null ||
        { echo 'VMware Tools에 vmware-hgfsclient가 없습니다.' >&2; exit 1; }
    shares=$(vmware-hgfsclient)
    printf '%s\n' "$shares"
    grep -Fxq IR-Linux-Evidence <<< "$shares" ||
        { echo '이 VM의 VMware Settings에 IR-Linux-Evidence를 연결하세요.' >&2; exit 1; }
    if ! findmnt -M /mnt/hgfs >/dev/null; then
        command -v vmhgfs-fuse >/dev/null ||
            { echo 'VMware Tools에 vmhgfs-fuse가 없습니다.' >&2; exit 1; }
        sudo mkdir -p /mnt/hgfs
        sudo vmhgfs-fuse .host:/ /mnt/hgfs -o allow_other
    fi
    findmnt -M /mnt/hgfs
    case "$(findmnt -n -o FSTYPE -T /mnt/hgfs/IR-Linux-Evidence)" in
        fuse.vmhgfs-fuse|vmhgfs-fuse|vmhgfs|hgfs) ;;
        *) echo 'IR-Linux-Evidence가 HGFS에 마운트되지 않았습니다.' >&2; exit 1 ;;
    esac
    ls -ld /mnt/hgfs/IR-Linux-Evidence
    df -h -- /mnt/hgfs/IR-Linux-Evidence
    case "$(hostname -s | tr '[:upper:]' '[:lower:]')" in
        sky-db01|skydb01|skydb|sky-api01|skyapi01|skyapi|sky-fs01|skyfs01|skyfs) ls -ld /mnt/hgfs/IR-Tools/linux-ir-collector ;;
    esac
)
```

FS는 상단의 Linux 시험 한 줄 명령으로 진행한다. SIEM은 §4로 이동한다.

### DB·API 전용 | 공유·도구 점검

아래 블록은 아키텍처·OS를 출력하고 **BusyBox 해시**, LF 줄바꿈, root 실행, GNU tar와 출력 공유를 점검한다. **IR-Linux-Evidence**에만 작은 시험 파일을 잠시 만들고 지운다.

```bash
(
    set -e
    kit=/mnt/hgfs/IR-Tools/linux-ir-collector
    out=/mnt/hgfs/IR-Linux-Evidence
    cd -- "$kit"
    uname -m
    cat /etc/os-release
    findmnt -T "$kit" -o SOURCE,FSTYPE,OPTIONS,TARGET
    findmnt -T "$out" -o SOURCE,FSTYPE,OPTIONS,TARGET
    case "$(findmnt -n -o FSTYPE -T "$out")" in
      fuse.vmhgfs-fuse|vmhgfs-fuse|vmhgfs|hgfs) ;;
      *) echo 'IR-Linux-Evidence가 HGFS에 마운트되지 않았습니다.' >&2; exit 1 ;;
    esac
    df -h -- "$out"
    tar --version
    [[ $(tar --version) == "tar (GNU tar)"* ]]
    if LC_ALL=C grep -q $'\r' collect-ir.sh bin/manifest.tsv; then
        echo 'CRLF가 감지됐습니다. 호스트의 LF 체크아웃을 확인하세요.' >&2
        exit 1
    fi
    arch=$(uname -m)
    hash=$(awk -F '\t' -v a="$arch" '$1==a && $2=="busybox" && $3=="bundled" { h=$6; n++ } END { if(n==1) print h; else exit 1 }' bin/manifest.tsv)
    [[ $hash =~ ^[a-f0-9]{64}$ ]]
    printf '%s  bin/%s/busybox\n' "$hash" "$arch" | sha256sum --strict -c -
    sudo "./bin/$arch/busybox" true
    sudo bash -s -- "$out" <<'WRITE_PROBE'
set -e
f=$(mktemp "$1/.ir-write.XXXXXXXX")
trap 'rm -f -- "$f" "$f.ok"' EXIT
printf 'ok\n' > "$f"
mv -- "$f" "$f.ok"
grep -qx ok "$f.ok"
WRITE_PROBE
    echo 'Linux 도구·공유 사전 점검 완료'
)
```

`FILE=MISSING`, 체크섬 오류, `^M`이 나오면 노트북 A의 Git 체크아웃과 파일 배치를 다시 확인한다. 아래 수집은 사전 점검이 성공한 뒤 실행한다.

### DB·API 전용 | Initial과 In-depth 실행

상단의 Linux 시험 한 줄을 실행한다. 두 수집 모드만 수동 재현할 때 아래 블록을 사용한다. 수집 중 `sudo`가 VM 암호를 물을 수 있다.

```bash
(
    kit=/mnt/hgfs/IR-Tools/linux-ir-collector
    out=/mnt/hgfs/IR-Linux-Evidence
    host=$(hostname) || exit 1
    case "$(printf '%s' "${host%%.*}" | tr '[:upper:]' '[:lower:]')" in
        sky-db01|skydb01|skydb) role=db; label=DB ;;
        sky-api01|skyapi01|skyapi) role=api; label=API ;;
        *) printf 'DB 또는 API VM에서 실행하세요. 현재 %s\n' "$host" >&2; exit 1 ;;
    esac
    stamp=$(date -u +%Y%m%dT%H%M%SZ) || exit 1
    base="LAB-$label-FINAL-$stamp"
    [[ -r "$kit/collect-ir.sh" && -d "$out" ]] || { echo '공유 경로를 확인하세요.' >&2; exit 1; }
    shopt -s nullglob
    for mode in initial in-depth; do
        case "$mode" in
            initial) run_id="$base-I" ;;
            in-depth) run_id="$base-D" ;;
        esac
        sudo bash "$kit/collect-ir.sh" --profile "$role" --mode "$mode" --no-memdump --days 7 \
            --output-dir "$out" --media hgfs --case "$run_id" --operator tester --summary 'SkyLogis final VM test'
        rc=$?
        printf 'collector_exit=%s\nrun_id=%s\nsource_host=%s\n' "$rc" "$run_id" "$host"
        result=("$out/${run_id}_${host}_"*)
        if [[ ${#result[@]} -eq 1 && -f ${result[0]}/status.txt ]]; then
            printf 'result_dir=%s\n' "${result[0]}"
            cat -- "${result[0]}/status.txt"
        fi
        if [[ $rc -ne 0 && $rc -ne 2 ]]; then exit "$rc"; fi
    done
)
```

1. **Initial**은 `status.txt`의 `seconds_excluding_memory`가 300 이하인지와 시간·시스템·네트워크·프로세스 자료를 확인한다.
2. **In-depth**는 `09_logs/required_logs.tsv`를 확인한다. DB는 MariaDB general·error, 인증·감사 로그, API는 API 요청·인증·감사 로그의 원본 경로와 상태를 본다. `results.tsv`의 상한·시간 초과도 기록한다.
3. [실전 명령 §5](collector-runbook.md#5-결과-확인과-인수인계)의 Linux 검증 블록에 위에서 출력한 `run_id`와 `source_host`를 입력한다. `-I`와 `-D` 각각 압축본과 내부 해시가 `OK`인지 확인한다.
4. 대용량 파일·공간 부족·공유 분리 시험은 Linux 수집기 `docs/acceptance.md`에 따라 격리 복제본에서 별도로 수행한다. 실행하지 않은 항목은 미실행으로 기록한다.

## 4. 파일·로그 보존 시험

[실전 명령 §6](collector-runbook.md#6-원본-파일과-로그-별도-보존)의 복붙 블록을 해당 VM에서 실행한다. 사건 ID 질문에는 아래 시험 ID를 입력하고 수집자명은 `tester`를 사용한다. FS에서는 정상 시험 파일을 열거나 기록한 UTC를 포함하는 시작·종료 시각을 입력한다. FW는 VM 콘솔·웹 화면으로 로그와 설정 백업을 확인한 뒤 §6의 호스트 검증을 실행한다.

| VM | 시험 ID | 확인 항목 |
| --- | --- | --- |
| SKY-API01 | `LAB-API-LOG-01` | API·인증·감사 로그의 원본 경로·읽기 권한과 회전본 위치를 확인한다. 로그 사본에서 시험 구간 기록을 조회할 수 있는지 확인한다. |
| SKY-FS01 | `LAB-FS-LOG-01` | 이전 완료 후 실제 `Finance` 공유와 서버 경로를 확인한다. 시험 파일 사본의 크기·SHA-256을 원본과 대조하고, Samba 접근·감사 로그에 해당 기록이 있는지 확인한다. Wazuh FIM이 설정된 경우 중앙 이벤트도 대조한다. |
| SKY-SIEM01 | `LAB-SIEM-LOG-01` | `alerts.json`·`archives.json`과 해당 회전본의 읽기·사본 생성 권한을 확인한다. 알려진 정상 이벤트를 UTC 범위와 출처로 찾아보고 사본 해시를 기록한다. |
| SKY-FW01 | `LAB-FW-LOG-01` | 시험 구간의 `filterlog`과 Suricata `eve.json`을 보존해 이벤트 조회와 해시 대조가 되는지 확인한다. 설정 백업도 열 수 있는지 확인한다. |

## 5. VM별 판정 기록

| VM | 모드 | 실행 ID·커밋 | 종료 코드·상태 | 필수 산출물·해시 | 기록 |
| --- | --- | --- | --- | --- | --- |
| SKY-PC01 | PC | | | | |
| SKY-DC01 | DC | | | | |
| SKY-DB01 | Initial / In-depth | | | | |
| SKY-API01 | Initial / In-depth | | | | |
| SKY-API01 | 원본 로그 별도 보존 | | | | |
| SKY-FS01 | 파일·로그 별도 보존 | | | | |
| SKY-SIEM01 | 중앙 로그 별도 보존 | | | | |
| SKY-FW01 | 경계 로그·설정 별도 보존 | | | | |

별도 보존은 §4의 원본과 사본 경로, 확인한 UTC 구간, 해시를 기록한다. 수집기 시험은 **COMPLETE/0**, 필수 산출물 확보, 별도 검증의 해시 일치를 모두 확인한 실행을 합격으로 기록한다. **PARTIAL/2**는 확보분을 보존하고 누락 항목·사유를 기록한다. **FAILED/1**, 압축 실패 또는 해시 불일치는 오류와 남은 산출물을 보존한다. 조치 후에는 새 시험 ID를 사용한다. 미실행 항목은 그대로 기록한다.

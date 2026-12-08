# 초동대응 수집기 VM별 최종 시험

> **담당:** R-DFIR 및 자산별 운영자 · **코드:** `windows-ir-collector/Invoke-IRCollect.ps1`, `linux-ir-collector/collect-ir.sh` · **근거:** [사전 시험 기록](triage-and-wazuh-logs.md#22-수집기-수정-및-사전-시험-2026-12-07), 각 수집기의 인수 시험 문서 · **상태:** VM별 최종 시험 절차 (기준일 2026-12-08)

## 1. 호스트 PC에서 한 번만 준비

노트북 A에서 PC·DC·DB·API용 Windows·Linux 수집기를 준비한다. 정상 상태의 VM 또는 시험 복제본에서 진행한다. 파일 서버와 경계·관제 로그는 §4의 절차를 따르며, 노트북 B에서는 Wazuh 로그 읽기 권한과 보존 위치를 확인한다.

1. 아래를 **Windows 호스트 PowerShell**에서 실행한다. 호스트가 다른 경로에 공유했다면 이 절과 실전 명령의 호스트 경로를 맞춘다.

```powershell
$base = 'C:\Initial-Response-Script'
New-Item -ItemType Directory -Force -Path "$base\IR-Tools","$base\IR-Windows-Evidence","$base\IR-Linux-Evidence" | Out-Null
Get-PSDrive -Name ((Split-Path -Qualifier $base).TrimEnd(':')) | Select-Object Name,Used,Free
```

2. 아래에서 이 호스트가 사용할 수집기 이름을 입력한다. 체크아웃이 없으면 팀이 제공한 clone URL을 입력한다. 노트북 A에서 두 수집기에 각각 실행한다.

```powershell
& {
    $root = 'C:\Initial-Response-Script\IR-Tools'
    $name = Read-Host '수집기 폴더 이름 (windows-ir-collector 또는 linux-ir-collector)'
    if ($name -notin 'windows-ir-collector','linux-ir-collector') { throw '수집기 이름을 확인하세요.' }
    $kit = Join-Path $root $name
    if (Test-Path -LiteralPath "$kit\.git") {
        git -C $kit status --short --branch
        $changes = git -C $kit status --porcelain --untracked-files=no
        if ($LASTEXITCODE -ne 0 -or $changes) { throw '추적 파일 변경을 확인하고 승인된 체크아웃을 사용하세요.' }
        git -C $kit pull --ff-only
    } elseif (Test-Path -LiteralPath $kit) {
        throw '동일 이름 폴더가 있습니다. 기존 파일을 보존하고 Git 체크아웃 위치를 확인하세요.'
    } else {
        $url = Read-Host '팀이 제공한 해당 수집기 Git clone URL'
        git clone -- "$url" "$kit"
    }
    if ($LASTEXITCODE -ne 0) { throw 'Git 갱신 또는 clone 실패.' }
    git -C $kit status --short --branch
    git -C $kit log -1 --oneline
}
```

Windows는 **4518261**의 긴 MOTW 경로 수정, Linux는 **2904233**의 In-depth 수정이 포함된 커밋을 사용하고 현재 해시를 기록한다. Windows 대상이 있는 경우 준비 호스트에서 아래 명령으로 RawCopy를 넣는다. **Match=True**와 **rawcopy_verify_exit=0**을 확인한다.

```powershell
$ps51 = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$toolSetup = 'C:\Initial-Response-Script\IR-Tools\windows-ir-collector\tools\Get-Tools.ps1'
& $ps51 -NoProfile -ExecutionPolicy Bypass -File $toolSetup -Name RawCopy
if ($LASTEXITCODE -eq 0) {
    & $ps51 -NoProfile -ExecutionPolicy Bypass -File $toolSetup -Name RawCopy -VerifyOnly
    "rawcopy_verify_exit=$LASTEXITCODE"
}
```

3. 각 VM에 VMware **Settings → Options → Shared Folders**에서 아래 공유를 지정한다. 도구 공유는 **Read-only**, 결과 공유는 **쓰기 가능**으로 설정한다.

| 공유 이름 | Windows 호스트 폴더 | VM |
| --- | --- | --- |
| **IR-Tools** | C:\Initial-Response-Script\IR-Tools | PC·DC·DB·API |
| **IR-Windows-Evidence** | C:\Initial-Response-Script\IR-Windows-Evidence | PC·DC |
| **IR-Linux-Evidence** | C:\Initial-Response-Script\IR-Linux-Evidence | DB·API |

호스트 결과 저장 장치의 여유 공간과 4 GiB 초과 파일 지원도 확인한다. 실전 전까지 시험한 수집기 커밋과 공유 구성을 유지한다.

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

1. 실전과 같은 순서로 메모리 포함 스냅샷을 확보한다. [실전 명령 §3](collector-runbook.md#3-windows-vm--sky-pc01sky-dc01)을 실행하고 PC는 **LAB-PC-FINAL-01**, DC는 **LAB-DC-FINAL-01**을 입력한다. 재시험 ID는 **-02**로 올린다.
2. 콘솔 종료 코드와 요약을 확인한다. 같은 관리자 창에서 다음을 실행한다. 결과 폴더 이름 전체를 입력할 필요가 없다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $out = '\\vmware-host\Shared Folders\IR-Windows-Evidence'
    $id = Read-Host '방금 수집에 사용한 시험 ID'
    if ($id -notmatch '^LAB-[A-Za-z0-9-]{1,60}$') { throw 'LAB- 시험 ID를 입력하세요.' }
    $r = @(Get-ChildItem -LiteralPath $out -Directory -Filter "${id}_${env:COMPUTERNAME}_*")
    if ($r.Count -ne 1) { throw "시험 결과를 한 건으로 찾지 못했습니다. 검색 결과 $($r.Count)건" }
    $root = $r[0].FullName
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

3. [실전 명령 §5](collector-runbook.md#5-결과-확인과-인수인계)의 Windows 해시 검증을 **호스트**에서 실행한다. **PASS**와 **verify_exit=0**을 확인하고 파일 수와 매니페스트 해시를 기록한다.
4. **PC**는 **netstat**, **tasklist**, **Get-Process**, EVTX, Prefetch·Amcache, 시스템·사용자 하이브와 Thunderbird 결과를 확인한다. **DC**는 Directory Service EVTX와 hMailServer 로그·메일도 확인한다. **Finance**가 여전히 DC에서 제공된다면 해당 사본도 확인한다. FS로 이전 후에는 §4에서 실제 공유를 확인한다. RawCopy **SUCCESS** 행과 실제 UNC의 MFT/USN 파일을 같이 본다. EVTX 읽기 경고가 나오면 요약과 수집 로그에서 빈 채널과 실패를 구분한다.
5. 별도 MOTW 실스트림·4 GiB 초과 USN·긴 경로·공간 부족 시험은 Windows 수집기 **tests/acceptance.md**에 따라 격리 복제본과 별도 매체에서 한다. 별도 시험을 하지 못했으면 **미실행**으로 기록한다. **ABSENT**는 해당 파일에 수집할 MOTW 스트림이 없었다는 상태다.

## 3. Linux VM 공유와 수집기 점검

DB·API 각 VM의 **Ubuntu Bash**에서 실행한다. **vmware-hgfsclient**에 공유 이름이 있어야 한다. **findmnt -M /mnt/hgfs**에 이미 마운트가 표시되면 마운트 명령을 건너뛴다.

```bash
hostname
date -u +%FT%TZ
uname -m
cat /etc/os-release
vmware-hgfsclient
findmnt -M /mnt/hgfs
```

마운트가 없고 조회한 공유 이름이 보일 때 실행한다. 명령이나 공유 이름이 안 보이면 VMware 공유 설정과 게스트 VMware Tools 준비 상태를 확인한다.

```bash
command -v vmhgfs-fuse &&
sudo mkdir -p /mnt/hgfs &&
sudo vmhgfs-fuse .host:/ /mnt/hgfs -o allow_other
findmnt -M /mnt/hgfs
ls -ld /mnt/hgfs/IR-Tools /mnt/hgfs/IR-Linux-Evidence
```

다음 블록은 **BusyBox 해시**, LF 줄바꿈, root 실행, GNU tar와 출력 공유를 점검한다. **IR-Linux-Evidence**에만 작은 시험 파일을 잠시 만들고 지운다.

```bash
(
    set -e
    kit=/mnt/hgfs/IR-Tools/linux-ir-collector
    out=/mnt/hgfs/IR-Linux-Evidence
    cd -- "$kit"
    findmnt -T "$kit" -o SOURCE,FSTYPE,OPTIONS,TARGET
    findmnt -T "$out" -o SOURCE,FSTYPE,OPTIONS,TARGET
    case "$(findmnt -n -o FSTYPE -T "$out")" in
      fuse.vmhgfs-fuse|vmhgfs-fuse|vmhgfs|hgfs|fuse) ;;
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

**FILE=MISSING**, 체크섬 오류 또는 **^M**이 나오면 호스트의 Git 체크아웃과 파일 배치를 다시 확인한다. 점검 완료 후 [실전 명령 §4](collector-runbook.md#4-linux-vm--sky-db01sky-api01)에서 아래 값을 입력한다. 이 최종 시험은 각 VM의 두 모드를 검증하므로 4-1의 Initial 질문에 **y**를 입력하고, 같은 터미널에서 4-2를 실행한다. 스크립트가 실행 ID에 **-I**, **-D**를 붙인다. API는 실전에서 원본 로그 보존을 기본으로 하며 여기서는 필요 시 사용할 수집기까지 시험한다.

| VM | 입력 역할 | 입력할 시험 ID | In-depth 필수 로그 |
| --- | --- | --- | --- |
| SKY-DB01 | **db** | **LAB-DB-FINAL-01** | MariaDB general·error, auth·audit |
| SKY-API01 | **api** | **LAB-API-FINAL-01** | API 요청, auth·audit |

1. **Initial**은 **status.txt**의 **seconds_excluding_memory**가 300 이하인지 확인한다. 해시 검증 사본에서 시간·시스템·네트워크·프로세스 자료를 확인한다.
2. **In-depth**는 **09_logs/required_logs.tsv**에서 역할별 필수 로그의 확보 상태와 원본 경로를 확인한다. **results.tsv**의 상한·시간 초과 사유도 기록한다.
3. [실전 명령 §5](collector-runbook.md#5-결과-확인과-인수인계)의 Linux 해시 검증을 **-I**, **-D** 각각 실행한다. 압축본과 내부 파일이 모두 **OK**여야 한다. 바깥 **status.txt**의 결과도 별도로 기록한다.
4. 대용량 파일·공간 부족·공유 분리 시험은 Linux 수집기 **docs/acceptance.md**에 따라 격리 복제본에서 별도로 수행한다.

## 4. 파일·로그 보존 시험

[실전 명령 §6](collector-runbook.md#6-원본-파일과-로그-별도-보존)의 경로·권한·보관 위치를 확인한다. 정상 이벤트 또는 시험 파일 한 건으로 사본과 해시를 검증한다.

| VM | 확인 항목 |
| --- | --- |
| SKY-API01 | API·인증·감사 로그의 원본 경로·읽기 권한과 회전본 위치를 확인한다. 로그 사본에서 시험 구간 기록을 조회할 수 있는지 확인한다. |
| SKY-FS01 | 이전 완료 후 실제 `Finance` 공유와 서버 경로를 확인한다. 시험 파일 사본의 크기·SHA-256을 원본과 대조하고, Samba 접근·감사 로그에 해당 기록이 있는지 확인한다. Wazuh FIM이 설정된 경우 중앙 이벤트도 대조한다. |
| SKY-SIEM01 | `alerts.json`·`archives.json`과 해당 회전본의 읽기·사본 생성 권한을 확인한다. 알려진 정상 이벤트를 UTC 범위와 출처로 찾아보고 사본 해시를 기록한다. |
| SKY-FW01 | 시험 구간의 `filterlog`과 Suricata `eve.json`을 보존해 이벤트 조회와 해시 대조가 되는지 확인한다. 설정 백업도 열 수 있는지 확인한다. |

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

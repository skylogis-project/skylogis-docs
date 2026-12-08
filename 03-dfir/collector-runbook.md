# 초동대응 수집기 실전 실행 순서

> **담당:** R-DFIR 및 자산별 운영자 · **코드:** `windows-ir-collector/Invoke-IRCollect.ps1`, `linux-ir-collector/collect-ir.sh` · **근거:** [초동대응·증거 수집](triage-and-wazuh-logs.md) §1–3 · **상태:** 시나리오 본 수집용 명령서 (기준일 2026-12-08)

## 1. VM별 수집 범위

| VMware 호스트 | 대상 VM | 본 수집 절차 |
| --- | --- | --- |
| 노트북 A | SKY-PC01 | §3 Windows, **PC** 자동 선택 |
| 노트북 A | SKY-DC01 | §3 Windows, **DC** 자동 선택 |
| 노트북 A | SKY-DB01 | §4 Linux **db** In-depth. 휘발성 자료가 필요하면 Initial 추가 |
| 노트북 A | SKY-API01 | §6 API·인증·감사 로그 보존. 호스트 추가 증거가 필요하면 §4 Linux **api** |
| 노트북 A | SKY-FS01 | §6 Samba 파일·로그 보존. 공유 이전 및 실제 경로 확인 후 수행 |
| 노트북 A | SKY-FW01 | §6 pfSense·Suricata 로그와 설정 보존 |
| 노트북 B | SKY-SIEM01 (Wazuh) | §6 사건 구간 중앙 로그 보존. SIEM 자체 침해나 로그 훼손이 의심되면 호스트 수집 범위를 별도 결정 |

웹 EC2는 R-AWS가 SSM·EBS로 보존한다. 자산별 증거 번호와 담당자는 [증거 수집표](triage-and-wazuh-logs.md#2-증거-수집-순서와-방법-휘발성-순)를 따른다.

## 2. 시나리오 전에 준비하고 수집 시 연결

1. [최종 시험](collector-vm-checklist.md)을 VM별로 실행한다. 시험 결과와 본 수집 결과는 실행 ID로 구분한다.
2. R-DFIR이 발급한 사건 ID와 수집자명을 준비한다. 같은 사건 ID를 여러 VM에서 쓸 수 있다. 같은 VM을 재수집할 때는 실행 ID에 **-R2** 등을 붙이고 증거 대장에 사건 ID와 실행 ID를 함께 남긴다.
3. 공격 재현 중에는 공유를 분리한다. 수집 지시가 오면 격리·복구 전에 증거를 보존한다. PC와 DC는 **메모리를 포함한 VMware 스냅샷**을 먼저 확보하고 스냅샷 ID·획득 UTC와 별도로 보존한 메모리·디스크 파일을 기록한다.
4. 수집기를 실행할 때 읽기 전용 **IR-Tools**와 VM에 맞는 쓰기 가능 결과 공유 **IR-Windows-Evidence** 또는 **IR-Linux-Evidence**를 연결한다. Linux에서 마운트가 보이지 않으면 [최종 시험 §3](collector-vm-checklist.md#3-linux-vm-공유와-수집기-점검)을 따른다.

## 3. Windows VM | SKY-PC01·SKY-DC01

VM 안에서 **관리자 64비트 Windows PowerShell 5.1**을 열고 실행한다. VM 이름에 맞게 PC 또는 DC를 선택한다. 승인된 랩의 검증된 UNC 실행본에 전날 사용한 프로세스 실행 옵션을 적용한다.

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
        -not (Test-Path -LiteralPath $out -PathType Container)) {
        throw 'VMware의 IR-Tools와 IR-Windows-Evidence 공유를 확인하세요.'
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

**OverallStatus**, **collector_exit**, **result_dir**를 기록한다. **summary.txt**에서 필수 항목의 **MISSING**과 **REVIEW**를 확인하고 §5에서 해시를 대조한다.

## 4. Linux VM | SKY-DB01·SKY-API01

각 VM의 Ubuntu Bash에서 4-1부터 실행한다. DB는 **db**, API는 **api**를 입력한다. 로그 위주로 수집할 때는 Initial 질문에서 **Enter**를 누르고, 프로세스·연결 등 휘발성 상태부터 확보할 때는 **y**를 입력한다. Initial을 실행했다면 결과와 종료 코드를 확인한다. 준비가 끝나면 **같은 터미널에서** 4-2를 실행한다.

### 4-1. 수집 준비와 선택적 Initial

```bash
{
    ir_kit=/mnt/hgfs/IR-Tools/linux-ir-collector
    ir_out=/mnt/hgfs/IR-Linux-Evidence
    ir_ready=0
    ir_host=$(hostname)
    ir_host=${ir_host//[^a-zA-Z0-9_.-]/_}
    ir_host=${ir_host:0:63}
    printf "수집 호스트명: %s\n" "$ir_host"
    read -r -p '이 VM 역할 (DB=db, API=api): ' ir_role
    read -r -p '발급받은 사건 ID 또는 재수집 ID: ' ir_case
    read -r -p '수집자명: ' ir_operator
    read -r -p 'Initial도 실행할까요? (y/N): ' ir_volatile

    ir_run() {
        local mode=$1 run_case=$2 rc
        local -a paths
        sudo bash "$ir_kit/collect-ir.sh" --profile "$ir_role" --mode "$mode" \
          --no-memdump --days 7 --output-dir "$ir_out" --media hgfs \
          --case "$run_case" --operator "$ir_operator" --summary 'SkyLogis incident collection'
        rc=$?
        printf 'collector_exit=%s\n' "$rc"
        paths=("$ir_out/${run_case}_${ir_host}_"*"_${mode}_"*)
        if [[ ${#paths[@]} -eq 1 && -f ${paths[0]}/status.txt ]]; then
            printf 'result_dir=%s\n' "${paths[0]}"
            cat -- "${paths[0]}/status.txt"
        fi
        return "$rc"
    }

    (
        case "$ir_role" in db|api) ;; *) echo '역할을 확인하세요.' >&2; exit 1 ;; esac
        [[ $ir_case =~ ^[A-Za-z0-9][A-Za-z0-9-]{0,59}$ && $ir_operator =~ [^[:space:]] ]] ||
          { echo 'ID는 영문·숫자로 시작하는 영문·숫자·하이픈 1~60자, 수집자명은 필수입니다.' >&2; exit 1; }
        [[ -r "$ir_kit/collect-ir.sh" && -d "$ir_out" ]] || { echo '공유 경로를 확인하세요.' >&2; exit 1; }
        findmnt -n -o TARGET,SOURCE,FSTYPE -T "$ir_out" || exit 1
        for old in "$ir_out/${ir_case}-I_${ir_host}_"* "$ir_out/${ir_case}-D_${ir_host}_"*; do
            [[ ! -d $old ]] || { echo '같은 실행 ID가 이미 있습니다. 재수집 ID를 사용하세요.' >&2; exit 1; }
        done
        case "$ir_volatile" in
            [yY]) ir_run initial "$ir_case-I" ;;
            ''|[nN]) echo '준비 완료. 4-2에서 In-depth를 실행하세요.' ;;
            *) echo 'Initial 질문에는 y, n 또는 Enter를 입력하세요.' >&2; exit 1 ;;
        esac
    )
    ir_rc=$?
    if [[ $ir_rc -eq 0 || $ir_rc -eq 2 ]]; then ir_ready=1; fi
}
```

### 4-2. In-depth

```bash
if [[ ${ir_ready:-0} -eq 1 ]]; then
    ir_ready=0
    ir_run in-depth "$ir_case-D"
else
    echo '4-1의 준비 결과 또는 Initial 오류부터 확인하세요.'
fi
```

예를 들어 사건 ID가 **IR-20261216-01**이면 In-depth 실행 ID는 **IR-20261216-01-D**, Initial도 실행한 경우 그 실행 ID는 **IR-20261216-01-I**다. Initial은 휘발성 자료 위주이며 In-depth는 기본 휘발성 자료에 더해 원본 서비스·시스템 로그와 최근 파일을 수집한다. **--days 7**은 파생 조회·최근 파일 조사 범위다. 원본 로그는 회전본도 수집 범위에 들어간다. 두 모드 모두 메모리를 제외한다.

## 5. 결과 확인과 인수인계

실행 ID를 기준으로 결과를 찾는다. 생성된 폴더 전체 이름이나 압축 파일명을 입력할 필요가 없다.

### Windows | 호스트에서 파일 크기·SHA-256 대조

수집 VM을 실행한 Windows 호스트에서 실행한다. **C:\Initial-Response-Script**를 공유 폴더들의 상위 경로로 사용한다. 호스트에서 다른 경로에 공유했다면 **$base** 한 줄만 맞춘다.

```powershell
& {
    $ErrorActionPreference = 'Stop'
    $base = 'C:\Initial-Response-Script'
    $caseId = Read-Host '수집에 사용한 실행 ID'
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

결과 공유를 연결한 깨끗한 Ubuntu 검증 환경에서 실행한다. 검증 사본을 풀 공간이 있어야 한다. 수집 당시 **수집 호스트명** 줄의 값을 입력한다.

```bash
(
    set -e
    ir_out=/mnt/hgfs/IR-Linux-Evidence
    read -r -p 'Linux 실행 ID (-I 또는 -D 포함): ' run_case
    read -r -p '수집 당시 hostname 출력값: ' source_host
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

- **SKY-API01**에서 API 요청(`/home/skyapi/skylogis-api/logs/api.log`), 인증(`/var/log/auth.log`), 감사(`/var/log/audit/audit.log`) 로그와 사건 구간에 걸치는 회전본을 확보한다. 서비스·시스템 자료까지 추가로 필요하면 §4의 `api`로 수집한다. [API 서비스와 로그 설정](../01-infra/onprem-servers-dc-db-api.md)
- **SKY-FS01**에서 `sudo testparm -s`로 `Finance`의 실제 공유 경로와 Samba 로그 설정을 확인한다. 이전이 완료되면 실제 사용 중인 공유에서 사건 관련 결산·변경 파일을 복사하고 Samba 접근·감사 로그와 관련 시스템 로그를 보존한다. 이전 전에는 실제로 사용 중인 공유에서 확보하고 증거 대장에 원본 서버를 기록한다. 파일의 크기·SHA-256을 기록하고 전체 볼륨 상태가 필요하면 VM 스냅샷도 확보한다. 현재 수집기에 FS 전용 프로필이 없으므로 이 절차로 확보한다. [파일 서버 설계(작업 브랜치)](https://github.com/skylogis-project/skylogis-docs/blob/e517c56f4058f63ada309890300dbc675b76bfe4/01-infra/onprem-fileserver-sky-fs01.md)
- **SKY-SIEM01**에서 `/var/ossec/logs/alerts/alerts.json`과 `/var/ossec/logs/archives/archives.json`을 확보한다. 사건 UTC 범위와 겹치는 일별 회전본도 함께 보존한다. 기간별 추출과 상관분석은 검증 사본에서 수행한다. [Wazuh 로그 저장 경로](../01-infra/onprem-wazuh-siem.md)
- **SKY-FW01**에서 사건 구간 pfSense `filterlog` 원본, 수집 중인 인터페이스별 Suricata `eve.json`과 해당 회전본, pfSense 설정 백업을 확보한다. [증거 수집표 E8](triage-and-wazuh-logs.md#2-증거-수집-순서와-방법-휘발성-순)

별도 확보분도 사건 ID, 자산, 원본 경로, 수집 UTC, 로그 대상 기간, SHA-256 및 보관 위치를 증거 대장에 남긴다. 현재 기록 중인 로그는 사본을 만든 뒤 사본의 해시를 기록한다. 공유 경로나 소스 로그가 확인되지 않으면 누락 사유를 함께 남긴다.

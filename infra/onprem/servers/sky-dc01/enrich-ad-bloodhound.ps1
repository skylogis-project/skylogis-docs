#Requires -Modules ActiveDirectory
<#
  enrich-ad-bloodhound.ps1
  SKY-DC01 (skylogis.local) — BloodHound 시각화용 데코이 객체 생성

  목적 : 발표용 그래프 밀도와 공격 경로(ACL 엣지)를 보강한다.
         실제 공격 경로(Kerberoasting → PtH → Domain Admin)는 그대로 두고,
         BloodHound "Shortest Path to Domain Admins"가 여러 갈래로 보이게 한다.
  범위 : 프로젝트 랩 자산만 (safety-checklist S-11).
  주의 : 데코이 컴퓨터는 실 머신이 없으므로 HasSession 엣지는 생기지 않는다(노드만).
         SharpHound 수집 시 이 객체들이 함께 잡히므로, DFIR 분석팀과
         "발표 시각화용 데코이"임을 공유한다.
  실행 : DC에서 관리자 PowerShell로 1회. 실행 후 이 파일은 DC에서 삭제한다(포렌식 오염 방지).
  비밀번호 : 데코이 사용자 공통 Decoy@Lab2026! (accounts-registry.md 기록).
  되돌리기 : 파일 끝 Cleanup 섹션 참고.
#>

Import-Module ActiveDirectory
$ErrorActionPreference = 'Stop'

$LabPassword       = ConvertTo-SecureString 'Decoy@Lab2026!' -AsPlainText -Force
$ForceChangePwdGuid = [guid]'00299570-246d-11d0-a768-00aa006e0529'  # User-Force-Change-Password

# --- 0. Decoys 전용 OU (cleanup을 쉽게 하려고 한곳에 모은다) ---
$labOU = (Get-ADOrganizationalUnit -Filter 'Name -eq "SkyLogis-Lab"').DistinguishedName
if (-not $labOU) { throw "SkyLogis-Lab OU를 찾을 수 없습니다." }
$decoyOU = "OU=Decoys,$labOU"
if (-not (Get-ADOrganizationalUnit -Filter "Name -eq 'Decoys'" -SearchBase $labOU -ErrorAction SilentlyContinue)) {
    New-ADOrganizationalUnit -Name 'Decoys' -Path $labOU -ProtectedFromAccidentalDeletion $false
    Write-Host "[+] OU: $decoyOU"
}

# --- 1. 데코이 컴퓨터 (노드) ---
$computers = @(
    @{Name='SKY-PC02';  OS='Windows 10 Pro'},
    @{Name='SKY-PC03';  OS='Windows 10 Pro'},
    @{Name='SKY-PC04';  OS='Windows 10 Pro'},
    @{Name='SKY-PC05';  OS='Windows 11 Pro'},
    @{Name='SKY-FS01';  OS='Windows Server 2022'},
    @{Name='SKY-APP01'; OS='Windows Server 2022'}
)
foreach ($c in $computers) {
    if (-not (Get-ADComputer -Filter "Name -eq '$($c.Name)'" -ErrorAction SilentlyContinue)) {
        New-ADComputer -Name $c.Name -Path $decoyOU -OperatingSystem $c.OS -Enabled $true
        Write-Host "[+] 컴퓨터: $($c.Name)"
    }
}

# --- 2. 데코이 그룹 ---
foreach ($g in 'GG_Helpdesk','GG_ServerOps','GG_Tier1Admins') {
    if (-not (Get-ADGroup -Filter "Name -eq '$g'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path $decoyOU
        Write-Host "[+] 그룹: $g"
    }
}

# --- 3. 데코이 사용자 ---
foreach ($u in 'decoy-help01','decoy-help02','decoy-itadmin01','decoy-svcops01') {
    if (-not (Get-ADUser -Filter "Name -eq '$u'" -ErrorAction SilentlyContinue)) {
        New-ADUser -Name $u -SamAccountName $u -Path $decoyOU `
            -AccountPassword $LabPassword -Enabled $true -PasswordNeverExpires $true
        Write-Host "[+] 사용자: $u"
    }
}

# --- 4. 그룹 멤버십 (MemberOf 엣지, 중첩 포함) ---
Add-ADGroupMember -Identity GG_Helpdesk    -Members decoy-help01,decoy-help02
Add-ADGroupMember -Identity GG_ServerOps   -Members decoy-svcops01
Add-ADGroupMember -Identity GG_Tier1Admins -Members GG_Helpdesk   # 중첩 그룹

# --- 5. ACL 엣지 (BloodHound 공격 경로) ---
function Grant-AdAcl {
    param(
        [string]$TargetDN,
        [System.Security.Principal.SecurityIdentifier]$Sid,
        [System.DirectoryServices.ActiveDirectoryRights]$Rights,
        [guid]$ObjectType = [guid]::Empty
    )
    $p = "AD:\$TargetDN"
    $acl = Get-Acl -Path $p
    if ($ObjectType -eq [guid]::Empty) {
        $ace = New-Object System.DirectoryServices.ActiveDirectoryAccessRule($Sid, $Rights, 'Allow')
    } else {
        $ace = New-Object System.DirectoryServices.ActiveDirectoryAccessRule($Sid, $Rights, 'Allow', $ObjectType)
    }
    $acl.AddAccessRule($ace)
    Set-Acl -Path $p -AclObject $acl
}

$sidHelpdesk  = (Get-ADGroup GG_Helpdesk).SID
$sidItAdmin   = (Get-ADUser  decoy-itadmin01).SID
$sidServerOps = (Get-ADGroup GG_ServerOps).SID
$sidTier1     = (Get-ADGroup GG_Tier1Admins).SID

$dnItAdmin      = (Get-ADUser  decoy-itadmin01).DistinguishedName
$dnServerOps    = (Get-ADGroup GG_ServerOps).DistinguishedName
$dnFS01         = (Get-ADComputer SKY-FS01).DistinguishedName
$dnDomainAdmins = (Get-ADGroup 'Domain Admins').DistinguishedName

# GG_Helpdesk --ForceChangePassword--> decoy-itadmin01
Grant-AdAcl -TargetDN $dnItAdmin      -Sid $sidHelpdesk  -Rights ExtendedRight -ObjectType $ForceChangePwdGuid
# decoy-itadmin01 --GenericAll--> GG_ServerOps
Grant-AdAcl -TargetDN $dnServerOps    -Sid $sidItAdmin   -Rights GenericAll
# GG_ServerOps --GenericWrite--> SKY-FS01
Grant-AdAcl -TargetDN $dnFS01         -Sid $sidServerOps -Rights GenericWrite
# GG_Tier1Admins --GenericAll--> Domain Admins  (경로 종착 = DA)
Grant-AdAcl -TargetDN $dnDomainAdmins -Sid $sidTier1     -Rights GenericAll

Write-Host ""
Write-Host "[완료] 데코이 객체·ACL 엣지 생성. SharpHound 재수집 후 BloodHound 경로가 보강됩니다."
Write-Host "  경로1: decoy-help01 → GG_Helpdesk → GG_Tier1Admins → (GenericAll) Domain Admins"
Write-Host "  경로2: GG_Helpdesk → (ForceChangePassword) decoy-itadmin01 → (GenericAll) GG_ServerOps → (GenericWrite) SKY-FS01"

<#
=== Cleanup (되돌리기) ===
$labOU   = (Get-ADOrganizationalUnit -Filter 'Name -eq "SkyLogis-Lab"').DistinguishedName
$decoyOU = "OU=Decoys,$labOU"
# 1) Domain Admins에 건 ACE는 Decoys OU 밖이므로 먼저 수동 제거
$da  = (Get-ADGroup 'Domain Admins').DistinguishedName
$sid = (Get-ADGroup GG_Tier1Admins).SID
$acl = Get-Acl "AD:\$da"
$acl.Access | Where-Object { $_.IdentityReference -eq $sid } | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
Set-Acl "AD:\$da" $acl
# 2) Decoys OU 통째로 삭제 (내부 객체·ACL 함께 제거)
Get-ADComputer -SearchBase $decoyOU -Filter 'Name -like "*"' | Remove-ADComputer -Confirm:$false
Get-ADUser     -SearchBase $decoyOU -Filter 'Name -like "*"' | Remove-ADUser     -Confirm:$false
Get-ADGroup    -SearchBase $decoyOU -Filter 'Name -like "*"' | Remove-ADGroup    -Confirm:$false
Set-ADOrganizationalUnit $decoyOU -ProtectedFromAccidentalDeletion $false
Remove-ADOrganizationalUnit $decoyOU -Recursive -Confirm:$false
#>

#Requires -Modules ActiveDirectory
<#
  SKY-DC01 (skylogis.local) - additional OU, groups, accounts and ACEs

  Run     : once, in an elevated PowerShell on the DC.
  Revert  : see the Cleanup block at the end.
  (This file is ASCII-only on purpose so Windows PowerShell 5.1 does not misread it
   under a non-UTF-8 codepage.)
#>


Import-Module ActiveDirectory
$ErrorActionPreference = 'Stop'

$LabPassword        = ConvertTo-SecureString 'Decoy@Lab2026!' -AsPlainText -Force
$ForceChangePwdGuid = [guid]'00299570-246d-11d0-a768-00aa006e0529'  # User-Force-Change-Password

# --- 0. OU ---
$labOU = (Get-ADOrganizationalUnit -Filter 'Name -eq "SkyLogis-Lab"').DistinguishedName
if (-not $labOU) { throw 'SkyLogis-Lab OU not found.' }
$decoyOU = "OU=Decoys,$labOU"
if (-not (Get-ADOrganizationalUnit -Filter "Name -eq 'Decoys'" -SearchBase $labOU -ErrorAction SilentlyContinue)) {
    New-ADOrganizationalUnit -Name 'Decoys' -Path $labOU -ProtectedFromAccidentalDeletion $false
    Write-Host "[+] OU: $decoyOU"
}

# --- 1. Computers ---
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
        Write-Host "[+] computer: $($c.Name)"
    }
}

# --- 2. Groups ---
foreach ($g in 'GG_Helpdesk','GG_ServerOps','GG_Tier1Admins') {
    if (-not (Get-ADGroup -Filter "Name -eq '$g'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path $decoyOU
        Write-Host "[+] group: $g"
    }
}

# --- 3. Users ---
foreach ($u in 'decoy-help01','decoy-help02','decoy-itadmin01','decoy-svcops01') {
    if (-not (Get-ADUser -Filter "Name -eq '$u'" -ErrorAction SilentlyContinue)) {
        New-ADUser -Name $u -SamAccountName $u -Path $decoyOU `
            -AccountPassword $LabPassword -Enabled $true -PasswordNeverExpires $true
        Write-Host "[+] user: $u"
    }
}

# --- 4. Group membership ---
Add-ADGroupMember -Identity GG_Helpdesk    -Members decoy-help01,decoy-help02
Add-ADGroupMember -Identity GG_ServerOps   -Members decoy-svcops01
Add-ADGroupMember -Identity GG_Tier1Admins -Members GG_Helpdesk   # nested group

# --- 5. ACEs ---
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
# GG_Tier1Admins --GenericAll--> Domain Admins
Grant-AdAcl -TargetDN $dnDomainAdmins -Sid $sidTier1     -Rights GenericAll

Write-Host ""
Write-Host "[done] objects and ACEs created."

<#
=== Cleanup (revert) ===
$labOU   = (Get-ADOrganizationalUnit -Filter 'Name -eq "SkyLogis-Lab"').DistinguishedName
$decoyOU = "OU=Decoys,$labOU"
# 1) The ACE on Domain Admins is outside the Decoys OU, remove it manually first
$da  = (Get-ADGroup 'Domain Admins').DistinguishedName
$sid = (Get-ADGroup GG_Tier1Admins).SID
$acl = Get-Acl "AD:\$da"
$acl.Access | Where-Object { $_.IdentityReference -eq $sid } | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
Set-Acl "AD:\$da" $acl
# 2) Delete the whole Decoys OU (removes contained objects and their ACLs)
Get-ADComputer -SearchBase $decoyOU -Filter 'Name -like "*"' | Remove-ADComputer -Confirm:$false
Get-ADUser     -SearchBase $decoyOU -Filter 'Name -like "*"' | Remove-ADUser     -Confirm:$false
Get-ADGroup    -SearchBase $decoyOU -Filter 'Name -like "*"' | Remove-ADGroup    -Confirm:$false
Set-ADOrganizationalUnit $decoyOU -ProtectedFromAccidentalDeletion $false
Remove-ADOrganizationalUnit $decoyOU -Recursive -Confirm:$false
#>

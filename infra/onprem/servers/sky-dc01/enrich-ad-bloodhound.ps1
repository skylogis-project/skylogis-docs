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

$InitPassword       = ConvertTo-SecureString 'Welcome@2026!' -AsPlainText -Force
$ForceChangePwdGuid = [guid]'00299570-246d-11d0-a768-00aa006e0529'  # User-Force-Change-Password

# --- 0. OU ---
$baseOU = (Get-ADOrganizationalUnit -Filter 'Name -eq "SkyLogis-Lab"').DistinguishedName
if (-not $baseOU) { throw 'SkyLogis-Lab OU not found.' }
$legacyOU = "OU=Legacy,$baseOU"
if (-not (Get-ADOrganizationalUnit -Filter "Name -eq 'Legacy'" -SearchBase $baseOU -ErrorAction SilentlyContinue)) {
    New-ADOrganizationalUnit -Name 'Legacy' -Path $baseOU -ProtectedFromAccidentalDeletion $false
    Write-Host "[+] OU: $legacyOU"
}

# --- 1. Computers ---
$computers = @(
    @{Name='SKY-PC02';  OS='Windows 10 Pro'},
    @{Name='SKY-PC03';  OS='Windows 10 Pro'},
    @{Name='SKY-PC04';  OS='Windows 10 Pro'},
    @{Name='SKY-PC05';  OS='Windows 11 Pro'},
    @{Name='SKY-APP01'; OS='Windows Server 2022'}
)
foreach ($c in $computers) {
    if (-not (Get-ADComputer -Filter "Name -eq '$($c.Name)'" -ErrorAction SilentlyContinue)) {
        New-ADComputer -Name $c.Name -Path $legacyOU -OperatingSystem $c.OS -Enabled $true
        Write-Host "[+] computer: $($c.Name)"
    }
}

# --- 2. Groups ---
foreach ($g in 'GG_Helpdesk','GG_ServerOps','GG_Tier1Admins') {
    if (-not (Get-ADGroup -Filter "Name -eq '$g'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path $legacyOU
        Write-Host "[+] group: $g"
    }
}

# --- 3. Users ---
foreach ($u in 'helpdesk01','helpdesk02','itadmin02','svcops01') {
    if (-not (Get-ADUser -Filter "Name -eq '$u'" -ErrorAction SilentlyContinue)) {
        New-ADUser -Name $u -SamAccountName $u -Path $legacyOU `
            -AccountPassword $InitPassword -Enabled $false -PasswordNeverExpires $true
        Write-Host "[+] user: $u"
    }
}

# --- 4. Group membership ---
Add-ADGroupMember -Identity GG_Helpdesk    -Members helpdesk01,helpdesk02
Add-ADGroupMember -Identity GG_ServerOps   -Members svcops01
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
$sidItAdmin   = (Get-ADUser  itadmin02).SID
$sidServerOps = (Get-ADGroup GG_ServerOps).SID
$sidTier1     = (Get-ADGroup GG_Tier1Admins).SID

$dnItAdmin      = (Get-ADUser  itadmin02).DistinguishedName
$dnServerOps    = (Get-ADGroup GG_ServerOps).DistinguishedName
$dnApp01        = (Get-ADComputer SKY-APP01).DistinguishedName
$dnDomainAdmins = (Get-ADGroup 'Domain Admins').DistinguishedName

# GG_Helpdesk --ForceChangePassword--> itadmin02
Grant-AdAcl -TargetDN $dnItAdmin      -Sid $sidHelpdesk  -Rights ExtendedRight -ObjectType $ForceChangePwdGuid
# itadmin02 --GenericAll--> GG_ServerOps
Grant-AdAcl -TargetDN $dnServerOps    -Sid $sidItAdmin   -Rights GenericAll
# GG_ServerOps --GenericWrite--> SKY-APP01
Grant-AdAcl -TargetDN $dnApp01        -Sid $sidServerOps -Rights GenericWrite
# GG_Tier1Admins --GenericAll--> Domain Admins
Grant-AdAcl -TargetDN $dnDomainAdmins -Sid $sidTier1     -Rights GenericAll

Write-Host ""
Write-Host "[done] objects and ACEs created."

<#
=== Cleanup (revert) ===
$baseOU   = (Get-ADOrganizationalUnit -Filter 'Name -eq "SkyLogis-Lab"').DistinguishedName
$legacyOU = "OU=Legacy,$baseOU"
# 1) The ACE on Domain Admins is outside the Legacy OU, remove it manually first
$da  = (Get-ADGroup 'Domain Admins').DistinguishedName
$sid = (Get-ADGroup GG_Tier1Admins).SID
$acl = Get-Acl "AD:\$da"
$acl.Access | Where-Object { $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]) -eq $sid } | ForEach-Object { $acl.RemoveAccessRule($_) | Out-Null }
Set-Acl "AD:\$da" $acl
# 2) Remove the objects created above. Computers are removed by name only (never by OU search):
#    a real server may have been joined into this OU.
'SKY-PC02','SKY-PC03','SKY-PC04','SKY-PC05','SKY-APP01' | ForEach-Object { Get-ADComputer -Filter "Name -eq '$_'" -SearchBase $legacyOU | Remove-ADComputer -Confirm:$false }
Get-ADUser  -SearchBase $legacyOU -Filter 'Name -like "*"' | Remove-ADUser  -Confirm:$false
Get-ADGroup -SearchBase $legacyOU -Filter 'Name -like "*"' | Remove-ADGroup -Confirm:$false
# 3) Delete the OU only after it is empty
Set-ADOrganizationalUnit $legacyOU -ProtectedFromAccidentalDeletion $false
Remove-ADOrganizationalUnit $legacyOU -Confirm:$false
#>

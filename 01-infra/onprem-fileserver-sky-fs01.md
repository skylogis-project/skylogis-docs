# 온프레미스 파일 서버 — SKY-FS01

> **담당:** R-WIN · **코드:** `infra/onprem/servers/sky-fs01/` (생성 예정) · **근거:** `../00-ssot/project-plan.md` §3, D-54 · **상태:** 구축 대기 (기준일 2026-12-08)
> 서버망 `10.20.30.0/24`, IP `10.20.30.40`. DC·DB·API와 같은 서브넷이므로 pfSense를 거치지 않는다.

## 1. 개요

| 항목 | 값 |
| --- | --- |
| 호스트명 | `SKY-FS01` |
| OS | Ubuntu Server 24.04 LTS |
| VM 사양 | 1 vCPU / 1 GiB RAM / 20 GB 디스크 (노트북 A) |
| IP | `10.20.30.40` (서버망 `DC` 세그먼트) |
| 역할 | Samba 파일 공유 — `Finance` 결산 자료, 포털 다운로드 양식 |
| AD 조인 | `skylogis.local` 도메인 멤버 |
| 에이전트 | Wazuh Agent → `SKY-SIEM01` (`10.20.40.10:1514`) |

## 2. Samba 공유 구성

| 공유명 | 경로 | 접근 권한 | 용도 |
| --- | --- | --- | --- |
| `Finance` | `/srv/samba/finance` | `SKYLOGIS\Domain Users` 읽기, `SKYLOGIS\Domain Admins` 전체 | 모기업 제출 결산 파일 (D-38 → D-54) |
| `Downloads` | `/srv/samba/downloads` | `SKYLOGIS\Domain Users` 읽기 | 포털 다운로드 양식 원본 |

### 2.1 smb.conf 핵심 설정

```ini
[global]
   workgroup = SKYLOGIS
   realm = SKYLOGIS.LOCAL
   security = ADS
   idmap config * : range = 10000-20000

[Finance]
   path = /srv/samba/finance
   read only = yes
   write list = @"SKYLOGIS\domain admins"
   vfs objects = full_audit
   full_audit:prefix = %u|%I|%m|%S
   full_audit:success = open read write renameat unlinkat
   full_audit:failure = none
   full_audit:facility = local5
   full_audit:priority = notice

[Downloads]
   path = /srv/samba/downloads
   read only = yes
   write list = @"SKYLOGIS\domain admins"
   vfs objects = full_audit
   full_audit:prefix = %u|%I|%m|%S
   full_audit:success = open read write renameat unlinkat
   full_audit:failure = none
   full_audit:facility = local5
   full_audit:priority = notice
```

## 3. 호스트 방화벽 (UFW)

```
ufw allow from 10.20.20.0/24 to any port 445 proto tcp comment 'WORK SMB'
ufw allow from 10.20.30.0/24 to any port 445 proto tcp comment 'SRV SMB'
ufw allow from 10.20.30.10 to any port 22 proto tcp comment 'DC SSH mgmt'
ufw allow from 10.20.40.10 to any port 1514 proto tcp comment 'Wazuh agent'
ufw default deny incoming
```

## 4. Wazuh FIM 감시

```xml
<syscheck>
  <directories check_all="yes" whodata="yes">/srv/samba/finance</directories>
  <directories check_all="yes" whodata="yes">/srv/samba/downloads</directories>
</syscheck>
```

파일 변조(4단계 워터링홀, 5단계 랜섬 모사) 시 Wazuh FIM `syscheck` 경보가 발생한다. `whodata="yes"`는 `auditd`에 의존한다 — 2026-12-10에 `auditd`를 설치(`apt install auditd`)하고 Wazuh Agent를 재시작하여 whodata(변경 주체 계정 정보)가 기록되도록 했다.

## 5. 킬체인 관련

| 단계 | 행위 | 경로 |
| --- | --- | --- |
| 4단계 | 모기업 결산 파일 오염 | `\\SKY-FS01\Finance` (DA 권한으로 접근) |
| 5단계 | `.SKYLOCK` 확장자 변경 (랜섬 모사) | `\\SKY-FS01\Finance` 내 파일 대상 |

기존 `\\SKY-DC01\Finance`(D-38)에서 이전. DA 장악 후 별도 호스트 로그인이 필요하므로 포렌식 추적 포인트가 증가한다.

## 6. 구축 절차 (요약)

1. 노트북 A에서 Ubuntu Server 24.04 VM 생성 (1 vCPU/1GB/20GB)
2. 네트워크: VMnet `DC` 세그먼트 연결, 고정 IP `10.20.30.40/24`, GW `10.20.30.1`
3. `apt install samba winbind krb5-user` → AD 도메인 조인 (`net ads join`)
4. Samba 공유 생성 + `smb.conf` 적용
5. UFW 방화벽 설정
6. Wazuh Agent 설치 + FIM 설정
7. 더미 결산 파일 배치 (`SkyGroup_Closing_2026Q4.xlsx` 등)

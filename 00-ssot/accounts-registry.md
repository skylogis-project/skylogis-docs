# 하늘로지스 계정 및 자격증명 대장 (SSOT)

> **보안 원칙:** 이 레포는 반드시 **Private**을 유지한다. 랩 실습 전용 계정과 실습용 비밀번호만 직접 기록한다(`decision-log.md` D-20). 실제 AWS Access Key, SSH 개인키, WireGuard 개인키, 팀원 개인 계정·개인 이메일·개인 공인 IP는 기록하지 않고 `<PLACEHOLDER>`로 둔다.
> **표기:** `<미정: 담당>` = 아직 정해지지 않음. 값을 정하면 이 문서를 먼저 갱신한다. 기준일 2026-12-05.

## 1. AD 도메인 계정 (`skylogis.local`)

### 1.1 명명 규칙 (D-11)

| 속성 | 규칙 | 예 |
| --- | --- | --- |
| `sAMAccountName` | 사번 `EMP-###` | `EMP-001` |
| `UserPrincipalName` | `<사번>@skylogis.local` | `EMP-001@skylogis.local` |
| `mail` | `employees.work_email` (`@skylogis.co`) | `lee.jh@skylogis.co` |
| `employeeID` / `Name` / `Department` | `employees`의 사번 / 이름 / 부서 | `EMP-001` / 이준호 / 물류운영팀 |
| 서비스 계정 | `svc_<용도>` | `svc_backup` |
| 배치 | `OU=SkyLogis-Lab,DC=skylogis,DC=local` | — |

> 계획서 v2.0 원문에 나오는 `lee.jh`, `kim.jh2`는 메일 주소 로컬파트다. 문서에서는 `EMP-011 (kim.jh2)`처럼 병기한다.

### 1.2 시나리오 핵심 계정

| 계정 | 이름 / 메일 | 소속·권한 | 상태 | 비밀번호 (실습용) | 시나리오 용도 |
| --- | --- | --- | --- | --- | --- |
| `Administrator` | — | Domain Admins | 활성 | `Sky@1234` | AD 구축·관리. 3단계 PtH 최종 목표. DC DSRM 복구 암호 동일(`Sky@1234`). 노션 '계정 정보' 반영, 사용자 확정 2026-12-05 |
| `EMP-001` | 이준호 / `lee.jh@skylogis.co` | 물류운영팀, `GG_Logistics` | 활성 | `SkyUser01!` | 2단계 **발신자 사칭 대상** (주소만 위조, 계정 자체는 미사용) |
| `EMP-014` | 강현우 / `kang.hw@skylogis.co` (D-33) | 경영지원팀, `GG_Finance` | 활성 | `SkyUser14!` | 2단계 **피싱 수신자**, `SKY-PC01` 일상 로그온 사용자. 결산 실무 담당 |
| `EMP-011` | 김정훈 / `kim.jh2@skylogis.co` | IT운영팀, `GG_ITOps` (퇴사 처리 누락) | **활성 유지** (미삭제·미비활성) | `Password1` — rockyou.txt 약한 암호 | 3단계 Kerberoasting 크랙 대상 (퇴사자 SPN) |
| `svc_backup` | 백업 서비스 | **Domain Admins** (과도 권한), SPN 등록 | 활성, 암호 만료 없음 | `Qwerty123` — rockyou.txt 약한 암호 | 3단계 Kerberoasting → DC 장악. 예약작업 `SkyLogis_DB_Backup`에 `backup_admin` 평문 credential 보관 (D-39) |
| `svc_wms` | WMS 연동 서비스 | Domain Users, SPN 등록 | 활성 | `vK8$mQ2#xL9&nR4@wT7!pY1^jU` — 25자 무작위(크랙 불가) | 정상 서비스 4769 기준선, 크랙 실패 대조군 |

### 1.3 SPN·암호화 설정 (확정)

| 계정 | SPN | `msDS-SupportedEncryptionTypes` | 의도 |
| --- | --- | --- | --- |
| `EMP-011` | `HTTP/sky-test01.skylogis.local` | `0x4` (RC4만) | 4769 암호화 유형 `0x17` 증적 확보 |
| `svc_backup` | `backup/SKY-DC01.skylogis.local` | `0x4` (RC4만) | 동일 |
| `svc_wms` | `HTTP/wms.skylogis.local` | `0x18` (AES) | 정상 기준선 |

### 1.4 직원 명부 → AD 계정 (D-12)

```mermaid
flowchart LR
  subgraph OU["OU=SkyLogis-Lab"]
    E1["EMP-001~006"] --> GL["GG_Logistics"]
    E2["EMP-007~009"] --> GC["GG_CustomerSupport"]
    E3["EMP-010~012"] --> GI["GG_ITOps"]
    E4["EMP-013~017"] --> GF["GG_Finance"]
    E5["EMP-018~020"] --> GS["GG_Security"]
    GL --> DL["DL_Shipment_Read"]
    GC --> DL
    K["EMP-011 kim.jh2<br/>퇴사자 · SPN · RC4 · 약한 암호"]
    SB["svc_backup<br/>SPN · RC4 · 약한 암호"]
    SW["svc_wms<br/>SPN · AES · 강한 암호"]
  end
  E3 -.- K
  SB ==> DA["Domain Admins"]
  classDef weak fill:#fde2e2,stroke:#c0392b
  class SB,K weak
```

`employees` 20명 전원을 AD에 만든다. 시나리오 계정(§1.2)만 활성화하고 나머지는 비활성으로 두어도 BloodHound 그래프에는 나타난다.

| 부서 | 사번 | 인원 | 글로벌 보안 그룹 | 배송 조회 그룹 |
| --- | --- | --- | --- | --- |
| 물류운영팀 | `EMP-001`~`EMP-006` | 6 | `GG_Logistics` | `DL_Shipment_Read` 구성원 |
| 고객지원팀 | `EMP-007`~`EMP-009` | 3 | `GG_CustomerSupport` | `DL_Shipment_Read` 구성원 |
| IT운영팀 | `EMP-010`~`EMP-012` | 3 | `GG_ITOps` | — |
| 경영지원팀 | `EMP-013`~`EMP-017` | 5 | `GG_Finance` (신규) | — |
| 정보보안팀 | `EMP-018`~`EMP-020` | 3 | `GG_Security` | — |

<details>
<summary>직원 명부 전체 (DB 명세서 ④와 동일)</summary>

| 사번 | 이름 | 부서 | 메일 | 내선 |
| --- | --- | --- | --- | --- |
| EMP-001 | 이준호 | 물류운영팀 | lee.jh@skylogis.co | 2101 |
| EMP-002 | 김수빈 | 물류운영팀 | kim.sb@skylogis.co | 2102 |
| EMP-003 | 박정우 | 물류운영팀 | park.jw@skylogis.co | 2103 |
| EMP-004 | 최예린 | 물류운영팀 | choi.yr@skylogis.co | 2104 |
| EMP-005 | 정동현 | 물류운영팀 | jung.dh@skylogis.co | 2105 |
| EMP-006 | 한지민 | 물류운영팀 | han.jm@skylogis.co | 2106 |
| EMP-007 | 오세진 | 고객지원팀 | oh.sj@skylogis.co | 2107 |
| EMP-008 | 윤서연 | 고객지원팀 | yoon.sy@skylogis.co | 2108 |
| EMP-009 | 송민재 | 고객지원팀 | song.mj@skylogis.co | 2109 |
| EMP-010 | 임태윤 | IT운영팀 | lim.ty@skylogis.co | 2110 |
| EMP-011 | 김정훈 | IT운영팀 | kim.jh2@skylogis.co | 2111 |
| EMP-012 | 조은서 | IT운영팀 | cho.es@skylogis.co | 2112 |
| EMP-013 | 박지영 | 경영지원팀 | park.jy@skylogis.co | 2113 |
| EMP-014 | 강현우 | 경영지원팀 | kang.hw@skylogis.co | 2114 |
| EMP-015 | 이수진 | 경영지원팀 | lee.sj@skylogis.co | 2115 |
| EMP-016 | 정하나 | 경영지원팀 | jung.hn@skylogis.co | 2116 |
| EMP-017 | 백지훈 | 경영지원팀 | baek.jh@skylogis.co | 2117 |
| EMP-018 | 신우진 | 정보보안팀 | shin.wj@skylogis.co | 2118 |
| EMP-019 | 류성민 | 정보보안팀 | ryu.sm@skylogis.co | 2119 |
| EMP-020 | 문혜진 | 정보보안팀 | moon.hj@skylogis.co | 2120 |

</details>

### 1.5 BloodHound 시각화용 데코이 (사용자 확정 2026-12-07, 이름·비활성 변경 사용자 확정 2026-12-09)

발표용 그래프 밀도·ACL 공격 경로 보강용. **실제 공격 경로(Kerberoasting→PtH→DA)와 무관**하며, 실 머신이 없어 `HasSession` 엣지는 생기지 않는다. `OU=Legacy,OU=SkyLogis-Lab`(구 `Decoys`)에 모아 cleanup을 쉽게 한다. 이름에 decoy·Lab 등 제작 의도가 드러나지 않게 운영 문체로 지었다(공격자가 LDAP·BloodHound로 읽는 값). 생성 스크립트: `infra/onprem/servers/sky-dc01/enrich-ad-bloodhound.ps1`.

| 종류 | 객체 | 비밀번호 (실습용) | 비고 |
| --- | --- | --- | --- |
| 사용자 | `helpdesk01`, `helpdesk02`, `itadmin02`, `svcops01` (구 `decoy-help01`·`decoy-help02`·`decoy-itadmin01`·`decoy-svcops01`) | `Welcome@2026!` (공통, 사용자 승인 방침 2026-12-09) | **비활성(`Enabled=False`)** — 로그인 불가, 그래프·ACL 엣지는 그대로 보임. 암호 만료 없음 |
| 그룹 | `GG_Helpdesk`, `GG_ServerOps`, `GG_Tier1Admins` | — | `GG_Helpdesk`→`GG_Tier1Admins` 중첩 |
| 컴퓨터 | `SKY-PC02`~`05`, `SKY-APP01` | — | 노드만 (실 머신 없음). **`SKY-FS01`은 실제 파일 서버(D-54)라 목록에서 제외** — 이름이 겹치면 도메인 조인이 decoy 개체를 재사용해 실제 FS01에 ACE가 붙는다 |

ACL 엣지: `GG_Helpdesk`→(ForceChangePassword)→`itadmin02`→(GenericAll)→`GG_ServerOps`→(GenericWrite)→`SKY-APP01`, `GG_Tier1Admins`→(GenericAll)→`Domain Admins`. SharpHound 재수집 시 DFIR 분석팀에 "데코이"임을 공유한다.

## 2. 메일 계정 (`SKY-DC01` hMailServer, 도메인 `skylogis.co`)

> hMailServer 관리자 비밀번호: `Skymail@1234`

| 메일박스 | 용도 | 비밀번호 (실습용) |
| --- | --- | --- |
| `kang.hw@skylogis.co` (EMP-014 강현우, D-33) | `SKY-PC01` Thunderbird IMAP | `SkyMail14!` |
| `lee.jh@skylogis.co` | 사칭 발신 주소 (정상 메일 기준선용 메일박스) | `SkyMail01!` |
| `finance@skygroup.co` | 외부 모기업 주소 (메일박스 없음, 시나리오 표기용) | — |

## 3. 데이터베이스 계정 (`SKY-DB01` · `skylogis_db`)

```mermaid
flowchart LR
  WEB["웹 EC2<br/>webapp_user@%"] -->|SELECT| T1["shipments · shipment_events<br/>partners · partner_contacts<br/>logistics_centers · portal_downloads<br/>v_partner_manager"]
  WEB -->|"SELECT · 최소권한 위반<br/>(뷰 전환 후 회수 누락)"| T2["employees"]
  WEB -.->|"ERROR 1142"| T3[("shipment_recipients<br/>고객 개인정보")]
  WEB -.->|"ERROR 1142"| T4[("partner_accounts<br/>로그인 자격증명")]
  API["SKY-API01<br/>customer_api@10.20.30.30"] -->|SELECT| T3
  API2["SKY-API01<br/>partner_api@10.20.30.30"] -->|"SELECT · UPDATE 3열"| T4
  LOCAL["로컬 관리자<br/>sudo mysql"] --> ALL["skylogis_db 전체"]
```

| DB 계정@호스트 | 허용 (SELECT) | 차단 | 비밀번호 (실습용) | 사용처 / 비고 |
| --- | --- | --- | --- | --- |
| 로컬 관리자 (`sudo mysql`, auth_socket) | 전체 | — | 소켓 인증 (암호 없음) | `SKY-DB01` 로컬 관리 전용 |
| `'webapp_user'@'%'` | `shipments`, `shipment_events`, `partners`, `partner_contacts`, `logistics_centers`, `employees`, `portal_downloads`, `v_partner_manager` | `shipment_recipients`, `partner_accounts` | `W3bApp2025!` | 웹 EC2 `/etc/skylogis/application.properties` **평문 저장**(①-2 조회 표적). 5단계에 `@'10.30.20.10'` + 최소권한 + 교체 |
| `'customer_api'@'10.20.30.30'` | `shipment_recipients` | 그 외 | `CustApi#2025` | `SKY-API01` 전용 (`api.env`) — 고객 수취인 조회 |
| `'partner_api'@'10.20.30.30'` | `partner_accounts` (+ `UPDATE (failed_count, locked, last_login_at)`) | 그 외 | `PartApi#2026` | `SKY-API01` 전용 — 파트너 로그인 인증. 포털이 API에 위임, `webapp_user` 직접 접근 없음 (D-52, 사용자 확정 2026-12-07) |
| `'backup_admin'@'10.20.30.10'` | `skylogis_db` 전체 (`ALL PRIVILEGES`) — 과도 권한 | — | `Backup@Sky2026!` | DC `svc_backup` 예약작업 명령줄에 평문 보관 (D-39). 5단계에 최소 권한(`SELECT` 한정, `shipment_recipients` 제외) + 비밀번호 교체 |

> 웹서버 설계서 V1.2의 `sky_portal_app` / `SkyLogis!2026#DbProd`는 폐기(D-06). 문서·코드에서 발견하면 고치기 전에 보고한다(`AGENTS.md` §3).

## 4. 인프라 · 보안 솔루션 관리 계정

| 자산 | 접속 방식 / URL | 계정 | 비밀번호 (실습용) | 비고 |
| --- | --- | --- | --- | --- |
| `SKY-FW01` | Web UI `https://10.20.40.1` (관리자 호스트 `10.20.40.201`에서만) | `admin` | `Sky@1234` | FW/IDS·WireGuard. 노션 '계정 정보' 반영, 사용자 확정 2026-12-05 |
| `SKY-SIEM01` | Dashboard `https://10.20.40.10` | `admin` | `9gq2p+O?eqC4G1QsXAbCPv6EENGvy?38` | Wazuh 대시보드. 노션 '계정 정보'(Wazuh admin) 반영, 사용자 확정 2026-12-05 |
| `SKY-SIEM01` AI 수집 계정 | SSH `10.20.40.10:22` (`SKY-AI01`에서) | `alertfetch` (`wazuh` 그룹만, sudo 없음) | SSH 키 인증 전용 (비밀번호 로그인 비활성). 키 쌍은 `SKY-AI01`에서 생성 → 공개키를 `SKY-SIEM01`에 등록 | D-44 확정(2026-12-07). 기존 `skysiem` 겸용 중단, 최소권한 원칙. D-57(2026-12-17)로 AI 서버가 로컬 `oMLX` 서버로 대체되어 현재 사용 여부는 확인 불가(사용자 2026-12-17) |
| `SKY-SIEM01` OS | 콘솔 / SSH (관제망 내부) | `skysiem` (sudo 가능, `wazuh` 그룹) | `rapa6074` | Ubuntu 관리자. OS 호스트명 `skysiem`. 노션 '계정 정보' 반영, 사용자 확정 2026-12-05 |
| `SKY-AI01` OS | 노트북 C 콘솔 (관제망 격리 모드에서는 원격 접속 차단) | `sky-ai01` | `rapa6074` | Ubuntu 관리자. OS 호스트명 `sky-ai01`, 작업 폴더 `/home/sky-ai01/skylogis-ai`. 사용자 확정 2026-12-05. **이전 구조(노트북 C) 기록**: D-57(2026-12-17)로 AI 서버가 로컬 `oMLX` 서버로 대체되어 현행 AI 서버의 OS 계정은 아래 행 |
| `SKY-AI01` OS (현행, macOS) | 콘솔 / SSH | `gu` | `<미정>` | macOS 사용자 계정. 작업 폴더 `~/skylogis-ai-v2`. D-57, 사용자 확정 2026-12-17. 비밀번호는 이 문서에 적지 않았다 |
| `SKY-DB01` OS | 콘솔 / SSH | `skyadmin` | `Sky@1234` | Ubuntu 관리자. 노션 '계정 정보' 반영, 사용자 확정 2026-12-05 |
| `SKY-API01` OS | 콘솔 / SSH | `skyapi` | `Sky@1234` | 앱 경로 `/home/skyapi/skylogis-api`. 사용자 확정 2026-12-05 |
| `SKY-FS01` OS | 콘솔 / SSH | `skyfs` | `Sky@1234` | Samba 파일 서버. AD 도메인 조인, Wazuh Agent. 사용자 확정 2026-12-08 (D-54) |
| `SKY-PC01` 도메인 로그온 (**주 사용**) | 콘솔 (도메인 로그인) | `SKYLOGIS\Administrator` (도메인) | `Sky@1234` | **평상시 주로 사용하는 계정.** 도메인 `Administrator`(§1.2)와 동일. 사용자 확정 2026-12-05 |
| `SKY-PC01` 로컬 | 콘솔 | `localadmin` (로컬) | `kisec123` | 보조 로컬 관리자. 공격 경로: `GG_ITOps` → 로컬 Administrators (D-35), 크랙한 `EMP-011`로 획득. 사용자 확정 2026-12-05 |
| `skylogis-web-ec2` | **SSM Session Manager 전용** (SSH 22 차단) | IAM `skylogis-web-role` | 해당 없음 (키 없음) | 앱 서비스 계정 `skylogis` (uid/gid 1500, nologin) |
| `skylogis-gw-ec2` | SSM Session Manager | IAM `skylogis-gw-role` | 해당 없음 | WireGuard 개인키는 SSM `/skylogis/*` |
| 파트너 포털 계정 (`partner_accounts`) | `https://skylogis.co/login` | `partner001` (`partner_id` 1 세종물류-001) | `SkyPartner2026!` | DB에는 bcrypt(cost 12) 해시만 저장. 5회 실패 시 `locked = 1` (D-47). 해제는 DB 로컬 관리자 SQL(`onprem-servers-dc-db-api.md` §3.2.2). DB 비의존 데모 계정 `partner01`은 포털 로그인 위임 배포(D-52)로 폐기 (사용자 확정 2026-12-08) |
| AWS 계정 | 콘솔 / CLI | `<PLACEHOLDER>` | — | Access Key 기록 금지. CI는 OIDC Role만 사용 |
| `kali-attacker` | 로컬 | `kali` | `<미정: R-ATK>` | 공격자 머신 |

## 5. 비밀값 보관 위치 (레포 밖)

| 비밀값 | 보관 위치 |
| --- | --- |
| AWS 자격증명 | 각자 로컬 AWS CLI 프로필 (레포 금지) |
| WireGuard 개인키 (AWS 측) | SSM Parameter Store `SecureString` `/skylogis/*` |
| WireGuard 개인키 (pfSense 측) | `SKY-FW01` 설정 백업 파일 (레포 금지, `.gitignore`의 `*.key`) |
| `terraform.tfvars` (허용 공인 IP 포함) | R-AWS 담당자 로컬 + CI Secret `TFVARS` |
| 팀원 공인 IP | `terraform.tfvars`에만 기록 |

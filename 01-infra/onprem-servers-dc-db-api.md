# 온프레미스 서버망 — SKY-DC01 · SKY-DB01 · SKY-API01

> **담당:** R-WIN (§1 DC) · R-DB (§2 DB, §3 API) · **코드:** `infra/onprem/servers/` (`sky-dc01/`, `sky-db01/`, `sky-api01/`) · **상태:** 구축 진행 중 (2026-12-05)
> 서버망 `10.20.30.0/24`, GW `10.20.30.1`. 세 서버 간 통신은 pfSense를 거치지 않으므로 **호스트 방화벽·DB 권한·호스트 로그**가 통제와 증거의 중심이다.

## 0. 서버망 구성과 통신

서버망 내부 통신은 pfSense를 거치지 않는다. 밖에서 들어오는 연결만 Suricata가 본다.

```mermaid
flowchart LR
  WEB["웹 EC2 · 터널"] -->|"webapp_user · 3306<br/>5000"| FW["SKY-FW01<br/>DC 인터페이스 10.20.30.1<br/>Suricata 관측"]
  PC["업무망 PC"] -->|"AD · 메일"| FW
  subgraph SRV["서버망 10.20.30.0/24"]
    DC["SKY-DC01<br/>AD DS · DNS · Kerberos<br/>hMailServer"]
    DB[("SKY-DB01<br/>MySQL skylogis_db")]
    API["SKY-API01<br/>FastAPI 5000"]
    API -->|"customer_api · 3306"| DB
    DC -->|"svc_backup 예약작업<br/>backup_admin 평문 D-39"| DB
  end
  FW --> DC
  FW --> DB
  FW --> API
```

## 1. SKY-DC01 (Windows Server 2022, `10.20.30.10`)

### 1.1 역할

| 기능 | 설정 |
| --- | --- |
| AD DS | 포리스트·도메인 `skylogis.local`, NetBIOS `SKYLOGIS`, 기능 수준 2016 |
| DNS | AD 통합 영역, 전달자 → `10.20.30.1` |
| 시각 | `w32tm /config /manualpeerlist:10.20.30.1 /syncfromflags:manual /reliable:yes`, VM 시간 동기화 끔, 시간대 `UTC`(2026-12-15 변경, §1.4) |
| 메일 | hMailServer — 도메인 `skylogis.co`, SMTP 25/587, IMAP 143 |
| 파일 공유 | `\\SKY-FS01\Finance`로 이전 (D-54). 기존 `\\SKY-DC01\Finance`(D-38)는 폐기. 상세 → `onprem-fileserver-sky-fs01.md` |
| 자원 | 2 vCPU / 4GiB / 64GB |

### 1.2 계정·그룹 구성

`00-ssot/accounts-registry.md` §1을 따른다. 구성 순서:

1. OU `OU=SkyLogis-Lab,DC=skylogis,DC=local` 생성
2. 글로벌 보안 그룹 `GG_Logistics`, `GG_CustomerSupport`, `GG_ITOps`, **`GG_Finance`**, `GG_Security` + 도메인 로컬 그룹 `DL_Shipment_Read`(구성원 `GG_Logistics`, `GG_CustomerSupport`)
3. `SKY-DB01`에서 내보낸 `employees.csv`(20행, UTF-8)로 직원 계정 생성 — `sAMAccountName`·`employeeID` = 사번, `mail` = `work_email`
4. 시나리오 계정 활성화·암호 설정: 피싱 수신자, `EMP-001`, `EMP-011`
5. 서비스 계정 `svc_backup`(Domain Admins), `svc_wms` 생성 + SPN·암호화 유형(`accounts-registry.md` §1.3)

```powershell
# 4~5단계 요지 (값은 accounts-registry.md에서 가져옴)
Set-ADUser -Identity 'EMP-011' -ServicePrincipalNames @{Add='HTTP/sky-test01.skylogis.local'}
Set-ADUser -Identity 'EMP-011' -Replace @{'msDS-SupportedEncryptionTypes'=4}
New-ADUser -Name 'svc_backup' -SamAccountName 'svc_backup' -Path 'OU=SkyLogis-Lab,DC=skylogis,DC=local' `
  -AccountPassword (Read-Host -AsSecureString 'svc_backup password') -Enabled $true -PasswordNeverExpires $true
Add-ADGroupMember -Identity 'Domain Admins' -Members 'svc_backup'
Set-ADUser -Identity 'svc_backup' -ServicePrincipalNames @{Add='backup/SKY-DC01.skylogis.local'}
Set-ADUser -Identity 'svc_backup' -Replace @{'msDS-SupportedEncryptionTypes'=4}
```

> 기존 'AD 계정·그룹 구성 기록'의 1차 적용분(구 명부 8·5·4·3명)은 명부가 다르므로 정리 후 재적용한다(D-12). 그룹 검수 기대값: 직접 사용자 수 6·3·3·5·3, `DL_Shipment_Read` 재귀 사용자 9명.

6. (선택) BloodHound 발표 시각화용 데코이 객체 — `OU=Legacy,OU=SkyLogis-Lab`에 컴퓨터·사용자(비활성)·그룹·ACL 엣지 생성(컴퓨터는 실제 `SKY-FS01` 제외). 스크립트 `infra/onprem/servers/sky-dc01/enrich-ad-bloodhound.ps1`, 계정은 `accounts-registry.md` §1.5. 실 공격 경로와 무관하며 실행 후 DC에서 스크립트 삭제(포렌식 오염 방지).

### 1.3 감사 정책 (GPO `SKY-Audit-DC`, Default Domain Controllers Policy에 연결)

| 하위 범주 | 설정 | 이벤트 / 시나리오 |
| --- | --- | --- |
| Kerberos Service Ticket Operations | 성공·실패 | **4769** (암호화 유형 `0x17` = RC4 → Kerberoasting) |
| Kerberos Authentication Service | 성공·실패 | 4768 |
| Credential Validation | 성공·실패 | 4776 (NTLM → PtH) |
| Logon | 성공·실패 | **4624 Type 3** (PtH·횡적 이동), 4625 |
| Directory Service Access | 성공 + 도메인 개체 SACL(Everyone, Read Property) | **4662** (SharpHound LDAP 질의) |
| Process Creation (+ 명령줄) | 성공 | 4688 |
| Security Group Management / User Account Management | 성공 | 4728/4732/4756, 4720/4738 |
| Audit Policy Change / 로그 삭제 | 성공 | 4719, **1102** |
| PowerShell | Script Block Logging + Module Logging (`ModuleNames = *`, 2026-12-10 추가) | 4104, 4103, 4100 |

DC에도 Sysmon(`SKY-PC01`과 같은 설정)과 Wazuh Agent(`SKY-DC01`, Security·Sysmon·PowerShell·System·Directory Service·hMailServer 채널)를 설치한다. 2026-12-10에 Directory Service 채널과 hMailServer `localfile`을 에이전트 `ossec.conf`에 추가하고, PowerShell `ModuleLogging\ModuleNames` 레지스트리에 `*`를 등록했다.

> **2026-12-10 Sysmon 보완 (`SKY-DC01`, 사용자 확인):** `12/06` 설정 변경 이후 `C:\Windows\sysmon-config.xml`에 `ProcessCreate` 그룹이 중복되어 ID 1 수집이 중단되어 있었다. 중복 `ProcessCreate` 그룹을 통합하고 `RegistryEvent`(ID 12·13)를 추가했다(`FileCreateStreamHash` ID 15는 다운로드 시에만 발생하는 기존 `include` 규칙 유지). 수정 전 백업은 `C:\Windows\sysmon-config.xml.bak-20261210`에 보관했으며, 적용 후 로컬 Sysmon 로그와 Wazuh 매니저(`archives.json`)에서 ID 1·12·13·15 수신을 확인했다. DC01 ID 1이 모든 프로세스를 기록하므로 수 시간~1일 뒤 이벤트량과 에이전트 부하를 점검한다.

### 1.4 hMailServer (의도적 미흡 설정)

| 설정 | 기준선 값 | 의도 |
| --- | --- | --- |
| 로컬→로컬 SMTP 인증 요구 | **끔** | 내부 주소(`lee.jh@skylogis.co`) 발신 위조 허용 (2단계) |
| 첨부 차단 | 없음 | `.zip` 수신 허용 |
| IP 범위 | 업무망·서버망 내부 + `10.30.20.10`(웹 EC2, D-36) SMTP 허용 | 포털 알림 메일 업무 정당화 — 공격자가 악용 |
| 로그 | SMTP·IMAP 로그 켬 (`C:\Program Files (x86)\hMailServer\Logs\`) → Wazuh `localfile` | 수신 시각·발신 IP 증거 |

> **2026-12-15 시간대 수정 (`SKY-DC01`, 사용자 적용):** Windows 시간대가 `Pacific Standard Time`(UTC−8)이어서 hMailServer 로그 시각이 Wazuh 매니저(UTC) 수신 시각보다 8시간 늦게 기록되고 있었다. SIEM 보관분(`2026/Dec/ossec-archive-10.json.gz`)의 `hmailserver_2026-12-10.log` IMAPD 408줄이 전부 −8시간이었고(시계 자체는 정확, 수신 지연은 수 초), 사용자가 `tzutil /s "UTC"`로 시간대를 `UTC`로 바꾼 뒤 `2026-12-15T02:18Z`경 hMailServer 서비스를 재시작했다. 새 PowerShell 창에서 시각이 UTC로 표시되는 것을 사용자가 확인했다. `w32tm /resync`는 `The computer did not resync because no time data was available`로 실패했고 시계는 바꾸지 않았다. 수정 전에 기록된 로그(마지막 기록 `hmailserver_2026-12-10.log`의 `2026-12-10 01:14:59`)는 고치지 않고 보존하며, 그 시각은 UTC−8이다. **수정 후 로그 시각의 UTC 반영은 미확인이다.** 2026-12-10 이후 새 로그 파일이 없고(메일 사용이 없었다는 것이 사용자 설명), 다음 메일 사용 후 로그 시각을 파일 `LastWriteTime`·SIEM 수신 시각과 비교해 확인한다. 2026-12-15 이전 스냅샷으로 `SKY-DC01`을 되돌리면 시간대를 다시 `UTC`로 바꾼다.

## 2. SKY-DB01 (Ubuntu 24.04 + MariaDB 10.11.14, `10.20.30.20`)

### 2.1 MySQL 설정 (`/etc/mysql/mysql.conf.d/mysqld.cnf`)

```ini
[mysqld]
bind-address        = 10.20.30.20
default-time-zone   = '+00:00'
general_log         = 1
general_log_file    = /var/log/mysql/general.log
log_error           = /var/log/mysql/error.log
```

- `general_log`는 모든 쿼리를 남긴다 → ①-2 조회(`employees`)와 5단계 대량 `SELECT shipment_recipients`의 1차 증거. 실습 기간 디스크 사용량을 매일 확인한다.
- 전송 암호화: AWS 구간은 WireGuard로 갈음, MySQL TLS는 끈다(Suricata 평문 가시성). 5단계 검토 항목.

### 2.2 스키마 (`skylogis_db`, 9테이블 36,774행 + 뷰 1개)

| 테이블 | 행 수 | 주요 컬럼 | 비고 |
| --- | --- | --- | --- |
| `partners` | 200 | `partner_id`, `partner_code`, `partner_name`, `partner_type`, `contract_status`, `contracted_at`, `assigned_employee_no`(FK→`employees`) | 담당 물류운영팀 직원(EMP-001~006) 배정 → `employees` 참조 근거 |
| `partner_contacts` | 300 | `contact_id`, `partner_id`, `contact_name`, `department`, `email`(@example.com), `phone`(TEST-C-), `is_primary` | 거래처 담당자 개인정보 |
| `logistics_centers` | 2 | `center_id`, `center_code`(ICN01/EUM02), `center_name`, `region` | |
| `shipments` | 5,000 | `shipment_id`, `tracking_no`(`SL-202612-000001`~), `partner_id`, `origin_center_id`, `service_type`, `current_status`, `accepted_at`, `delivered_at` | |
| `shipment_recipients` | 5,000 | `shipment_id`(PK·FK), `recipient_name`, `recipient_phone`(TEST-R-), `postal_code`, `address_line1/2`, `delivery_note` | **고객 개인정보 — 유출 표적** |
| `shipment_events` | 26,250 | `event_id`, `shipment_id`, `event_seq`, `event_status`, `event_at`, `center_id` | 접수→집하완료→센터입고→센터출고→배송중→배송완료 |
| `portal_downloads` | 1 | `download_id`, `file_name`(`skylogis_waybill_form.zip`), `version`(1.0), `relative_path`, `sha256`, `published_at`, `is_current` | 승인 원본 해시 기록처 (초기 `NULL`) |
| `employees` | 20 | `employee_no`, `employee_name`, `department`, `work_email`, `extension_no` | 1단계 수집 대상 |
| `partner_accounts` | 1 | `login_id`(PK), `password_hash`(bcrypt, `CHAR(60)` ascii_bin), `partner_id`(FK), `failed_count`, `locked`, `last_login_at` | 파트너 포털 로그인 계정. 데모 `partner001` → `partner_id` 1 (D-47) |
| 뷰 `v_partner_manager` | 6 | `employee_no`, `employee_name`, `work_email`, `extension_no` (`employees` 중 `물류운영팀`만, DEFINER `root@localhost`) | 포털의 담당자 표시는 이 뷰로만 조회 (D-47) |

생성·시드·검수 스크립트(①~⑤)는 `infra/onprem/servers/sky-db01/`에 둔다(`skylogis_db-schema.sql`, `seed.sh`, `verify.sql`). 이미 구축된 DB에는 D-47 변경분 `migrate-partner-login.sql`, 이어서 D-52 변경분 `migrate-partner-api-segregation.sql`을 한 번씩 실행한다. 검수 기대값: 행 수 일치, `inconsistent_shipments = 0`, 부서별 6·5·3·3·3.

### 2.3 DB 계정·권한 (기준선)

```sql
CREATE USER 'webapp_user'@'%' IDENTIFIED BY '<accounts-registry §3: webapp_user>';
GRANT SELECT ON skylogis_db.shipments         TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.shipment_events   TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.partners          TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.partner_contacts  TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.logistics_centers TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.employees         TO 'webapp_user'@'%';   -- 최소권한 위반 (의도): 포털은 뷰만 쓰는데 회수 누락 (D-47)
GRANT SELECT ON skylogis_db.portal_downloads  TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.v_partner_manager TO 'webapp_user'@'%';   -- 포털 담당자 표시
-- partner_accounts(로그인 자격증명)는 webapp_user에 부여하지 않는다 — API 서버 전용 (D-52)

CREATE USER 'customer_api'@'10.20.30.30' IDENTIFIED BY '<accounts-registry §3: customer_api>';
GRANT SELECT ON skylogis_db.shipment_recipients TO 'customer_api'@'10.20.30.30';   -- 고객 수취인 조회 전담

CREATE USER 'partner_api'@'10.20.30.30' IDENTIFIED BY '<accounts-registry §3: partner_api>';
GRANT SELECT ON skylogis_db.partner_accounts TO 'partner_api'@'10.20.30.30';   -- 파트너 로그인 인증 전담 (D-52)
GRANT UPDATE (failed_count, locked, last_login_at) ON skylogis_db.partner_accounts TO 'partner_api'@'10.20.30.30';
FLUSH PRIVILEGES;
```

검증: `webapp_user`로 `SELECT COUNT(*) FROM shipment_recipients;` → `ERROR 1142`.

### 2.4 호스트 방화벽 (`ufw`) 기준선

| 규칙 | 근거 |
| --- | --- |
| `allow from 10.30.20.10 to any port 3306 proto tcp` | 웹 배송 조회 |
| `allow from 10.20.30.30 to any port 3306 proto tcp` | API 서버 |
| `allow from <관리 호스트> to any port 22 proto tcp` | 관리 |
| `allow from 10.20.30.10 to any port 3306 proto tcp` | DC `svc_backup` 예약작업 백업 (D-39) — 5단계에 제거 또는 전용 백업 서버 한정 |
| `default deny incoming` | |

### 2.5 수집 (Wazuh Agent `SKY-DB01`)

| 로그 | 형식 |
| --- | --- |
| `/var/log/mysql/general.log` | `syslog` (multi-line 주의) |
| `/var/log/mysql/error.log` | `syslog` |
| `/var/log/auth.log`, `/var/log/syslog` | `syslog` |
| `/var/log/audit/audit.log` | `audit` (auditd: `execve` `auid>=1000`, `-w /etc/mysql -p wa`) |

## 3. SKY-API01 (Ubuntu Server 24.04, `10.20.30.30`)

### 3.1 서비스

| 항목 | 값 |
| --- | --- |
| 실행 | FastAPI + Uvicorn `main:app` (고객조회 `customer_api` + 파트너 인증 `partner_auth` 라우터 통합, D-52), `--host 10.20.30.30 --port 5000 --access-log` (systemd `skylogis-api.service`) |
| 경로 | `/home/skyapi/skylogis-api/` (`customer_api.py`, `partner_auth.py`, `main.py`, `api.env`, `logs/api.log`) |
| DB 연결 | `api.env` → `customer_api`(고객조회) · `partner_api`(파트너 인증, D-52) @ `10.20.30.20:3306/skylogis_db` |
| 호출 주체 | 웹 EC2 `10.30.20.10` (WireGuard → `OPT_WG` G2) |
| 자원 | 1 vCPU / 2GB / 10GB |

### 3.2 API 명세

API 서버는 민감 데이터(고객 PII·파트너 로그인 자격증명)를 웹에서 분리해 전담한다. 두 엔드포인트 모두 네트워크로는 웹 EC2(`10.30.20.10`)만 접근할 수 있다(F-04/G2 `:5000`).

#### 3.2.1 고객 수취인 조회 (`customer_api`, D-23)

| 항목 | 값 |
| --- | --- |
| 메서드 / 경로 | `GET /api/customer/{id}` |
| `{id}` | 현재 정수. 배송 포털(`infra/cloud/portal/`의 `CustomerApiClient`)은 `shipments.shipment_id`를 넣어 호출한다. API 쪽 확정은 R-DB가 확인 |
| 현재 응답 | DB 연동 후 `200` + JSON. 이름·전화는 **API가 마스킹**해 반환한다(이름 첫 글자만 `홍**`, 전화 끝 4자리만 `*********5678`, 4자 이하 `****`). 기본 주소는 그대로. DB 오류·미연동은 `501` `{"server":"SKY-API01","code":"CUSTOMER_DB_NOT_CONNECTED"}`, 없는 ID는 `404`. 원칙: API는 포털이 화면에 보여 주는 것보다 많이 주지 않는다(사용자 확정 2026-12-09). **배포 2026-12-09(공격 시험 기간 중 작업)**: SKY-API01 재배포 후 웹 EC2에서 `curl -s http://10.20.30.30:5000/api/customer/1` → `200`, `recipient_name` `이**`, `recipient_phone` `********0001` 확인. **이 배포보다 앞선 VM 스냅샷(SRV-11 등)으로 되돌리면 마스킹이 빠진 원문 반환 상태로 돌아가므로, 복원 후 `customer_api.py` 재배포(`setup-api.sh`)와 위 curl 확인을 다시 한다** |
| 마스킹 규칙 | 포털 `RecipientInfo.maskName`·`maskPhone`과 같은 규칙(`customer_api.py` `mask_name`·`mask_phone`, 자가 검사 `test_masking.py`). 포털이 한 번 더 마스킹해도 결과가 같다(멱등). 5단계 5-①의 원문 5,000행은 여전히 DB 직접 덤프(`backup_admin`, D-39)로만 얻는다 |
| 포털이 읽는 응답 키 | `recipient_name`, `recipient_phone`, `address_line1` (`shipment_recipients` 열 이름과 같음). 포털은 받은 값을 한 번 더 마스킹해 표시하고, `501`·연결 실패 시 "수취인 정보 조회 불가"로 표시한 뒤 배송 조회는 계속한다 |
| 접근 통제 | 네트워크: 웹 EC2만 / 애플리케이션 인증: 미구현 유지 (기준선 미흡). 1단계 셸이 ID를 열거해도 마스킹된 값만 얻는다 |

#### 3.2.2 파트너 로그인 인증 (`partner_api`, D-52)

웹 포털 `/login`이 `partner_accounts`를 직접 조회하지 않고 이 엔드포인트에 위임한다. 로그인 플로우·세션·`username` 로깅(Log4Shell 주입 지점)의 정의는 `01-infra/cloud-aws-web-dmz.md` §4.1이 소유한다.

| 항목 | 값 |
| --- | --- |
| 메서드 / 경로 | `POST /api/partner/auth` |
| 요청 바디 | JSON `{ "login_id", "password" }` — 웹 `/login` 폼 입력을 위임. 포털의 `PartnerApiClient`가 호출(`CustomerApiClient`와 같은 패턴) |
| DB 계정 | `partner_api`@`10.20.30.30` — `partner_accounts` SELECT + UPDATE(`failed_count`, `locked`, `last_login_at`)만 (평문은 `accounts-registry.md` §3, 스키마는 §2.2) |
| 처리 | ① `SELECT password_hash, partner_id, locked FROM partner_accounts WHERE login_id=?` — 없으면 더미 해시로 bcrypt 1회 후 `FAILURE`(응답 시간으로 계정 열거 방지) ② `locked=1` → `LOCKED` ③ bcrypt(cost 12) 검증(72바이트 초과 비밀번호는 검증 없이 실패) 성공 → `UPDATE … SET failed_count=0, last_login_at=NOW()` → `SUCCESS` ④ 실패 → `UPDATE … SET failed_count=failed_count+1, locked=(failed_count>=5)` 한 문장(DB 원자 증가 — 동시 요청으로 잠금 우회 방지) → `FAILURE`(5회째 `LOCKED`) |
| 응답 | JSON `{ "result": "SUCCESS\|FAILURE\|LOCKED\|ERROR" }`, `SUCCESS`일 때만 `"partner_id"` 추가(웹은 `partner_accounts`를 못 읽으므로 세션의 거래처 식별에 필요). **`password_hash`는 응답에 넣지 않는다.** 성공 시 세션 발급·쿠키(30분)는 웹이 처리(D-47) |
| 권한 경계 | `partner_api`에는 `password_hash` 변경(`UPDATE password_hash`)·계정 생성(`INSERT`) 권한이 없다 → 비밀번호 변경·가입 기능 추가 시 별도 설계 필요 (D-52) |
| 현재 상태 | API 구현·배포(§4 SRV-12). 포털 위임 코드(`PartnerApiClient`)는 `skylogis-cloud-portal` PR #5로 병합, 웹 EC2 배포(2026-12-07, JAR SHA-256 `84e0a1230aaaab0805a183c441f0a2dea42fbb923264c481d4ab8f92ff97f8af`). DB 측 `partner_api` 계정·권한은 적용 완료 |
| 잠금 해제 | API·포털에 해제 기능 없음, 자동 해제 없음. `SKY-DB01` 로컬 관리자가 `sudo mysql skylogis_db -e "UPDATE partner_accounts SET failed_count=0, locked=0 WHERE login_id='<login_id>';"`로 해제 (사용자 확정 2026-12-08) |
| 접근 통제 | 네트워크: 웹 EC2만 / 애플리케이션 인증: 내부 API 키 헤더 미적용 (웹 EC2 탈취 시 키도 함께 유출돼 실익 작음, 사용자 확정 2026-12-08) |

### 3.3 로깅·감사

| 대상 | 경로 | 비고 |
| --- | --- | --- |
| API 요청 | `/home/skyapi/skylogis-api/logs/api.log` | 시각·경로·상태 코드 |
| 소스 변경 | `/var/log/audit/audit.log`, 키 `skylogis_api_change` | 규칙: `customer_api.py`·`partner_auth.py`·`main.py` 각각 `-w /home/skyapi/skylogis-api/<파일> -p wa -k skylogis_api_change` (`setup-api.sh` Step 4, §4 SRV-09) |
| 자격증명 열람 | 키 `skylogis_api_cred` | 추가 규칙: `-w /home/skyapi/skylogis-api/api.env -p r -k skylogis_api_cred`. `api.env`는 `skyapi` 소유 `0600` (`setup-api.sh` Step 2) |
| Wazuh Agent | `SKY-API01` | `api.log`(syslog), `audit.log`(audit), `auth.log` |

### 3.4 호스트 방화벽

`ufw allow from 10.30.20.10 to any port 5000 proto tcp`, 관리용 22, `default deny incoming`.

## 4. 구축 검수

| ID | 시험 | 합격 기준 | 현황 (12/05) |
| --- | --- | --- | --- |
| SRV-01 | DC: `nltest /dsgetdc:skylogis.local`, SRV 레코드 조회 | 성공 | ⏳ |
| SRV-02 | DC: 정상 서비스 티켓 요청 (예: `svc_wms` SPN 접근) | 4769(`0x12` AES) DC·Wazuh 수신 | ⏳ |
| SRV-03 | DC: `EMP-011` SPN 티켓 요청 | 4769 암호화 유형 `0x17` 확인 (RC4 설정 검증) | ⏳ |
| SRV-04 | DC: 메일 발송·수신 (`lee.jh` → 수신자) | Thunderbird 수신 + hMailServer 로그 | ⏳ |
| SRV-05 | DB: 시드 검수 ⑤ | 36,774행, `inconsistent_shipments = 0`, 담당자 미배정·뷰 밖 담당자 0 (D-47) | 🔄 |
| SRV-06 | DB: `webapp_user`로 `shipment_recipients` 조회 | `ERROR 1142` | ⏳ |
| SRV-07 | DB: `general_log`에 웹 EC2 쿼리 | 클라이언트 `10.30.20.10`, 계정 `webapp_user` | ⏳ |
| SRV-08 | API: 로컬·웹 EC2에서 `curl -i http://10.20.30.30:5000/api/customer/1` | `200` + 수취인 JSON (DB 연동 후; 미연동 시 `501`) + `api.log` 기록 | ✅ (사용자 배포 2026-12-07, `customer HTTP 200`) |
| SRV-09 | API: auditd 규칙 등록 (`main:app` 전환 후 `customer_api.py`·`partner_auth.py`·`main.py`·`api.env`) | `auditctl -l`에 `skylogis_api_change` 3건 + `skylogis_api_cred` 1건 | ✅ (사용자 배포 2026-12-07, 4줄 등록 확인) |
| SRV-10 | 세 서버 Wazuh 에이전트 | `Active` + 시험 이벤트 수신 | 🔄 |
| SRV-11 | 기준선 보존 | VM 스냅샷 3개 ID, `mysqldump` 백업 + SHA-256. 2026-12-09 이전 스냅샷으로 SKY-API01을 되돌리면 §3.2.1 마스킹 재배포를, 2026-12-10 이전 스냅샷으로 SKY-DC01을 되돌리면 §1.3 Sysmon 설정(`ProcessCreate` 통합·`RegistryEvent` 추가)을 다시 적용한다 | ⏳ |
| SRV-12 | API: `curl -X POST http://10.20.30.30:5000/api/partner/auth` (D-52) | `partner001`→`{"result":"SUCCESS","partner_id":1}`, 오답→`FAILURE`, 5회→`LOCKED` | ✅ (2026-12-07, 웹 EC2에서 실측: `partner001`→`{"result":"SUCCESS","partner_id":1}`, 오답 5회 **동시** 요청 → `FAILURE` 4 + `LOCKED` 1(원자 증가 확인), 잠금 후 정답→`LOCKED`, 포털 `/login` 성공→`/partner` 200·잠금 안내 표시. 2026-12-08 `partner001` 잠금 해제 및 포털 `/login`→`/partner` 200·`/logout` 200 재확인) |

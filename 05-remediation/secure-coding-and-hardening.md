# 시큐어코딩 · 시스템 하드닝 (재발방지)

> **담당:** R-REM (적용은 각 구축 파트: 웹·AWS R-AWS, AD·PC·메일 R-WIN, DB·API R-DB) · **코드:** `remediation/patches/portal-secure-patch/`, `remediation/patches/onprem-hardening.ps1`
> 근본 원인별 조치. 적용은 **증거 보존·원복 이후**(`verification-off-vs-on.md` §1)이며, 적용 전/후 상태와 검증 증적을 함께 남긴다.

```mermaid
flowchart LR
  subgraph RC["근본 원인"]
    R1["Log4j 2.14.1"]
    R2["평문 DB 비밀번호"]
    R3["과도한 DB 권한"]
    R4["WinRAR 6.22 · 위조 메일 허용"]
    R5["퇴사자 계정 · 약한 서비스 계정 · RC4"]
    R6["다운로드 폴더 쓰기 권한"]
    R7["로컬 로그 삭제 가능"]
  end
  subgraph FX["조치"]
    F1["2.17.2 · 입력 검증<br/>trustURLCodebase=false"]
    F2["LoadCredential · Egress 잠금"]
    F3["webapp_user 최소권한<br/>출발지 고정"]
    F4["WinRAR 업그레이드<br/>SMTP 인증"]
    F5["계정 정리 · gMSA<br/>AES · Protected Users"]
    F6["0755 root · ProtectSystem<br/>해시 공개"]
    F7["중앙 보관 · 1102 경보"]
  end
  R1 -->|"§1"| F1
  R2 -->|"§1"| F2
  R3 -->|"§3"| F3
  R4 -->|"§4"| F4
  R5 -->|"§5"| F5
  R6 -->|"§2"| F6
  R7 -->|"§6"| F7
```

## 1. 배송 포털 (1단계 원인)

| 원인 | 조치 | 검증 |
| --- | --- | --- |
| Log4j 2.14.1 | `pom.xml`의 `<log4j2.version>2.14.1</log4j2.version>` 덮어쓰기 제거 → **2.17.2** 이상, `mvn dependency:tree`·`jar tf`로 확인 후 재배포 | 동일 JNDI 재전송 시 콜백·`r53-query` 의심 질의 0건, `app.log` lookup 흔적 0건 |
| 입력 검증 없음 | `trackingNo` 정규식 **`^SL-[0-9]{6}-[0-9]{6}$`** 불일치 시 `400` (로깅 전에 검증), `X-Api-Version`은 헤더 없음 또는 `v1`만 허용 (D-45) | 비정상 입력 `400` |
| 로그 인젝션 | `log4j2-spring.xml` `%msg` → `%enc{%msg}{CRLF}` | 개행 주입 시 한 줄 기록 |
| JNDI 원격 코드베이스 허용 | `/etc/skylogis/jvm.env` `trustURLCodebase=false` (ldap·rmi) | `systemctl show skylogis -p Environment` |
| 설정파일 평문 비밀번호 | `application.properties`에서 비밀번호 줄 삭제 → `/etc/skylogis/db-secret`(`root:root 0600`) + systemd `LoadCredential=spring.datasource.password` + `SPRING_CONFIG_IMPORT=configtree:%d/` | `/proc/<pid>/environ`·설정파일에 비밀번호 없음 |
| 웹 프로세스 외부 통신 무제한 | systemd 드롭인 `IPAddressDeny=any` + `IPAddressAllow=localhost 10.20.30.20/32 10.20.30.30/32`, `NoNewPrivileges=yes`, `ProtectSystem=strict`, `ReadWritePaths=/var/log/skylogis`, `PrivateTmp=yes`, `ProtectHome=yes` | 비허용 목적지 연결 실패 |
| 웹 SG Egress 전체 허용 | 테라폼 `enable_stage5_egress_lockdown = true` (`plan`에서 `0 to destroy` 확인) → 443·3306·5000·1514-1515만 | 비-443 시도 `vpc-flow-web/` `REJECT` |

적용 순서(웹 EC2): 레포 루트에서 `git apply remediation/patches/portal-secure-patch/portal-secure.patch` → `infra/cloud/portal/`에서 `mvn clean package`(`log4j-core-2.17.2` 확인) → 웹 EC2에서 `sudo bash apply-stage5.sh <패치 JAR>`(JAR·`db-secret`·`jvm.env`·`downloads/` 권한·드롭인). DB 계정 재생성(§3)과 SG Egress 잠금(테라폼)은 별도로 한다.

> 한계(보고서 명시): 앱에 RCE가 남아 있으면 비밀값은 프로세스 메모리에서 얻을 수 있다. 실질 방어선은 Log4j 패치 + DB 최소권한·출발지 고정·비밀번호 교체다.

### 1.1 systemd 드롭인 (`/etc/systemd/system/skylogis.service.d/50-hardening.conf`)

```ini
[Service]
EnvironmentFile=
EnvironmentFile=/etc/skylogis/jvm.env
LoadCredential=spring.datasource.password:/etc/skylogis/db-secret
Environment=SPRING_CONFIG_IMPORT=configtree:%d/
IPAddressDeny=any
IPAddressAllow=localhost 10.20.30.20/32 10.20.30.30/32
NoNewPrivileges=yes
ProtectSystem=strict
ReadWritePaths=/var/log/skylogis
PrivateTmp=yes
ProtectHome=yes
```

## 2. 포털 자료실 (4단계 원인)

| 원인 | 조치 | 검증 |
| --- | --- | --- |
| WAS 계정이 `downloads/` 쓰기 가능 (SGID 2775) | `chown -R root:www-data`, `chmod g-s,0755` 디렉터리, `0644` 파일 + `ProtectSystem=strict` | `stat -c %a` = `755`, `skylogis` 쓰기 `Permission denied` |
| 무결성 검증 부재 | 배포 시 SHA-256을 `portal_downloads.sha256`에 기록, 자료실 화면에 해시 표시, Wazuh FIM 경보(`100401`) | 해시 표시·경보 |
| 배포 절차 부재 | 양식 변경은 승인 → 해시 기록 → 배포 창 내에서만 | 절차 문서 (산출물 7) |

## 3. DB (1·5단계 원인)

| 원인 | 조치 |
| --- | --- |
| `webapp_user`에 업무 외 `employees`·`partner_contacts` 권한. `employees`는 포털 담당자 표시를 뷰로 바꿀 때 회수했어야 할 권한 (D-47) | 포털이 쓰는 객체만 남긴다 (아래 SQL). 운송장 조회는 `shipments`·`shipment_events`·`logistics_centers`·`partners(partner_name)`, 자료실은 `portal_downloads`, 파트너 담당자·대시보드는 `v_partner_manager`·`partners`(코드·이름·계약상태·담당자 열)·`shipments`. 이 객체들에 대한 포털 코드는 바꾸지 않는다 (파트너 로그인 경로는 아래 행) |
| `webapp_user`의 `partner_accounts` 전체 SELECT = `password_hash` 노출 (D-52). 앱 레이어 bcrypt 인증이라 직접 SELECT가 남아 전 파트너 해시 벌크 덤프가 가능했음 | 전체 SELECT·직접 UPDATE 회수, 인증을 DEFINER 저장 프로시저로 전환. `sp_partner_login`(단건 해시·잠금상태 반환) + `sp_partner_login_result`(로그인 성공/실패 부기)에 `EXECUTE`만 부여 → `SELECT * FROM partner_accounts` 불가. 로그인 엔드포인트만 프로시저 호출로 변경 |
| 출발지 `%` | `'webapp_user'@'10.30.20.10'`로 재생성 |
| 유출된 비밀번호 | 교체 (새 값은 `accounts-registry.md` 갱신) |
| 예약작업 평문 credential · `backup_admin` 과도 권한 (D-39) | 예약작업에서 평문 제거(자격 증명 관리자 또는 암호화 설정 파일 사용), `backup_admin` 최소 권한(`SELECT` 한정, `shipment_recipients` 제외), `ufw`에서 DC→3306 규칙 제거 또는 전용 백업 서버로 한정 |
| 감사 로그 | `general_log` 유지(실습), 운영 권고는 감사 플러그인·보관 기간 |

```sql
DROP USER 'webapp_user'@'%';
CREATE USER 'webapp_user'@'10.30.20.10' IDENTIFIED BY '<신규_강력_비밀번호>';
GRANT SELECT ON skylogis_db.shipments         TO 'webapp_user'@'10.30.20.10';
GRANT SELECT ON skylogis_db.shipment_events   TO 'webapp_user'@'10.30.20.10';
GRANT SELECT ON skylogis_db.logistics_centers TO 'webapp_user'@'10.30.20.10';
GRANT SELECT (partner_id, partner_code, partner_name, contract_status, assigned_employee_no)
  ON skylogis_db.partners TO 'webapp_user'@'10.30.20.10';
GRANT SELECT ON skylogis_db.portal_downloads  TO 'webapp_user'@'10.30.20.10';
GRANT SELECT ON skylogis_db.v_partner_manager TO 'webapp_user'@'10.30.20.10';

-- 파트너 로그인: 전체 SELECT 회수, DEFINER 프로시저로 단건 처리 (D-52). 벌크 해시 덤프 차단
DELIMITER $$
CREATE DEFINER='root'@'localhost' PROCEDURE sp_partner_login(IN p_login VARCHAR(30))
  SQL SECURITY DEFINER
BEGIN
  SELECT login_id, password_hash, failed_count, locked
  FROM partner_accounts WHERE login_id = p_login;   -- 단건만 반환, 앱이 bcrypt 검증
END$$
CREATE DEFINER='root'@'localhost' PROCEDURE sp_partner_login_result(IN p_login VARCHAR(30), IN p_success TINYINT)
  SQL SECURITY DEFINER
BEGIN
  IF p_success = 1 THEN
    UPDATE partner_accounts SET failed_count = 0, last_login_at = UTC_TIMESTAMP() WHERE login_id = p_login;
  ELSE
    UPDATE partner_accounts
      SET failed_count = failed_count + 1,
          locked = IF(failed_count + 1 >= 5, 1, locked)
      WHERE login_id = p_login;
  END IF;
END$$
DELIMITER ;
GRANT EXECUTE ON PROCEDURE skylogis_db.sp_partner_login        TO 'webapp_user'@'10.30.20.10';
GRANT EXECUTE ON PROCEDURE skylogis_db.sp_partner_login_result TO 'webapp_user'@'10.30.20.10';
FLUSH PRIVILEGES;
```

검증: `SELECT * FROM employees;` → `ERROR 1142`, `SELECT * FROM partner_accounts;` → `ERROR 1142`(해시 벌크 덤프 차단, D-52), `CALL sp_partner_login('partner001');` → 1행(해시 포함) 반환, `SELECT * FROM v_partner_manager;` → 물류운영팀 6행, `SL-202612-000003` 정상 조회 성공, `partner001` 로그인 후 담당자(이준호) 표시 정상 (포털 쿼리가 `partners`에서 위 5열만 읽는지, 로그인 엔드포인트가 프로시저를 호출하는지 사전 확인).

## 4. 업무 PC · 메일 (2단계 원인)

| 원인 | 조치 | 검증 |
| --- | --- | --- |
| WinRAR 6.22 | 최신 버전(6.23 이상) 업그레이드, 소프트웨어 목록 점검 | 같은 압축 열람 시 미끼 파일만 열림 |
| Windows 10 22H2 EOL | Windows 11 전환 계획 (실습에서는 진단·권고로 기술) | 보고서 |
| 내부 발신 위조 허용 | hMailServer 로컬→로컬 SMTP 인증 요구, 외부 출처 메일 표시 | 위조 메일 거부 |
| 첨부 통제 미흡 | 압축 첨부 격리·경고, MOTW 유지 정책 | 정책 캡처 |
| Credential Guard·LSA 보호 미적용 | LSA 보호(`RunAsPPL=1`), 가능 시 Credential Guard | Mimikatz 실패 |
| 로컬 관리자 과다 (D-35) | 일반 사용자 권한, LAPS(Windows LAPS)로 로컬 관리자 암호 개별화, `GG_ITOps` 로컬 Administrators 제거 | 권한 확인 |
| C2 출구 | pfSense P1(업무망 인터넷 포트 제한) | Suricata·filterlog |

## 5. Active Directory (3단계 원인)

| 원인 | 조치 | 검증 |
| --- | --- | --- |
| 퇴사자 계정 잔존 (`EMP-011`) | 비활성화 → SPN 제거 → 일정 기간 후 삭제, **퇴사 처리 절차에 AD·메일·DB 명부 동시 정리** 추가 | `Get-ADUser EMP-011` `Enabled=False`, SPN 없음 |
| `svc_backup` Domain Admins | DA에서 제거, 백업에 필요한 최소 권한(Backup Operators 등)만, 가능하면 **gMSA**로 전환 | 그룹 구성원 확인 |
| 서비스 계정 약한 암호 | 25자 이상 무작위 또는 gMSA | Kerberoasting 크랙 실패 |
| RC4 허용 | 서비스 계정 `msDS-SupportedEncryptionTypes=0x18`(AES), 도메인 RC4 사용 감사 후 비활성 | 4769 `0x17` 0건 |
| NTLM·PtH | 관리자 계정 `Protected Users`, 관리 계층 분리(업무 PC에 DA 로그온 금지), NTLM 감사→제한 | 4624 NTLM 관리자 로그온 0건 |
| 정찰 노출 | 4662 감사 유지 + `100301` 경보 (LDAP 열람 자체는 차단하지 않음) | 경보 |

## 6. 로그·탐지 체계 (5단계 원인)

| 원인 | 조치 |
| --- | --- |
| 로컬 로그 삭제 가능 | 실시간 중앙 전송 유지(Wazuh), 1102 경보, 로그 관리 권한 축소 |
| 결산 파일 무결성 감시 없음 | 결산 폴더 FIM(`100402`), 제출 전 해시 기록·모기업과 해시 교차 확인 |
| 대량 조회·유출 탐지 없음 | `100901`, Suricata `9000501`·`9000502` |
| 증거 보존 체계 | S3 증거 버킷 유지, Wazuh archives 보관 기간 정책 |

## 7. 적용 순서 (5단계)

1. 증거 스냅샷·체인 오브 커스터디 완료 확인
2. 원복 (웹 EC2 Replace Root Volume, 온프레미스 VM 기준선 스냅샷)
3. 패치·하드닝 적용 (§1~§6) — 변경마다 시각·담당·명령 기록
4. 탐지 룰 ON (`suricata-wazuh-rules.md`)
5. 정상 업무 회귀 시험 → 동일 공격 재수행 (`verification-off-vs-on.md`)

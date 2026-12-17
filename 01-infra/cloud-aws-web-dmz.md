# AWS 대외 DMZ · 배송 포털 웹 EC2 설계

> **담당:** R-AWS · **코드:** `infra/cloud/` (`terraform/` 테라폼·게이트웨이 · `bootstrap/` OIDC·state 버킷 · `portal/` 배송 포털. 통합 전에는 레포 `skylogis-cloud-terraform`·`skylogis-cloud-portal`, D-37) · **상태:** 구축 완료, C-1~C-9 전체 PASS (2026-12-07)
> **원본 상세 설계:** 클라우드 세부계획서 V1.2 / 테라폼 인프라 설계서 V1.2 / 배송포털 웹서버 설계서 V1.2 (담당자 보관). 이 문서는 그 요약이며 **V1.2 원본과 다른 값은 이 문서와 `00-ssot/`가 우선**한다(§9).

## 1. 역할과 시나리오 연결

| 자산 | 역할 | 시나리오 |
| --- | --- | --- |
| `skylogis-alb` | 외부 HTTPS(443) 종단, 화이트리스트 SG | 정상 이용자·공격자 모두 이 경로로 유입 |
| `skylogis-gw-ec2` (`10.30.10.10`) | WireGuard 서버(`10.99.0.1`) + Private 아웃바운드 NAT | 웹→온프레미스 터널, 웹의 인터넷 출구 |
| `skylogis-web-ec2` (`10.30.20.10`) | 배송 포털 (Nginx → Spring Boot, Log4j 2.14.1) | 1단계 침투·자격증명 탈취, 4단계 워터링홀, 재발방지 검증 |
| `skylogis-c2-ec2` (`10.30.10.20`) | SSH 리버스 터널 C2 릴레이 (D-32, 상시 가동 D-43) | 1단계 JNDI 콜백·리버스셸 수신. Kali 도구를 웹 EC2에 중계 |
| S3 증거 버킷 | ALB·Flow·DNS·CloudTrail 로그 원격 보존 | 호스트 로그 삭제와 무관한 2중 증거 |

## 2. 아키텍처

```mermaid
flowchart LR
  EXT["거래처·고객 / Kali<br/>(허용 공인 IP /32)"] -->|HTTPS 443| ALB["skylogis-alb<br/>pub-2a·2c"]
  ALB -->|HTTP 80| WEB["skylogis-web-ec2 10.30.20.10<br/>Nginx → Spring Boot 127.0.0.1:8080"]
  WEB -->|"10.20.0.0/16 · 0.0.0.0/0"| GW["skylogis-gw-ec2 10.30.10.10<br/>WireGuard 10.99.0.1 + SNAT"]
  WEB -.->|"1389 · 8888 · 4444<br/>JNDI 콜백 (D-32)"| C2["skylogis-c2-ec2 10.30.10.20<br/>SSH 리버스 터널 ← Kali"]
  GW <==>|"WireGuard UDP 51820<br/>무 NAT (원 IP 보존)"| FW["SKY-FW01 (온프레미스)"]
  FW --> DB["SKY-DB01 :3306"]
  FW --> API["SKY-API01 :5000"]
  FW --> SIEM["SKY-SIEM01 :1514/1515"]
  GW -->|SNAT| NET["인터넷 (패키지·SSM·1~4단계 콜백)"]
  ALB -.-> S3["S3 증거 버킷"]
  WEB -.->|ENI Flow Log| S3
  GW -.->|ENI Flow Log| S3
```

| 트래픽 | 경로 |
| --- | --- |
| 대외 접속 | 외부 → `skylogis.co` → IGW → ALB(443, TLS 종료, `X-Forwarded-For`·`X-Amzn-Trace-Id` 부착) → 웹 `:80` (Nginx `$request_id`) → Spring `127.0.0.1:8080` |
| 웹 → 온프레미스 | `10.30.20.10` → Private RT → GW ENI → `wg0`(NAT 없음) → `SKY-FW01` `OPT_WG` → DB `3306` / API `5000` / Wazuh `1514-1515` |
| 웹 → 인터넷 | `10.30.20.10` → GW 외부 NIC `MASQUERADE`(EIP) → IGW. **온프레미스 pfSense/Suricata를 지나지 않음** → 5단계 차단은 SG Egress 잠금 + systemd `IPAddressDeny`로 검증 |

## 3. 네트워크·보안 그룹

서브넷·라우팅·WireGuard 파라미터는 `00-ssot/hosts-and-network.md` §1.1·§4·§5를 따른다.

| SG | 방향 | 포트 | 대상 | 비고 |
| --- | --- | --- | --- | --- |
| `skylogis-alb-sg` | In | TCP 443, 80 | `var.allowed_cidrs` (`/32`만, `0.0.0.0/0` Validation 차단) | 교육장 공인 IP가 바뀌면 갱신 |
| | Out | TCP 80 | `skylogis-web-sg` | 헬스체크·프록시 |
| `skylogis-gw-sg` | In | UDP `var.wg_port`(51820) | `0.0.0.0/0` | WireGuard 수신 |
| | In | ALL | `10.30.20.0/24` | 웹 포워딩 |
| | Out | ALL | `0.0.0.0/0` | SNAT·WG 송신 |
| `skylogis-web-sg` | In | TCP 80 | `skylogis-alb-sg` | SSH 22 없음 |
| | Out (1~4단계) | ALL | `0.0.0.0/0` | 콜백 허용 (취약 기준선) |
| | Out (5단계 잠금) | TCP 443 / 3306 / 5000 / 1514-1515 | `0.0.0.0/0`(443) / `10.20.30.20` / `10.20.30.30` / `10.20.40.10` | `enable_stage5_egress_lockdown = true` |
| `skylogis-c2-sg` | In | TCP 22 | Kali 공인 IP `/32` | SSH 리버스 터널 (D-32) |
| | In | TCP 1389, 8888, 4444 | `skylogis-web-sg` | JNDI LDAP·HTTP 페이로드·리버스셸 콜백 |
| | Out | ALL | `0.0.0.0/0` | SSH 응답·터널 트래픽 |

- SG·규칙 `description`은 ASCII만 허용(한글 입력 시 API 오류).
- VPC DNS·IMDS·Time Sync는 SG·Flow Logs 이전에 처리되므로 DNS 가시성은 Route 53 Resolver Query Logging(`r53-query/`)으로 확보한다.
- IAM: `skylogis-gw-role`(SSM + `/skylogis/*` 파라미터 읽기), `skylogis-web-role`(SSM + `/skylogis/*` **명시 Deny**, S3 권한 없음). 검증: `aws iam simulate-principal-policy`.

## 4. 포털 소프트웨어 구성

| 계층 | 구성 | 버전 / 값 |
| --- | --- | --- |
| OS | Ubuntu Server 24.04 LTS | `t3.small` + 1GB swap, `unattended-upgrades` 끔 |
| Proxy | Nginx | 1.24.x, `real_ip`(ALB 서브넷만 신뢰), JSON 로그 |
| JVM | Eclipse Temurin | `8u432-b06` (`/opt/jdk8`, 공식 `.sha256.txt` 대조) |
| WAS | Spring Boot | 2.7.18 (내장 Tomcat 9.0.83), Logback 제외 → `spring-boot-starter-log4j2` |
| 로깅 | Log4j2 | **2.14.1** (취약) → 5단계 2.17.2 |
| DB 드라이버 | MySQL Connector/J | 8.0.33 |
| 감사 | auditd + Wazuh Agent | `-b 16384`, Agent `4.14.11` 고정(`apt-mark hold`) |

### 4.1 화면·API (MVP)

| 경로 | 기능 | 시나리오 |
| --- | --- | --- |
| `GET /`, `GET /track?trackingNo=` | 운송장 조회 화면 | 정상 하이브리드 통신, 복구 후 정상 조회 확인 |
| `GET /api/shipments?trackingNo=` | `trackingNo`·`X-Api-Version`·`User-Agent`를 **Log4j2로 먼저 로깅** 후 DB 조회 JSON. DB 불가 시 `503 db_unavailable` | **1단계 Log4Shell 주입 지점**, 5단계 입력 검증 비교 |
| `GET /resources` | 거래처 자료실 — "운송장 일괄등록 양식" → `/downloads/skylogis_waybill_form.zip` | **4단계 워터링홀**, 피해 다운로드 집계 |
| `GET/POST /login`, `POST /logout` | 파트너 로그인 인증을 API 서버(`POST http://10.20.30.30:5000/api/partner/auth`)에 위임 — 웹은 `partner_accounts`를 직접 조회하지 않는다 (D-52). API가 bcrypt 검증·실패 카운트·잠금(5회)을 처리, 성공 시 세션 ID 재발급, 세션 30분·쿠키 전용 (D-47). | `Partner login attempt username= clientIp= result=`(SUCCESS·FAILURE·LOCKED·ERROR). `username` 로깅은 Log4Shell 주입 지점이기도 함 |
| `GET /partner` | 파트너 대시보드: 거래처 정보, 하늘로지스 담당자(`v_partner_manager`로만 조회, `employees` 미조회), 최근 운송장 5건 | 웹이 직원 명부에 닿는 업무 근거. 정상 쿼리에 `employees` 문자열이 없어 Suricata `9000101` 오탐 없음 |
| (내부) `GET http://10.20.30.30:5000/api/customer/{id}` | 수취인 정보는 API 서버 경유로만 조회 (D-23) | 개인정보 분리 |
| (내부) `POST http://10.20.30.30:5000/api/partner/auth` | 파트너 로그인 검증도 API 서버 경유로만 (D-52) | 자격증명 분리 |

- 기본 배송 조회: `tracking_no`로 `shipments` 1건 → `shipment_id`로 `shipment_events`를 `event_seq` 순 조회. 수취인 정보는 필요 없음.
- 기준 운송장: `SL-202612-000001`(접수, 이력 1) / `SL-202612-000002`(배송중, 5) / `SL-202612-000003`(배송완료, 6).
- Tomcat 9.0.83은 쿼리의 비인코딩 `{` `}`를 `400`으로 막는다 → 쿼리 주입 검증은 `curl -G --data-urlencode`, 헤더는 평문 통과.

### 4.2 디렉터리·권한 (취약 기준선 → 5단계)

| 경로 | 기준선 (1~4단계) | 5단계 |
| --- | --- | --- |
| `/opt/skylogis/skylogis-portal.jar` | `root:skylogis 0640` (Log4j 2.14.1) | 동일 권한, 2.17.2 재배포 |
| `/etc/skylogis/jvm.env` | `trustURLCodebase=true`, `-Xmx512m` | `trustURLCodebase=false` |
| `/etc/skylogis/application.properties` | `skylogis:skylogis 0640`, **`webapp_user` 비밀번호 평문** | 비밀번호 줄 삭제, `root:skylogis 0640` |
| `/etc/skylogis/db-secret` | 없음 | `root:root 0600` → `LoadCredential` |
| `/var/www/skylogis/downloads/` | `skylogis:www-data 2775`(SGID), 파일 `0664` — **WAS 쓰기 가능** | `root:www-data 0755`, 파일 `0644`, `ProtectSystem=strict` |
| `/var/log/skylogis/`, `/var/log/nginx/` | `0750`, `logrotate` 14일 | 동일 |

서비스 계정: `skylogis` (uid/gid **1500** 고정, 홈 `/opt/skylogis`, `nologin`).

### 4.3 외부 설정 (기준선)

```properties
# /etc/skylogis/application.properties
server.address=127.0.0.1
server.port=8080
server.forward-headers-strategy=NATIVE
spring.application.name=skylogis-delivery-portal
spring.datasource.url=jdbc:mysql://10.20.30.20:3306/skylogis_db?connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true&useSSL=false&allowPublicKeyRetrieval=true
spring.datasource.username=webapp_user
spring.datasource.password=<accounts-registry §3: webapp_user>
spring.datasource.hikari.connection-timeout=5000
spring.datasource.hikari.maximum-pool-size=5
skylogis.customer-api.base-url=http://10.20.30.30:5000
logging.config=classpath:log4j2-spring.xml
```

- 서버에 배치하는 파일에는 위 블록의 설명을 적지 않는다(공격자가 읽는 파일이다). 비밀번호 줄의 평문 기재 자체가 1단계 취약점이며, 레포 예시 파일(`deploy/etc-skylogis/application.properties.example`)의 자리표시는 `<CHANGE_ME>`다.
- `useSSL=false`: AWS↔온프레미스 구간은 WireGuard 암호화로 갈음하고, 서버망 Suricata가 MySQL 평문을 볼 수 있게 한다.
- `log4j2-spring.xml` 패턴: `%d{yyyy-MM-dd'T'HH:mm:ss.SSS'Z'}{UTC} [%t] %-5level %logger{36} [req=%X{requestId} trace=%X{traceId}] - %msg%n` → `/var/log/skylogis/app.log`
- `RequestTraceFilter`: Nginx `X-Request-Id`(주키, 64자) + ALB `X-Amzn-Trace-Id`(보조키, 128자)를 CR/LF 제거 후 MDC에 주입.

## 5. 로깅·관제 연동

요청 하나가 어떤 키로 로그끼리 이어지는지 보여 준다. ALB↔Nginx는 `trace_id`, Nginx↔Spring은 `request_id`가 연결 키다.

```mermaid
sequenceDiagram
  participant U as 이용자
  participant ALB as ALB
  participant NG as Nginx
  participant SP as Spring Boot
  participant DB as SKY-DB01
  participant S3 as S3 증거 버킷
  participant WZ as Wazuh
  U->>ALB: HTTPS GET /api/shipments
  ALB->>NG: HTTP 80 + X-Forwarded-For + X-Amzn-Trace-Id
  ALB-->>S3: alb-access 로그 · trace_id
  NG->>NG: request_id 발급 · real_ip 복원
  NG->>SP: X-Request-Id · X-Amzn-Trace-Id 전달
  SP->>SP: app.log 기록 · req · trace
  SP->>DB: SELECT · WireGuard 경유 · 출발지 10.30.20.10
  DB-->>SP: 결과
  SP-->>NG: JSON
  NG-->>U: 응답
  NG-->>WZ: skylogis_access.json · request_id
  SP-->>WZ: app.log
```

| 로그 | 경로 | 상관 키 / 수집 |
| --- | --- | --- |
| Nginx 접근 (JSON) | `/var/log/nginx/skylogis_access.json` | `timestamp`, `request_id`, `trace_id`, `client_ip`(real IP), `xff`, `uri`, `status`, `bytes_sent`, `range`, `user_agent`, `api_version_hdr` → Wazuh `json` |
| Nginx 에러 | `/var/log/nginx/skylogis_error.log` | Wazuh `syslog` |
| Spring | `/var/log/skylogis/app.log` | `[req= trace=]` → Wazuh `multi-line-regex` |
| auditd | `/var/log/audit/audit.log` | 키 아래 표 → Wazuh `audit` |
| FIM | Wazuh syscheck | `downloads`·`/opt/skylogis` = whodata, `/etc/skylogis` = realtime |
| ALB 접근·연결 | S3 `alb-access/`, `alb-conn/` | `request_creation_time`, `trace_id` |
| VPC Flow | S3 `vpc-flow-web/`, `vpc-flow-gw/` | `pkt-srcaddr`, `pkt-dstaddr`, `REJECT` |
| DNS 질의 | S3 `r53-query/` | JNDI 콜백 도메인 질의 |
| CloudTrail | S3 `cloudtrail/` | 방어자 행위(SSM `SendCommand` 등) 구분 |

### 5.1 auditd 규칙 (`/etc/audit/rules.d/99-skylogis.rules`)

| 키 | 규칙 | 목적 |
| --- | --- | --- |
| (제외) | `-a never,exit -F exe=/var/ossec/bin/wazuh-syscheckd -F path=/etc/skylogis/application.properties` (및 `db-secret`) | syscheck 노이즈 288건/일 제거. **`-w` 규칙보다 위** |
| `web_app_exec` | uid 1500 `execve,execveat` (b64·b32) | java→sh 등 RCE 후 실행 |
| `web_proxy_exec` | uid 33 `execve,execveat` | Nginx 계정 실행 |
| `user_exec` | `auid>=1000 -F auid!=unset` + `uid>=1000 -F uid!=1500 -F uid!=65534` `execve,execveat` (D-21) | 계획 원칙 "웹 EC2 전체 execve 감사" 충족 (SSH·콘솔뿐 아니라 `auid=unset`으로 실행되는 SSM Session Manager `ssm-user` 포함) |
| `skylogis_cred_access` | `-w /etc/skylogis/application.properties -p rwa`, `-w /etc/skylogis/db-secret -p r` | 평문 자격증명 열람 |
| `skylogis_log_tamper` | `-w /var/log/skylogis -p wa`, `-w /var/log/nginx -p wa` | 로그 삭제·변조 |

주의: Ubuntu 기본 `audit.rules`의 `-D`가 Wazuh whodata 규칙을 지우므로 `augenrules --load` 후에는 항상 `systemctl restart wazuh-agent` → `auditctl -l | grep wazuh_fim`. 기본 `-b 8192`도 `16384`로 함께 바꾼다.

### 5.2 Wazuh Agent

- 이름 `skylogis-web-ec2`, 매니저 `10.20.40.10:1514/tcp`, 등록 `1515`.
- `<client_buffer>` `queue_size 20000` / `events_per_second 1000`.
- 매니저 측 상시 가시화(룰 OFF 기간에도 대시보드 0건 방지): CDB `audit-keys` + Level 3 부모 룰 `100090`(Nginx JSON)·`100091`(app.log) — `01-infra/onprem-wazuh-siem.md` §5.

## 6. 시간 동기화

`Etc/UTC` + chrony → `169.254.169.123` 단독, JVM `TZ=UTC -Duser.timezone=UTC`, Nginx `$time_iso8601`(요청 종료 시각), ALB는 `request_creation_time`을 요청 시각으로 쓴다. AI 타임라인은 매니저 수신 시각이 아니라 **원본 로그 시각**을 쓴다.

## 7. 배포·운영 런북 요약

```mermaid
flowchart LR
  B0["사전 테스트 9항목 PASS"] --> B1[("baseline-v1 스냅샷<br/>+ SHA256SUMS")]
  B1 --> L["termination_protection = true"]
  L --> ATK["공격 수행 · 룰 OFF"]
  ATK --> SY["sudo sync"]
  SY --> SN[("증거 스냅샷")]
  SN --> CHK{"State == completed?"}
  CHK -->|아니오| CHK
  CHK -->|예| COC["chain_of_custody.csv 업로드"]
  COC --> RRV["Replace Root Volume"]
  RRV --> REF["terraform apply -refresh-only<br/>Wazuh rids 점검"]
  REF --> HARD["5단계 하드닝 적용"]
  HARD --> VER["동일 공격 재수행 · 룰 ON"]
```

| 작업 | 절차 |
| --- | --- |
| 최초 배포 | 0단계 bootstrap(State 버킷·OIDC·Route 53 호스팅 존, 로컬 State) → 등록처 NS 위임(최초 1회) → `gh workflow run terraform -f apply=true`로 ACM 검증 포함 전체 `apply` (테라폼 단일 루트 모듈, S3 원격 State + `use_lockfile`). main push·PR은 plan만 한다. 호스팅 존은 bootstrap 소유라 본 모듈을 destroy·재생성해도 NS가 바뀌지 않는다 |
| 포털 배포 | 로컬 빌드(`mvn clean package`, `mvn dependency:tree | grep log4j-core`로 2.14.1 확인) → 비공개 Release API 자산 URL(`read -rs` PAT) 또는 스테이징 S3 Pre-signed URL → `sha256sum -c -` → `install` → `systemctl restart skylogis` |
| 양식 파일 | `/var/www/skylogis/downloads/skylogis_waybill_form.zip` 배치, 기준선 권한, SHA-256을 `03-dfir/integrity-wateringhole.md` §2와 DB `portal_downloads.sha256`에 기록 |
| 상시 가동 | 12/28 해체까지 `gw`·`web`·ALB·C2 중지·destroy 없음, 변경은 CI `apply`로만(D-42·D-43). `web`·`gw`는 `ignore_changes = [ami, user_data]`라 apply로 교체되지 않고, `gw`는 WG 공개키·포트 변경 때만 교체. 재기동이 필요하면 `gw` → SSM Online → WG 핸드셰이크 → `web` 순서 |
| GW 장애 | `terraform apply -replace=aws_instance.gw` (독립 ENI·EIP 유지, 3~5분) |
| 공격 직전 | `termination_protection = true` 유지 확인(12/07부터 상시 적용), 전 자산 시각 오프셋 기록 |
| 증거 보존 | `sudo sync` → EBS 스냅샷 → `State == completed` → `chain_of_custody.csv` S3 업로드 → `auditctl -s`(`lost 0`)·OOM·buffer 경고 0건 확인 |
| 원복 | 스냅샷 `completed` 확인 후에만 `create-replace-root-volume-task` → `succeeded` → `terraform apply -refresh-only` → Wazuh `rids` 점검 |
| 해체 | `00-ssot/safety-checklist.md` §5 |

비밀값 규칙: 개인 GitHub 계정명·저장소 소유자·PAT는 문서에 쓰지 않고 `<OWNER>/<REPO>`로 둔다.

## 8. 구축 완료 판정 (공격 전 사전 테스트 9항목)

| # | 항목 | 통과 기준 |
| --- | --- | --- |
| C-1 | 부트스트랩·UTC·메모리 | `cloud-init status` = done, `/swapfile 1G`, `chronyc sources` `^* 169.254.169.123`, 전 자산 오프셋 `< 1s` |
| C-2 | IAM 격리·HTTPS·화이트리스트 | `web-role` 3액션 `explicitDeny`, 허용 IP TLS 성공·비허용 IP(LTE) 타임아웃 |
| C-3 | 하이브리드 DB 조회·원 IP·MTU | `SL-202612-000003` 조회 성공, 64KB 초과 `SELECT` 성공, `SKY-DB01` `general_log`·Suricata에 출발지 `10.30.20.10` |
| C-4 | Real IP·상관 키 | `skylogis_access.json`의 `client_ip`·`request_id`·`trace_id` ↔ `app.log` 1:1 |
| C-5 | auditd·Wazuh·FIM 공존 | `auditctl -l`에 `wazuh_fim`·`web_app_exec`·`skylogis_cred_access` 공존, `lost 0`, 대시보드 `data.request_id`·`audit.key:web_app_exec` ≥ 1건, whodata 수신 |
| C-6 | OOM·버퍼·`rids` | OOM 0건, buffer 경고 0건, 매니저 `remoted.verify_msg_id=0` |
| C-7 | S3 6개 경로 | `alb-access/`, `alb-conn/`, `vpc-flow-web/`, `vpc-flow-gw/`, `r53-query/`, `cloudtrail/` 객체 생성 |
| C-8 | 공격 입력 기록 | `X-Api-Version` 헤더·URL 인코딩 쿼리가 `app.log`·`skylogis_access.json`에 기록 |
| C-9 | GW 재기동 회귀 | `gw` stop/start 후 웹 SSM Online·Wazuh 재연결 |

### 사전 테스트 결과 (2026-12-07 12:08 KST, R-AWS 구건호 실행)

| # | 결과 | 확인 내용 |
| --- | --- | --- |
| C-1 | ✅ | `cloud-init status` = done, `/swapfile` 1G, `chronyc sources` `^* 169.254.169.123` 오프셋 +5 µs, TZ `Etc/UTC` |
| C-2 | ✅ | `s3:DeleteBucket`·`ec2:TerminateInstances`·`iam:CreateUser` 모두 `implicitDeny`, `https://skylogis.co/` 200 OK |
| C-3 | ✅ | `/track?trackingNo=SL-202612-000003` 200, `CustomerApiClient` `result=ok` (WireGuard 경유 DB·API 조회) |
| C-4 | ✅ | `skylogis_access.json` `request_id` ↔ `app.log` `req=` 1:1 상관, `client_ip`·`trace_id` 기록 |
| C-5 | ✅ | `auditctl -l`: `wazuh_fim`·`web_app_exec`·`skylogis_cred_access`·`skylogis_log_tamper`·`web_proxy_exec`·`user_exec` 공존, `lost 0` |
| C-6 | ✅ | `dmesg` OOM 0건, `remoted.verify_msg_id=0` |
| C-7 | ✅ | S3 `alb-access/`(26)·`alb-conn/`(26)·`vpc-flow-web/`(332)·`vpc-flow-gw/`(331)·`r53-query/`(188)·`cloudtrail/`(633) 객체 존재 |
| C-8 | ✅ | `X-Api-Version: EVIL-C8-TEST` → `skylogis_access.json` `api_version_hdr:"EVIL-C8-TEST"` 기록 |
| C-9 | ✅ | GW `i-01ee062e94a58aeaf` stop→start 후 웹 SSM `Online`, Wazuh 5프로세스 running, WireGuard handshake 복구(35 s) |

**9항목 전체 PASS.**

9항목 PASS 후 기준선 보존 완료 (2026-12-07 03:22–03:30 UTC, R-AWS):
- EBS 스냅샷: `skylogis-web-baseline-v1` (`snap-04e8444e4be25284b`, 볼륨 `vol-06ae4af240b198d5e`, 30 GB, `State = completed`)
- 원본 해시 목록: S3 `baseline/SHA256SUMS` 업로드 완료 (8개 기준선 파일 SHA-256 — `skylogis-portal.jar`·`skylogis_waybill_form.zip` 모두 `03-dfir/integrity-wateringhole.md` §2 승인 원본 해시와 일치)

기준선 v2 (**현행 복구 기준**, 2026-12-07 15:22 UTC, R-AWS) — 포털 JAR 교체(푸터 정리, D-52 파트너 로그인 API 위임) 반영:
- EBS 스냅샷: `skylogis-web-baseline-v2` (`snap-09a1fa268b9338b73`, 볼륨 `vol-06ae4af240b198d5e`, 30 GB, `State = completed`). Replace Root Volume은 이 스냅샷으로 한다
- S3 `baseline/SHA256SUMS` 갱신(v1 목록은 `baseline/v1/SHA256SUMS`로 보존). v1 대비 `skylogis-portal.jar` 한 줄만 변경(`84e0a123…`, `integrity-wateringhole.md` §2 v2 행), 나머지 7개 동일
- 재검증: 포털 `/login`→`/partner` 200, SKY-API01 `/api/partner/auth` 실측(`onprem-servers-dc-db-api.md` §4 SRV-12)

**2026-12-09 메타 노출 제거 배포 (R-AWS, 이벤트 시각 UTC)** — **공격 시험 기간 중 작업.** 포털 JAR 교체(포털 `main` `260ee31` = PR #6), 서버 설정 파일 주석 제거, user-data 템플릿 교체(terraform PR #3 `2ea1843`)를 웹 EC2 `i-02f268a440a0f88fe`에만 적용했다. 동작 값(비밀번호 줄, `trustURLCodebase=true`, Log4j 2.14.1, API 주소, 권한)은 바꾸지 않았다. 게이트웨이·C2·보안그룹·terraform apply는 건드리지 않았다.

| 이벤트 | UTC | 내용 |
| --- | --- | --- |
| JAR·설정 파일 백업, JAR 업로드(S3 임시 객체)·내려받기 | `2026-12-09T05:56:14Z` | `/root/rb/*.bak-20261209`(root 전용), 받은 JAR SHA-256 일치 확인 후 S3 임시 객체 삭제 |
| 설정 3개 주석 정리, JAR 설치 | `2026-12-09T05:57:18Z` | 값 줄 동일(`cmp`), 소유자·권한·inode 유지 |
| nginx reload, `skylogis` 재시작 | `2026-12-09T05:57:31Z` ~ `05:58:43Z` | 재시작 명령이 `05:58:43Z`에 반환, 포털 `/` 200은 `05:59:11Z` 첫 시도에 확인. **포털 JVM 재시작으로 기존 프로세스(1단계 셸 포함)가 끊김** |
| 웹 EC2 정지 요청 → `stopped` | `2026-12-09T06:00:36Z` → `06:01:09Z` | user-data 교체는 정지 중 `06:01:10Z` |
| 시작 요청 → `running` → SSM `Online` | `2026-12-09T06:01:17Z` → `06:01:35Z` → `06:01:36Z` | 사설 IP `10.30.20.10` 유지, `skylogis` 서비스 `ActiveEnterTimestamp` `06:01:29Z` |

SHA-256 (배포 후):

| 대상 | 값 |
| --- | --- |
| `/opt/skylogis/skylogis-portal.jar` (v3) | `9ea75fe60b6c461c253dcf3dfa2bd09e91f9926a15ccfaff7a83d31b43df8e6b` |
| `/etc/skylogis/jvm.env` | `35e51436feb0bb852c9539df427a347d04a097f50241ddedf5f150fab5ed7645` |
| `/etc/nginx/sites-available/skylogis.conf` | `0fb7fea597a3df1d09884e698db69c8fa8329c7b78c9821682b99026a743e296` |
| `/etc/skylogis/application.properties` (주석·`spring.datasource.password` 줄 제외한 값 줄) | `4f70f945ba46cdae3b5814795424fe5f7fe83f5507a2bbd1b2a4d9d2dba5ff65` (배포 전 백업과 동일) |
| user-data (IMDSv2 `/latest/user-data`, 3167 B) | `9ac17c8c2622e81d378a762458ff76f51c7cf0e3979f0fb4f36a25f805e945be` |

배포 후 확인(웹 EC2, 명령 출력 기준):
- `/`·`/track?trackingNo=SL-202612-000001`·`/login`·`/resources` 200, 수취인 `이**`·연락처 `********0001`, 웹 EC2→`10.20.30.30:5000/api/customer/1` 200(WireGuard 경로 정상)
- 포털 README(`deploy/README.md` "사전 점검: 메타 노출 금지") grep을 `skylogis` 권한으로 실행해 0건. user-data에서도 같은 패턴 0건
- 내장 `log4j-core-2.14.1.jar`, `jvm.env`의 `trustURLCodebase=true` 유지
- 재기동(정지·시작) 뒤에도 새 JAR·주석 정리한 설정이 디스크에서 그대로 올라옴(위 해시 동일), `cloud-init` 스크립트는 재실행되지 않음, auditd `skylogis_cred_access` 규칙 2건·`lost 0`
- 남은 문자열: `/track` 응답에 일반 HTML 주석 `Case 3: Shipment Found`·`Recipient Information`과 화면 배지 `고객조회 API 연동`이 있다(운영 문구로 판단, 단계·의도 설명 아님)

**복원 주의:** 이 배포보다 앞선 스냅샷(`skylogis-web-baseline-v1`·`v2`)으로 Replace Root Volume 하면 디스크의 JAR와 `/etc/skylogis/application.properties`(·`jvm.env`·nginx 설정) 주석, 그리고 2026-12-10 보완한 `/etc/audit/rules.d/99-skylogis.rules`(`user_exec`에 `uid>=1000` 규칙 추가, 적용 후 `augenrules --load` → `systemctl restart wazuh-agent`)가 이전 상태로 돌아가므로 함께 재적용해야 한다. user-data는 EBS 스냅샷에 들어 있지 않은 인스턴스 속성이라 디스크를 되돌려도 유지되고, 인스턴스를 terraform으로 새로 만들어도 PR #3 템플릿이 쓰이므로 재작업 대상이 아니다. 이 배포 이후 기준선 v3 스냅샷을 새로 뜨면 그 스냅샷으로의 복원에는 해당하지 않는다. **기준선 v3 스냅샷과 S3 `baseline/SHA256SUMS` 갱신은 아직 하지 않았다(⏳).** 그전까지 Replace Root Volume 복구 기준은 v2다.

## 9. V1.2 원본 대비 보정 사항

| 원본 (V1.2) | 이 문서 (확정) | 근거 |
| --- | --- | --- |
| DB 계정 `sky_portal_app` / `SkyLogis!2026#DbProd`, `skylogis_db.*` 전체 SELECT | `webapp_user` (비밀번호는 `accounts-registry.md` §3), `shipment_recipients` 제외 | D-06 |
| 3테이블 스키마 SQL (`shipments.receiver_name` 등) | DB 명세서 8테이블 | D-07 |
| 운송장 `SKY202612030001`, 정규식 `^SKY[0-9]{12}$` | `SL-202612-000003`, `^SL-[0-9]{6}-[0-9]{6}$` | D-08 |
| 다운로드 `SkyLogis_Waybill_Template_2026.xlsx` | `skylogis_waybill_form.zip` | D-09 |
| 5단계 DB 최소권한 = `shipments` 단일 테이블 | 조회 화면에 필요한 테이블만 (`05-remediation/secure-coding-and-hardening.md` §3) | 이력·센터 조인 필요 |
| auditd uid 1500·33만 | `auid>=1000` 추가 | D-21 |
| `OPT_WG` 허용 3306·1514-1515 | 5000(API) 추가 | D-23 |
| 5단계 Egress 잠금 3306·1514-1515·443 | 5000 추가 | D-23 |

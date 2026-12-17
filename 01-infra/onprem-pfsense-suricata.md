# 온프레미스 경계 — SKY-FW01 (pfSense + Suricata + WireGuard)

> **담당:** R-NET · **코드:** `infra/onprem/pfsense-suricata/` (`wireguard-peer.conf`, `pfsense-base-rules.xml`, `suricata-logging.yaml`) · **상태:** Alias·방화벽 룰(WORK W1~W6·DC S1~S4·SIEM M1~M3·OPT_WG G1~G5)·Suricata IDS(WORK_IDS+SRV_IDS, Blocking OFF)·WireGuard 터널(핸드셰이크 정상)·게이트웨이 WG_AWS·Static Route·Outbound NAT(Do not NAT) 적용 완료 (2026-12-07) · 로그 송신(`filterlog` UDP 514, Suricata EVE `syslog-ng` TCP 514)·Suricata ET Open 카테고리 6개 활성·FW-01·FW-08 실측 (2026-12-08)
> 이 문서는 **룰 OFF 기준선**(기본 방화벽·망분리·로깅)만 다룬다. 팀이 추가할 탐지·차단 룰은 `05-remediation/suricata-wazuh-rules.md`에 분리한다.

## 1. 역할

| 기능 | 내용 | 근거 |
| --- | --- | --- |
| 방화벽 (FW) | WireGuard 경계 통제, 업무망·서버망·관제망 망분리 | `project-plan.md` §2.1 |
| IDS | Suricata — ①-2 DB 비정상 조회, ② C2, ③ 내부 이동·LDAP·SMB·Kerberos, DB 유출 패킷 관측 | `project-plan.md` §2.1 |
| VPN 종단 | WireGuard 피어 `10.99.0.2` (교육장 NAT 안에서 AWS로 먼저 연결) | `project-plan.md` §2.3 |
| 기준 시각 | 온프레미스 단일 NTP 기준원 (`10.20.x.1`) | D-18 |
| 로그 송신 | `filterlog` → Wazuh UDP 514 (RFC 5424), Suricata EVE → `syslog-ng` → Wazuh TCP 514 (§6) | `hosts-and-network.md` §3, D-55 |

## 2. 인터페이스

| pfSense 이름 | 장치 | 주소 | VMware 연결 | 비고 |
| --- | --- | --- | --- | --- |
| `WAN` | em0 | DHCP (VMware NAT) | VMnet8 | 인바운드 전부 차단, 포트포워딩 없음 (S-04) |
| `WORK` | em1 | `10.20.20.1/24` | LAN Segment `WORK` | 업무망. Suricata ON |
| `DC` (서버망) | em2 | `10.20.30.1/24` | LAN Segment `SERVER` | Suricata ON |
| `SIEM` (관제망) | em3 | `10.20.40.1/24` | VMnet0 Bridge (유선 NIC 수동 지정) | 물리 L2 스위치 |
| `OPT_WG` | `tun_wg0` | `10.99.0.2/30` | — | IPv4 Upstream gateway **`None`** |

> VMware DHCP는 `WORK`·`SERVER` 세그먼트에서 끈다. 호스트 가상 어댑터를 통한 우회 연결이 없는지 확인한다.

## 3. 방화벽 기준선 룰

### 3.1 Alias (`Firewall > Aliases`)

| 이름 | 타입 | 값 |
| --- | --- | --- |
| `NET_INTERNAL` | Network | `10.20.0.0/16` |
| `NET_AWS` | Network | `10.30.0.0/16` |
| `H_WEB` | Host | `10.30.20.10` |
| `H_DC` / `H_DB` / `H_API` / `H_FS` | Host | `10.20.30.10` / `10.20.30.20` / `10.20.30.30` / `10.20.30.40` |
| `H_WAZUH` | Host | `10.20.40.10` |
| `H_ADMIN` | Host | `10.20.40.201` (노트북 A 유선) |
| `P_AD` | Port | `53`, `88`, `123`, `135`, `389`, `445`, `464`, `636`, `3268`, `49152:65535` |
| `P_MAIL` | Port | `25`, `587`, `143` |
| `P_WAZUH_AGENT` | Port | `1514`, `1515` |

### 3.2 탭별 룰 (위에서부터 평가)

AWS 터널에서 들어온 패킷이 평가되는 순서다.

```mermaid
flowchart TB
  IN["터널에서 복호화된 패킷<br/>출발지 10.30.20.10"] --> GRP{"WireGuard 그룹 탭<br/>비어 있어야 함"}
  GRP -->|룰 없음| OPT{"OPT_WG 탭"}
  OPT -->|"G1 3306"| DB["SKY-DB01"]
  OPT -->|"G2 5000"| API["SKY-API01"]
  OPT -->|"G3 1514-1515"| SIEM["SKY-SIEM01"]
  OPT -->|"그 외 · G5 Block + Log"| LOG["filterlog → Wazuh"]
  DB --> SUR["Suricata DC 인터페이스가<br/>복호화된 SQL 관측"]
  API --> SUR
```

**`WORK` (업무망)** — Anti-Lockout은 그대로 둔다.

| # | 동작 | 프로토콜 | 출발지 | 목적지 | 포트 | Log | 설명 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| W1 | Pass | TCP | WORK net | `H_WAZUH` | `P_WAZUH_AGENT` | | 에이전트 (1515는 등록 기간만 — 운영 시 1514만 남기는 것을 권장) |
| W2 | Block | TCP | WORK net | `10.20.40.0/24` | 22, 443 | ✔ | 관제망 관리 포트 보호 (B-03) |
| W3 | Pass | TCP/UDP | WORK net | `H_DC` | `P_AD` | | 도메인 업무 = 3단계 내부 이동 경로 |
| W4 | Pass | TCP | WORK net | `H_DC` | `P_MAIL` | | Thunderbird ↔ hMailServer |
| W4-1 | Pass | TCP | WORK net | `H_FS` | 445 | | 업무 PC → 파일 서버 SMB 공유 (F-16, D-54) |
| W5 | Block | any | WORK net | `NET_INTERNAL` | * | ✔ | 그 외 세그먼트 간 차단 |
| W6 | Pass | any | WORK net | any | * | | 인터넷 (업데이트, **2단계 C2 출구**) |

> 기본 `Default allow LAN to any`(IPv4·IPv6) 룰은 삭제한다.

**`DC` (서버망)**

| # | 동작 | 프로토콜 | 출발지 | 목적지 | 포트 | Log | 설명 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| S1 | Pass | TCP | DC net | `H_WAZUH` | `P_WAZUH_AGENT` | | 에이전트 |
| S2 | Block | TCP | DC net | `10.20.40.0/24` | 22, 443 | ✔ | 관제망 관리 포트 보호 |
| S3 | Block | any | DC net | `NET_INTERNAL` | * | ✔ | 세그먼트 간 차단 (DC→PC 신규 연결 포함) |
| S4 | Pass | any | DC net | any | * | | 인터넷 |

> **Pass 규칙 로깅 보류 (2026-12-10):** `W6`·`S4` 등 인터넷 허용(Pass) 규칙의 `Log` 옵션은 현재 미적용 상태를 유지한다. 추후 필요해지면 `DC` 탭의 규칙 하나(예: `S4`)부터 켜서 로그량을 확인하며 확장한다.

**`SIEM` (관제망)**

| # | 동작 | 프로토콜 | 출발지 | 목적지 | 포트 | Log | 설명 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| M1 | Pass | TCP | `H_ADMIN` | `10.20.40.1` | 443 | | pfSense 관리 (다른 관제망 호스트는 차단) |
| M2 | Block | any | SIEM net | `NET_INTERNAL`, `NET_AWS` | * | ✔ | 관제망 격리 (에이전트는 붙어오는 구조라 응답만 상태 테이블로 통과) |
| M3 | Block | any | SIEM net | any | * | ✔ | 관제망 인터넷 차단 (Wazuh·AI 업데이트는 각 VM의 NIC1 NAT로) |

**`WireGuard` 인터페이스 그룹 탭** — **완전히 비워 둔다.** 그룹 탭은 `OPT_WG`보다 먼저 평가되므로 `pass any`가 남아 있으면 기준선이 무력화된다.

**`OPT_WG` (AWS 터널)**

| # | 동작 | 프로토콜 | 출발지 | 목적지 | 포트 | Log | 설명 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| G1 | Pass | TCP | `H_WEB` | `H_DB` | 3306 | | 정상 배송 조회 (F-03) |
| G2 | Pass | TCP | `H_WEB` | `H_API` | 5000 | | 고객조회 API (F-04, D-23) |
| G3 | Pass | TCP | `H_WEB` | `H_WAZUH` | 1514:1515 | | 웹 에이전트 (F-05) |
| G3-1 | Pass | TCP | `H_WEB` | `H_DC` | 25 | ✔ | 피싱 메일 전달 — 포털 알림 메일 업무 정당화 (D-36, F-15). Suricata `OPT_WG`에서 SMTP 관측 |
| G4 | Pass | ICMP | `10.30.10.10`, `10.99.0.1` | `H_DB`, `H_WAZUH` | — | | (선택) 경로 진단 |
| G5 | Block | any | any | any | * | ✔ | 기본 차단 — AWS 측 스캔이 Suricata 대신 `filterlog`에 남음 |

**`WAN`** — 인바운드 전부 차단 유지. GUI·SSH·서비스 포트포워딩 금지.

### 3.3 NAT·라우팅

| 설정 | 값 |
| --- | --- |
| Outbound NAT | **Hybrid** + 규칙 `Source 10.20.0.0/16 → OPT_WG : Do not NAT` |
| Gateway | `WG_AWS` = `10.99.0.1` (`OPT_WG`), **Disable Gateway Monitoring Action** 체크 |
| Static Route | `10.30.0.0/16 → WG_AWS` |
| 결과 | AWS에서 온 패킷의 출발지 `10.30.20.10`이 DB·Wazuh·Suricata에 그대로 보인다 |

## 4. WireGuard

| 항목 | 값 |
| --- | --- |
| 패키지 | `System > Package Manager` → WireGuard |
| Tunnel | `tun_wg0`, Listen Port(로컬) 51820, Interface `10.99.0.2/30`, MTU 1380 |
| Peer | 공개키 `<AWS_GW_PUBKEY>`, Endpoint `<게이트웨이_EIP>:51820`, Allowed IPs `10.99.0.1/32, 10.30.0.0/16`, **Keepalive 25** |
| MSS | `OPT_WG` 인터페이스 MSS 1340 |
| 개인키 | pfSense 설정에만 존재, 설정 백업(`config-*.xml`)은 레포에 올리지 않음 |
| 확인 | `Status > WireGuard` 최근 핸드셰이크 `< 180초`, `ping 10.99.0.1` |

## 5. Suricata (IDS, 룰 OFF 기준선)

| 항목 | 기준선 값 |
| --- | --- |
| 적용 인터페이스 | `WORK`, `DC(서버망)` (D-22). `tun_wg0`·`WAN` 미적용 |
| 모드 | IDS(Legacy/alert 전용). **Block Offenders·IPS 모드 끔** |
| 룰셋 | `Default Rules`(엔진 이벤트 룰) 전체 활성 + ET Open은 다운로드(2026-12-03) 후 **카테고리 6개만 활성**: `attack_response`·`botcc`·`botcc.portgrouped`·`current_events`·`exploit`·`malware` (경보만, D-55). **팀 커스텀 룰(`skylogis-ids-ips.rules`)은 끔** |
| EVE JSON | **EVE Output Type = FILE**(§6). Alerts·Drops 켬, Alert Payload = BOTH, 패킷 덤프·추가 HTTP·앱 계층 메타데이터 켬 |
| 프로토콜 로깅 | DNS, FTP, HTTP, HTTP2, IKE, Kerberos, NFS, QUICv1, RFB, SMB, SMTP, TFTP / DHCP, MQTT, SNMP, SSH·TLS Handshakes, Tracked Files / Extended HTTP·TLS·SMTP |
| 꺼진 항목 | HTTP XFF, Ethernet MAC, Anomalies, Flows, NetFlows, Tracked-Files Checksum |
| 관측 범위 | `WORK`: PC↔DC(Kerberos·LDAP·SMB), PC→인터넷(C2). `DC`: 복호화된 웹↔DB/API, 서버망→외부. **같은 서버망 내부(DC↔DB, API↔DB)는 보이지 않음** → 호스트·DB 로그로 보완 |

> EVE Flows가 필요한 시험(웹↔DB 연결 튜플 검증, ONP-08)은 별도 회차에만 켠다.
> MySQL 3306은 Suricata 앱 계층 파서가 없으므로 연결 튜플·페이로드 매칭과 MySQL `general_log`로 증거를 확보한다.

> **룰셋 상태 (2026-12-08 실측):** 이 절의 설계값은 "ET Open 활성"이었지만, 구축 상태는 ET Open을 내려받기만 하고 `Categories`에서 ET 카테고리를 하나도 고르지 않아 `Default Rules`만 동작했다(경보가 `SURICATA QUIC failed decrypt`뿐이었고 `GPL ATTACK_RESPONSE id check returned root` 같은 ET·GPL 시그니처는 `suricata.rules`에 로드되지 않음). 설계값에 맞추려고 WORK_IDS·SRV_IDS 모두 ET 카테고리 6개를 켰다. 6개는 시나리오(C2·exploit·공격 응답)와 트리아지 처리량(시간당 약 200건)을 기준으로 골랐다. `scan`·`policy`·`info`는 정상 트래픽에도 경보가 많아 제외했고, `emerging-trojan.rules`는 받은 ET Open 버전에 없다. `emerging-phishing`은 이 시나리오(내부 메일 + WinRAR 첨부)에서 거의 걸리지 않아 12/08 화면 기준 미선택이다. 켠 뒤 시그니처별 경보량을 관찰하고, 대기열이 밀리면 카테고리를 줄인다. 카테고리 목록은 R-NET 확인 대기.

## 6. 로그 송신 (→ SKY-SIEM01)

| 로그 | 방식 | 설정 |
| --- | --- | --- |
| `filterlog` (방화벽) | 원격 syslog `514/UDP` | `Status > System Logs > Settings` → Remote `10.20.40.10:514`, 포맷 **RFC 5424**, 원격 로그 내용 **Firewall Events**, **"Log packets matched from the default block rules"** 체크 |
| Suricata EVE | **2안 채택(D-55)**: EVE Output Type = **FILE** → pfSense `syslog-ng`가 `eve.json` 새 줄을 `10.20.40.10:514/TCP`로 전달 → SIEM `rsyslog`가 파일에 기록 → Wazuh `localfile json` | 1안(EVE→syslog `514/UDP`)은 §6.2 ①·②와 같은 문제로 쓰지 않는다. 전달기(`syslog-ng`·`rsyslog`)는 로그 운반용이며 추가 솔루션이 아니다 |
| 출발지 | 관제 NIC `10.20.40.1` | UDP: Wazuh `<allowed-ips>10.20.40.1</allowed-ips>`, TCP: `rsyslog` `$AllowedSender` (`onprem-wazuh-siem.md` §3.1) |

### 6.1 Suricata EVE 전달 설정 (pfSense `syslog-ng`)

1. `Services > Suricata > Interfaces`에서 WORK_IDS·SRV_IDS의 `EVE Output Type`을 **FILE**로 바꾸고 인터페이스를 재시작한다. `eve.json`은 인터페이스별로 생긴다.

   | 인터페이스 | `eve.json` 경로 (2026-12-08 확인) |
   | --- | --- |
   | WORK_IDS (`em1`) | `/var/log/suricata/suricata_em151706/eve.json` |
   | SRV_IDS (`em2`) | `/var/log/suricata/suricata_em230946/eve.json` |

   경로의 숫자는 인터페이스를 만들 때 정해지므로 재구축하면 달라진다. `Diagnostics > Command Prompt`에서 `ls -l /var/log/suricata/*/eve.json`으로 다시 확인한다.
2. `System > Package Manager`에서 `syslog-ng`를 설치하고 `Services > Syslog-ng > General`에서 `Enable syslog-ng`를 체크한다.
3. `Services > Syslog-ng > Advanced`에 객체 3개를 추가한다.

   | 종류 | 이름 | 내용 |
   | --- | --- | --- |
   | Source | `s_suricata` | `{ file("/var/log/suricata/suricata_em151706/eve.json" follow-freq(1) flags(no-parse)); file("/var/log/suricata/suricata_em230946/eve.json" follow-freq(1) flags(no-parse)); };` |
   | Destination | `d_siem_suricata` | `{ network("10.20.40.10" port(514) transport("tcp") template("${MESSAGE}\n")); };` |
   | Log | `l_suricata` | `{ source(s_suricata); destination(d_siem_suricata); };` |

   `flags(no-parse)`는 한 줄을 syslog 헤더로 해석하지 않고 통째로 메시지로 읽고, `template("${MESSAGE}\n")`는 JSON 한 줄만 보낸다. 헤더가 없어야 Wazuh JSON decoder가 읽는다(§6.2 ②).
4. SIEM 쪽 수신(`rsyslog`)과 Wazuh 설정은 [`onprem-wazuh-siem.md`](onprem-wazuh-siem.md) §3.1을 따른다.

`syslog-ng`는 시작한 시점 이후의 새 줄부터 보낸다. 기존 `eve.json`(수십~수백 MB)을 처음부터 다시 보내지 않았고, 시작 직후 SIEM의 `/var/log/pfsense-suricata.log`는 546줄이었다. 위 객체 값은 화면 캡처가 아니라 설정 의도이며, 수신 결과(헤더 없는 JSON 한 줄이 `decoder: json`으로 해석됨)로 검증했다.

### 6.2 연동 중 발생한 문제와 해결 (2026-12-08)

| # | 증상 | 원인 | 해결 |
| --- | --- | --- | --- |
| ① | Suricata EVE를 syslog(LOCAL1)로 보내도 SIEM에 도착하지 않음. 방화벽 로그만 도착 | `Remote Syslog Contents = Firewall Events` 범주에 Suricata가 포함되지 않음. `Everything`으로 바꾸면 도착함(사용자 확인) | `Everything`은 pfSense 시스템 로그까지 SIEM으로 보내 범위가 넓어지므로 쓰지 않고, EVE를 파일로 받아 따로 전달하는 2안으로 전환 |
| ② | `Everything`으로 받은 Suricata 줄도 `archives.json`에서 `decoder: null` | RFC 5424 헤더(`1 날짜 호스트 suricata pid - - `)가 JSON 앞에 붙어 Wazuh JSON decoder(`^\s*{`)가 매칭하지 못함 | 헤더 없는 JSON 한 줄을 `rsyslog` 파일로 받아 `localfile json`으로 읽는다. stock `json` decoder와 Suricata 룰 `86601`이 그대로 동작 |
| ③ | `filterlog`가 도착하는데 `decoder`가 비어 있음(`predecoder: null`) | 5424 헤더를 Wazuh predecoder가 풀지 못해 `program_name`이 비고, stock `pf` decoder의 `program_name=filterlog` 조건이 불일치 | Wazuh `pf` decoder의 조건을 5424 헤더 `prematch`로 교체 (`onprem-wazuh-siem.md` §3.1) |
| ④ | 포맷을 BSD(RFC 3164)로 바꿔도 `decoder`가 비어 있음 | pfSense BSD 형식은 호스트명이 없어 Wazuh가 `filterlog[pid]:`를 호스트명으로 읽고 `program_name`이 빔. 호스트명을 넣은 시험 로그는 정상 해석됨 | 포맷은 docs대로 **RFC 5424 유지**(사용자 확정), 위 ③으로 Wazuh 쪽을 수정 |
| ⑤ | `decoder`는 `pf`인데 룰 `87701`(차단)이 걸리지 않음 | 룰 `87700`이 `decoded_as pf` 외에 `program_name filterlog`도 요구. 같은 이름 복사본을 `etc/rules`에 두는 방식은 룰에 적용되지 않음 | `local_rules.xml`에 `87700` `overwrite="yes"` 룰을 추가해 `program_name` 조건 제거 (`onprem-wazuh-siem.md` §3.1) |
| ⑥ | Suricata 경보가 `SURICATA QUIC failed decrypt`뿐이고 FW-08 시그니처가 없음 | ET Open 룰만 내려받고 ET 카테고리를 고르지 않아 `Default Rules`만 동작 (§5 룰셋 상태) | ET 카테고리 6개 활성 후 두 인터페이스 재시작. `suricata.rules`에 `GPL ATTACK_RESPONSE id check returned root`가 `alert`로 로드된 것 확인 |
| ⑦ | FW-08 예시 URL(`testmynids.org/uid/index.html`)을 호출해도 경보 없음 | 도메인이 판매(주차) 페이지로 바뀌어 `uid=0(root)` 본문이 오지 않음(1005바이트 HTML) | 룰이 방향 제한이 없는 점(`any any -> any any`)을 이용해, 요청 본문에 같은 문자열을 실어 보내는 대체 시험 사용 (§7.1) |

## 7. 기준선 검수

| ID | 시험 | 합격 기준 |
| --- | --- | --- |
| FW-01 | `SKY-PC01`에서 `10.20.40.10:22`·`:443` 접속 | 차단 + `filterlog`에 W2 룰 기록 + Wazuh 수신 |
| FW-02 | `SKY-PC01` 도메인 로그온·메일 송수신 | 성공 (W3·W4) |
| FW-03 | `SKY-PC01` → `10.20.30.20:3306` | 차단 + 기록 (W5) |
| FW-04 | 웹 EC2 → `SKY-DB01:3306` 배송 조회 | 성공, DB·Suricata(`DC`)에 출발지 `10.30.20.10` |
| FW-05 | 웹 EC2 → `SKY-DC01:445` | 차단 + `filterlog`(G5) |
| FW-06 | WireGuard 그룹 탭 | 룰 0개 |
| FW-07 | `Status > NTP` | 동기화, 각 자산 오프셋 `< 1s` |
| FW-08 | Suricata `WORK`에서 테스트 시그니처 1건 (`curl http://testmynids.org/uid/index.html`은 2026-12-08 현재 판매 페이지라 사용 불가 → §7.1 대체 시험) | `eve.json` alert → Wazuh 수신 |
| FW-09 | 설정 백업 | `Diagnostics > Backup & Restore` 내보내기 + SHA-256 기록 (기준선 복구 지점) |

### 7.1 2026-12-08 실측

| ID | 시험 | 결과 | 근거 |
| --- | --- | --- | --- |
| FW-01 | `SKY-PC01`에서 `Test-NetConnection 10.20.40.10 -Port 22` | 차단, `archives.json`에 `decoder: pf` 차단 기록 | 사용자 확인(2026-12-08), 출력 캡처는 첨부하지 않음 |
| FW-08 | `SKY-PC01`에서 `curl.exe -s -o NUL -d "uid=0(root) gid=0(root) groups=0(root)" http://testmynids.org/` (시그니처 문자열을 요청 본문에 실음) | `ET ATTACK_RESPONSE Output of id command from HTTP server`·`GPL ATTACK_RESPONSE id check returned root` 경보 2건이 Wazuh 룰 `86601` 경보로 기록 | `2026-12-08T13:17:57Z`, SIEM `archives.json`·`alerts.json` 출력 |
| EVE 수신 | WORK·DC `eve.json` → SIEM | 헤더 없는 JSON 한 줄이 `decoder: json`으로 해석되고 `event_type`(alert·dns·http·tls·fileinfo·quic·smb)이 필드로 추출됨 | SIEM `archives.json` 출력 |
| AI 연동 | 트리아지 DB 적재와 `network_after` | `SKY-AI01` 트리아지 DB(`2026-12-08T13:22Z`)에 filterlog 409건·suricata 134건 적재, 수정 후 이벤트는 `unknown` 0건. Sysmon `curl.exe` 이벤트 기준 `network_after`(10분)가 31행·27행 반환(Suricata 경보 `86601`, dns·quic·http·tls·smb 이벤트, 차단 `87701`) | 노드 읽기 전용 점검 출력(건수만) |

## 8. 장애 점검

| 증상 | 먼저 볼 것 |
| --- | --- |
| WG 핸드셰이크 없음 | 게이트웨이 EIP·SG UDP 51820, Keepalive 25, 교육장 UDP 차단 시 포트 443 전환 |
| AWS→온프레미스 출발지가 `10.99.0.2`로 보임 | `OPT_WG` Upstream gateway가 `None`인지, Outbound NAT `Do not NAT` |
| 웹→DB 일부 쿼리 멈춤 | MTU 1380·MSS 1340, 64KB 초과 `SELECT` 재시험 |
| 룰 OFF인데 차단됨 / 허용됨 | WireGuard 그룹 탭 잔존 룰, 룰 순서, 기존 상태 테이블(`Diagnostics > States` 초기화 후 새 연결로 재시험) |
| Wazuh에 FW 로그 없음 | 원격 syslog 대상·포맷, `SIEM` 탭 룰, Wazuh `allowed-ips` |
| FW 로그는 도착하는데 `decoder`가 비어 있음 | pfSense 로그 형식(5424)과 Wazuh `pf` decoder 조건 (`onprem-wazuh-siem.md` §3.1). `wazuh-logtest`에 `archives.json`의 `full_log` 한 줄을 넣어 본다 |
| Suricata 이벤트가 안 옴 | pfSense `syslog-ng` 서비스·객체(§6.1), `eve.json` 갱신 여부, SIEM `ss -ltnp`에서 TCP 514 LISTEN(`rsyslogd`), `/var/log/pfsense-suricata.log` 증가 |
| Suricata alert가 안 나옴 | `Categories`에서 ET 카테고리 선택·인터페이스 재시작 여부, `/usr/local/etc/suricata/suricata_*/rules/suricata.rules`에서 시그니처 줄이 `alert`(주석 `#alert` 아님)로 로드됐는지 |

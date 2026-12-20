# 관제망 — SKY-SIEM01 (Wazuh SIEM)

> **담당:** R-SIEM · **코드:** `infra/onprem/soc-wazuh/sky-wazuh/` (`ossec.conf`, `agent-install/`) · **상태:** 구축 진행 중 · FW·Suricata 로그 수신 연동 완료 (2026-12-08) · 2026-12-14 점검: DB `general.log` 중앙 `archives.json` 수신, 가시화 룰 `100090`·`100091` `wazuh-logtest` 매칭, `audit-keys` 프로젝트 키 7개 추가(WBS 2.9, [수행 기록](../03-dfir/triage-and-wazuh-logs.md#23-본-수집-및-분석-준비-진행상황-2026-12-14)) (기준일 2026-12-14)
> AWS 웹·온프레미스 에이전트·pfSense/Suricata 로그를 한곳에 모으는 유일한 SIEM. 이 문서는 수집·보관·가시화 기준선이며, 팀 탐지 룰(룰 ON)은 `05-remediation/suricata-wazuh-rules.md`에 둔다.

## 1. 서버 구성

| 항목 | 값 |
| --- | --- |
| 호스트 | `SKY-SIEM01` (노트북 B), Ubuntu 24.04, 4 vCPU / 8GiB / 80GB |
| 구성 | Wazuh **4.14.11** 일체형 (manager + indexer + dashboard) |
| NIC1 | VMware NAT — 설치·업데이트 전용, 기본 경로는 여기 하나만 |
| NIC2 | `10.20.40.10/24` — VMnet0 브리지(유선) → L2 스위치. 게이트웨이 없음 |
| 정적 경로 (NIC2, 영구) | `10.20.0.0/16`, `10.30.0.0/16`, `10.99.0.0/30` via `10.20.40.1` |
| 시각 | UTC, chrony `server 10.20.40.1`, 대시보드 `dateFormat:tz = UTC` |
| 호스트 방화벽 | 1514/1515 ← 에이전트 IP만, 514/UDP·514/TCP(Suricata EVE, §3.1) ← `10.20.40.1`만, 443 ← `10.20.40.201`·`10.20.40.202`·`10.20.40.20`, 22 ← `10.20.40.20`(AI 수집 계정)과 관리자 호스트만, 9200은 외부 미노출 |

검수: 재부팅 후 `ip route get 10.20.30.20` → `via 10.20.40.1 dev <NIC2> src 10.20.40.10`, `ip route get 10.30.20.10` 동일.

## 2. 수집 대상 (에이전트·원격 로그)

```mermaid
flowchart LR
  subgraph SRC["출처"]
    P["001 SKY-PC01<br/>Security · Sysmon · PS"]
    D["002 SKY-DC01<br/>4769 · 4662 · hMail"]
    B["003 SKY-DB01<br/>general.log"]
    A["004 SKY-API01<br/>api.log · auditd"]
    W["005 웹 EC2<br/>Nginx · app · auditd · FIM"]
    FS["006 SKY-FS01<br/>Samba 감사 로그 · FIM"]
    F["SKY-FW01<br/>filterlog · Suricata EVE"]
  end
  subgraph MGR["000 SKY-SIEM01 (skysiem)<br/>Wazuh 4.14.11"]
    RM["remoted 1514/TCP"]
    SL["syslog 514/UDP"]
    RS["rsyslog 514/TCP<br/>→ localfile json"]
    AN["analysisd<br/>디코더 · 룰"]
    AR[("archives.json<br/>전체 이벤트")]
    AL[("alerts.json<br/>level 3 이상")]
    IX[("Indexer<br/>wazuh-archives · wazuh-alerts")]
    DS["Dashboard 443"]
  end
  W -->|WireGuard 경유| RM
  P --> RM
  D --> RM
  B --> RM
  A --> RM
  FS --> RM
  F -->|"filterlog UDP"| SL
  F -->|"EVE syslog-ng TCP"| RS
  RM --> AN
  SL --> AN
  RS --> AN
  AN --> AR
  AN --> AL
  AR --> IX
  AL --> IX
  IX --> DS
  AL -->|"SSH · SCP 22"| AI["SKY-AI01"]
```

| ID | 출처 | 방식 | 수집 로그 |
| --- | --- | --- | --- |
| 000 | `SKY-SIEM01` (`skysiem`) | Wazuh 매니저 (로컬) | 매니저에서 수집한 이벤트 |
| 001 | `SKY-PC01` | Agent | Security, Sysmon, PowerShell/Operational, System, FIM |
| 002 | `SKY-DC01` | Agent | Security(4769·4662·4624·4776·1102), Sysmon, PowerShell, System, Directory Service, hMailServer 로그 |
| 003 | `SKY-DB01` | Agent | MySQL `general.log`·`error.log`, `auth.log`, `audit.log` |
| 004 | `SKY-API01` | Agent | `api.log`, `audit.log`, `auth.log` |
| 005 | `skylogis-web-ec2` | Agent (WireGuard 경유) | Nginx JSON·error, `app.log`, `audit.log`, FIM(whodata) |
| 006 | `SKY-FS01` | Agent | Samba 감사 로그·공유 경로 FIM |
| — | `SKY-FW01` filterlog | syslog `514/UDP` | 방화벽 허용·차단 (RFC 5424) |
| — | `SKY-FW01` Suricata EVE | `syslog-ng` TCP 514 → `rsyslog` → `/var/log/pfsense-suricata.log` → `localfile json` (D-55, §3.1) | alert, dns, http, tls, smb, krb5, smtp 등 |

> ID는 2026-12-09 `SKY-SIEM01`에서 `agent_control -l`로 확인한 등록값이다. 에이전트 재등록 후에는 매니저 목록과 이 표를 대조한다.
> 2026-12-09 `SKY-SIEM01`의 `archives.json`에서 `SKY-DB01`의 `general.log`가 `agent.id=003`으로 수신됨을 확인했다. DB01 조회 시 `agent.id:"003" AND agent.name:"SKY-DB01"`을 사용한다.
> 2026-12-10 `SKY-DC01` 에이전트 `ossec.conf`에 hMailServer `localfile`과 Directory Service `eventchannel`을 추가하고, PowerShell `ModuleLogging\ModuleNames = *` 레지스트리를 등록했다. `SKY-FS01`에 `auditd`를 설치하여 FIM whodata가 동작하도록 했다. `SKY-PC01` Sysmon `ProcessCreate`를 exclude 방식(conhost·wermgr·backgroundTaskHost 제외)으로 변경했다.

## 3. 매니저 설정 (`/var/ossec/etc/ossec.conf`)

```xml
<ossec_config>
  <global>
    <logall_json>yes</logall_json>          <!-- 실습 기간 전체 수신 기록 보관 (archives.json) -->
  </global>

  <remote>
    <connection>secure</connection>
    <port>1514</port>
    <protocol>tcp</protocol>
  </remote>

  <remote>                                    <!-- pfSense filterlog (RFC 5424) -->
    <connection>syslog</connection>
    <port>514</port>
    <protocol>udp</protocol>
    <allowed-ips>10.20.40.1</allowed-ips>
    <local_ip>10.20.40.10</local_ip>
  </remote>

  <!-- Suricata EVE (D-55 2안): rsyslog가 기록한 파일을 읽는다 -->
  <localfile>
    <log_format>json</log_format>
    <location>/var/log/pfsense-suricata.log</location>
  </localfile>
</ossec_config>
```

| 추가 설정 | 값 | 이유 |
| --- | --- | --- |
| `/var/ossec/etc/local_internal_options.conf` | `remoted.verify_msg_id=0` | 웹 EC2 디스크 원복 후 에이전트 카운터(`rids`) 불일치로 인한 수신 거부 방지 |
| Filebeat | `archives.enabled: true` + 인덱스 패턴 `wazuh-archives-*` | 경보 없는 정상 이벤트도 대시보드에서 검색 (기준선·AI 입력) |
| 보관 | 실습 종료까지 삭제 없음, 디스크 70% 경보 | 증거 보존 |

### 3.1 pfSense 방화벽·Suricata 로그 수신 (D-55, 2026-12-08)

pfSense(`SKY-FW01`)의 `filterlog`와 Suricata EVE를 Wazuh가 해석하게 만든 설정이다. pfSense 쪽 설정은 [`onprem-pfsense-suricata.md`](onprem-pfsense-suricata.md) §6.1, 막혔던 원인과 해결 과정은 같은 문서 §6.2에 있다. 요약하면 pfSense가 보내는 RFC 5424 로그를 Wazuh 기본 설정이 해석하지 못해서, `filterlog`는 Wazuh 쪽 decoder·룰을 고치고 Suricata는 JSON 한 줄을 파일로 받아 읽도록 바꿨다.

| 문제 | 해결 | 위치 |
| --- | --- | --- |
| `filterlog`가 도착해도 `decoder`가 비어 있다(`predecoder: null`). Wazuh predecoder는 5424 헤더를 풀지 못해 `program_name`이 비고, stock `pf` decoder가 `program_name=filterlog`를 요구해 매칭이 안 된다 | stock decoder 복사본의 `pf` 부모 조건을 5424 헤더 `prematch`로 교체 | ① |
| decoder는 `pf`로 잡히는데 차단 룰 `87701`이 걸리지 않는다. 룰 `87700`이 `program_name filterlog`도 요구한다 | `local_rules.xml`에 `87700`을 `overwrite="yes"`로 다시 정의해 `program_name` 조건을 뺀다 | ② |
| `filterlog`가 `pf`로 해석되지만 `interface`·`direction` 필드가 빠진다. stock `pf-fields` 정규식이 5번째(`interface`)·8번째(`direction`) CSV 필드를 건너뛴다 (2026-12-10) | `local_decoder.xml`에 `<parent>pf</parent>`의 `pf-fields` sibling 디코더를 추가해 두 필드를 함께 추출 | ⑤ |
| Suricata 줄이 JSON decoder에 안 잡힌다. 5424 헤더가 JSON 앞에 붙어 `^\s*{` 조건이 깨진다 | pfSense에서 JSON 한 줄만 TCP로 보내고, SIEM `rsyslog`가 파일에 그대로 기록, Wazuh는 `localfile json`으로 읽는다. stock `json` decoder와 룰 `86601`이 그대로 동작한다 | ③ ④ |

**① `/var/ossec/etc/decoders/0455-pfsense_decoders.xml`** — stock 파일을 복사해 일부만 고친 것. 같은 이름 파일이 `etc/decoders/`에 있으면 stock 파일 대신 이 파일이 쓰인다. 기존 `<program_name>filterlog</program_name>` 한 줄을 아래 `prematch`로 바꾸고, 첫 번째 `pf-fields` 정규식만 `offset="after_parent"`로 바꾼다. 나머지 정규식(`offset="after_regex"`)은 그대로 둔다.

```xml
<decoder name="pf">
  <prematch>^1 \S+ \S+ filterlog \S+ - - </prematch>
</decoder>
<!-- 첫 번째 pf-fields 정규식만 변경 (헤더 뒤부터 CSV 필드를 읽는다) -->
<regex offset="after_parent">^\S*,\S*,\S*,(\S*),\S*,\S*,(\S*),</regex>
```

**② `/var/ossec/etc/rules/local_rules.xml`** (추가). `etc/rules/`에 stock과 같은 이름의 복사본을 두는 방식은 룰에 적용되지 않았으므로 `local_rules.xml`에서 `overwrite="yes"`로 덮어쓴다.

```xml
<group name="pfsense,">
  <rule id="87700" level="0" overwrite="yes">
    <decoded_as>pf</decoded_as>
    <description>pfSense firewall rules grouped.</description>
  </rule>
</group>
```

**③ `/etc/rsyslog.d/30-pfsense-suricata.conf`** — pfSense `syslog-ng`가 보내는 TCP 514를 받아 JSON 한 줄을 파일로 쓴다. UDP 514는 `wazuh-remoted`가 그대로 쓴다.

```conf
global(maxMessageSize="64k")
$AllowedSender TCP, 10.20.40.1, 127.0.0.1
module(load="imtcp")
template(name="jsononly" type="string" string="%rawmsg%\n")
ruleset(name="pfsuri") {
  action(type="omfile" file="/var/log/pfsense-suricata.log" template="jsononly")
}
input(type="imtcp" port="514" ruleset="pfsuri")
```

- `$AllowedSender`로 TCP 514 송신지를 `10.20.40.1`(pfSense)과 로컬 시험용 `127.0.0.1`로 제한했다. §1의 호스트 방화벽 의도와 같다.
- Suricata JSON 한 줄이 길어 `maxMessageSize`를 올렸다(기본 8k면 잘릴 수 있음).
- `%rawmsg%`는 받은 줄을 그대로 쓴다. pfSense `syslog-ng`가 헤더 없이 JSON만 보내므로 정규식이 필요 없다.

**④ `localfile`** — §3 `ossec.conf` 스니펫의 `/var/log/pfsense-suricata.log` 항목.

**⑤ `/var/ossec/etc/decoders/local_decoder.xml` (2026-12-10 보완)** — 기존 `pf-fields`가 추출하는 8개 필드(`id`, `action`, `protocol`, `srcip`, `dstip`, `srcport`, `dstport`, `length`)를 유지하면서 pfSense CSV 5번째(`interface`)·8번째(`direction`) 필드를 추가 추출한다. `wazuh-logtest`와 매니저 재시작 후 `archives.json` 실제 `filterlog` 이벤트에서 `data.interface`·`data.direction` 생성을 확인했다(사용자 확인 2026-12-10).

```xml
<decoder name="pf-fields">
  <parent>pf</parent>
  <regex type="pcre2">^[^,]*,[^,]*,[^,]*,[^,]*,([^,]+),[^,]*,[^,]*,(in|out),</regex>
  <order>interface,direction</order>
</decoder>
```

**적용·롤백.** 수정 전 `ossec.conf.bak-…`, `ossec.conf.bak2-…`, `local_rules.xml.bak-…`, `local_decoder.xml.bak-20261210`을 만들어 두었다. decoder를 되돌리려면 ①의 복사본을 지우거나 ⑤의 `pf-fields` 블록을 제거하고 매니저를 재시작한다. 룰은 ②를 지운다. 수정 후에는 `wazuh-logtest`로 샘플 매칭을 확인하고 `sudo /var/ossec/bin/wazuh-analysisd -t`로 문법을 검사한 뒤 `sudo systemctl restart wazuh-manager`로 재시작한다.

**확인 명령.** 먼저 `filterlog`는 `location`이 `10.20.40.1`인 줄로 고른다. 이 서버의 `sudo`·`journald` 로그에도 `filterlog` 문자열이 섞여 나오기 때문이다.

```bash
# filterlog 가 pf decoder 로 해석되고 interface·direction 이 추출되는지
sudo tail -n 5000 /var/ossec/logs/archives/archives.json | jq -c 'select(.location=="10.20.40.1") | {decoder: .decoder.name, rule: .rule.id, iface: .data.interface, dir: .data.direction}' | tail -3
# Suricata 줄이 파일에 쌓이는지
sudo tail -n 2 /var/log/pfsense-suricata.log
# TCP 514(rsyslogd), UDP 514(wazuh-remoted)
sudo ss -lntup | grep ':514 '
```

> **주의.** SIEM의 `ufw`는 비활성(`inactive`)이고 `iptables`에도 차단 규칙이 없다. §1 호스트 방화벽 행의 허용·차단 정책은 아직 적용되지 않은 상태다. 이번 연동에서 고치지 않았고 R-SIEM 확인 사항으로 남긴다.

## 4. 이벤트 저장 위치와 읽는 법

| 기록 | 파일 | 인덱스 |
| --- | --- | --- |
| 룰 매칭 경보 (level ≥ 3) | `/var/ossec/logs/alerts/alerts.json` | `wazuh-alerts-*` |
| 전체 수신 이벤트 | `/var/ossec/logs/archives/archives.json` | `wazuh-archives-*` |

| 질문 | 필드 | 주의 |
| --- | --- | --- |
| 어느 장비가 보냈나 | `agent.name`, `agent.id` | 접속자 IP와 다름 |
| 어디서 읽었나 | `location`, `data.win.system.channel` | `EventChannel`만으로 Security·Sysmon 구분 불가 |
| 언제 일어났나 | Windows `data.win.system.systemTime`, Nginx `data.timestamp`, auditd epoch | 바깥 `timestamp`는 Wazuh 기록 시각 — **타임라인은 원본 시각 사용** |
| 무슨 활동인가 | `data.win.system.eventID`, `data.win.eventdata.*`, `full_log` | |
| 왜 경보인가 | `rule.id`, `rule.level`, `rule.description`, `rule.mitre.id` | `eventID`(Windows) ≠ `rule.id`(Wazuh) |
| 원본 대조 | 컴퓨터·채널·`eventRecordID` / 파일 경로·시각·`request_id` | 증거 보존 시 원본 EVTX·로그 파일 별도 확보 |

두 파일을 함께 분석할 때 같은 활동을 두 번 세지 않는다. 기본 룰 경보는 룰 OFF 기간에도 발생할 수 있다.

## 5. 상시 가시화 설정 (룰 OFF 기간 포함)

탐지 룰이 아니라 **수집·인덱싱 보장용**이므로 구축 단계부터 켠다.

### 5.1 CDB `/var/ossec/etc/lists/audit-keys` (추가 줄)

```text
web_app_exec:command
web_proxy_exec:command
user_exec:command
skylogis_cred_access:read
skylogis_log_tamper:write
skylogis_api_change:write
skylogis_api_cred:read
```

### 5.2 가시화 부모 룰 (`/var/ossec/etc/rules/local_rules.xml`)

```xml
<group name="skylogis,web,visibility,">
  <rule id="100090" level="3">
    <decoded_as>json</decoded_as>
    <location>skylogis_access.json</location>
    <field name="request_id">\.+</field>
    <description>SkyLogis Web: Nginx JSON access event</description>
  </rule>
  <rule id="100091" level="3">
    <location>/var/log/skylogis/app.log</location>
    <regex>\[req=</regex>
    <description>SkyLogis Web: Spring application log event</description>
  </rule>
</group>
```

### 5.3 룰 ID 할당 규칙

```mermaid
flowchart TB
  NG["Nginx JSON 이벤트"] --> R90["100090 가시화 부모<br/>L3 · 상시 ON"]
  APP["app.log 이벤트"] --> R91["100091 가시화 부모<br/>L3 · 상시 ON"]
  R90 --> R100["100100 URI JNDI"]
  R90 --> R101["100101 User-Agent JNDI"]
  R90 --> R102["100102 X-Api-Version JNDI"]
  SYSM["Sysmon 이벤트"] --> R201["100201 WinRAR 실행 체인"]
  WIN["Windows Security"] --> R3["100300~100305 AD"]
  FIMV["FIM 550 · 553 · 554"] --> R401["100401 다운로드 폴더 변경"]
  classDef on fill:#e3f2e1,stroke:#2e7d32
  classDef off fill:#fff4e0,stroke:#e67e22
  class R90,R91 on
  class R100,R101,R102,R201,R3,R401 off
```

초록은 구축 단계부터 상시 켜는 가시화 룰, 주황은 룰 ON 단계에서 켜는 탐지 룰이다.

| 범위 | 용도 | 상태 |
| --- | --- | --- |
| `100090`–`100099` | 가시화 부모 룰 | 상시 ON |
| `100100`–`100199` | 1단계 웹·Log4Shell·자격증명 열람 | 룰 ON 단계 |
| `100200`–`100299` | 2단계 피싱·WinRAR·C2 | 룰 ON 단계 |
| `100300`–`100399` | 3단계 AD (Kerberoasting·LDAP·LSASS·PtH) | 룰 ON 단계 |
| `100400`–`100499` | 4단계 무결성 (포털 파일·결산 파일) | 룰 ON 단계 |
| `100500`–`100599` | 5단계 유출·랜섬웨어 모사·안티포렌식 | 룰 ON 단계 |
| `100900`–`100999` | DB·API·경계(Suricata/filterlog) 상관 | 룰 ON 단계 |

새 룰은 반드시 `wazuh-logtest`로 샘플 매칭을 확인한 뒤 매니저를 재시작한다.

### 5.4 추가 검토 가시화 룰 (R-SIEM 판단)

| 대상 | 문제 | 조치안 |
| --- | --- | --- |
| pfSense 단일 차단 패킷 | 기본 룰 `87700`은 level 0이라 `alerts.json`·AI 입력에 남지 않는다 | `<if_sid>87700</if_sid>` level 3 가시화 자식 룰 1개 추가 (ID `100092`) |

> 2026-12-08 확인: 차단 패킷용 stock 룰 `87701`은 level 5이지만 `no_log` 옵션이 있어 `alerts.json`에는 남지 않고 `archives.json`에만 남는다(`87702`는 같은 출발지 18회/45초 반복 시 level 10 경보). 그래서 단일 차단 패킷의 가시화 필요 여부는 위 조치안대로 R-SIEM이 판단한다. `87700` 재정의는 §3.1 ②로 이미 적용했다.

## 6. AI 서버 연동

`SKY-AI01`은 인덱서(9200)를 쓰지 않고 `alerts.json`(판정 대상)과 `archives.json`(판정 맥락)을 SSH로 **증분 수집**해 상시 트리아지한다(D-31, D-53). Wazuh 설정·룰은 바꾸지 않는다.

| 항목 | 값 |
| --- | --- |
| 수집 대상 | `/var/ossec/logs/alerts/alerts.json`, `/var/ossec/logs/archives/archives.json`, 일별 `.json.gz` |
| 방식 | `SKY-AI01`(`10.20.40.20`) → `SKY-SIEM01` `22/TCP`, 주기적 증분 수집(읽은 위치부터 이어 받기, 파일 전체 반복 전송 금지) |
| 계정 | 전용 읽기 계정 `alertfetch` (`wazuh` 그룹만, sudo 없음, SSH 키 인증 전용). `alerts.json`은 `-rw-r----- wazuh:wazuh`이므로 `wazuh` 그룹 소속으로 읽기 가능. 비밀번호 로그인 비활성. 계정 상세는 `accounts-registry.md` §4. (D-44, 기존 `skysiem` 겸용에서 전환) |
| 방화벽 | §1 호스트 방화벽에서 22는 `10.20.40.20`과 관리자 호스트만 허용 |
| 12/04 실측 | 관제망 격리 모드에서 SSH 접속 성공, `alerts.json` 6,075건 수집·파싱 실패 0 |
| 12/08 방화벽·IDS 로그 | §3.1 연동 후 트리아지 DB에 `filterlog`·Suricata 행이 적재되고, `network_after`가 호스트 IP 기준으로 두 출처 행을 함께 반환함을 시험했다(`04-ai/ai-anomaly-timeline-module.md`, 결정 배경 D-55). Suricata 경보는 ET Open 범주 활성화 후 시험 요청으로 전 구간 확인 |
| 주의 | AI 판정 대상은 경보(level 3 이상)다. 경보가 안 되는 이벤트는 `archives.json`에서 판정 근거로만 조회한다. 판정 대상으로 올려야 하면 §5.4처럼 가시화 룰을 추가한다 |

`archives.json` 선행 확인 (D-53). `2026-12-07T10:43Z` `logall_json yes` 적용·확인 완료, 크기·출처 실측은 `04-ai/local-llm-build-log.md` §6-3과 이전 구조 기록 `git show 5a8e068:04-ai/ai-anomaly-timeline-module.md` §4.1.1 미결 7:

```bash
sudo grep -n logall_json /var/ossec/etc/ossec.conf                  # yes 인지
ls -lh /var/ossec/logs/archives/                                     # 파일 존재·크기
sudo wc -l /var/ossec/logs/archives/archives.json                   # 오늘 누적 건수
sudo -u alertfetch head -c 200 /var/ossec/logs/archives/archives.json  # 읽기 권한
```

## 7. 구축 검수

> 결과 열: 레포에 실행 근거(명령 출력·캡처·수행 기록)가 없는 칸은 "미확인"이다(2026-12-20 확인).

| ID | 시험 | 합격 기준 | 결과 |
| --- | --- | --- | --- |
| SOC-01 | 노트북 B 유선(`10.20.40.202`)에서 `https://10.20.40.10` | 대시보드 로그인, 노트북 B Wi-Fi 기본 경로 유지 | 미확인 |
| SOC-02 | `agent_control -l` | `000` 매니저 `Active/Local`, `001`~`006` 에이전트 `Active` | 미확인 (2026-12-09 `agent_control -l`로 등록 ID만 확인, §2) |
| SOC-03 | 출처별 식별 가능한 정상 이벤트 1건씩 (웹 배송 조회, PC 로그온 4624, DC 4769, DB 쿼리, API 요청, FW 차단, Suricata 테스트 경보) | 발생지 원본과 `archives.json`·대시보드 사본이 시각·식별자로 1:1 대조 (ONP-04) | 미확인 (DB `general.log`의 `archives.json` 수신만 확인, 2026-12-14) |
| SOC-04 | 가시화 룰 | `rule.id:100090`, `audit.key:web_app_exec` 검색 결과 ≥ 1 | 미확인 (`100090`·`100091`은 `wazuh-logtest` 매칭만 확인, 2026-12-14) |
| SOC-05 | 재부팅 전후 경로·수신 | 정적 경로 유지, 에이전트 재연결 (ONP-05) | 미확인 |
| SOC-06 | `SKY-AI01`에서 AI 수집 계정으로 `alerts.json`·`archives.json` 수집 | 수집 성공, 같은 계정으로 쓰기 시도 거부 | 미확인 (D-57 이후 AI 입력은 Vector 전송, `alertfetch` 사용 여부 확인 불가 — `04-ai/ai-server-live-analysis.md` §9 #1) |
| SOC-07 | 디스크 여유 | archives 활성 후 하루 증가량 기록, 실습 기간 여유 확인 | 미확인 |

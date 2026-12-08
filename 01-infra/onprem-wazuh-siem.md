# 관제망 — SKY-SIEM01 (Wazuh SIEM)

> **담당:** R-SIEM · **코드:** `infra/onprem/soc-wazuh/sky-wazuh/` (`ossec.conf`, `agent-install/`) · **상태:** 구축 진행 중 (2026-12-05)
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
| 호스트 방화벽 | 1514/1515 ← 에이전트 IP만, 514/UDP ← `10.20.40.1`만, 443 ← `10.20.40.201`·`10.20.40.202`·`10.20.40.20`, 22 ← `10.20.40.20`(AI 수집 계정)과 관리자 호스트만, 9200은 외부 미노출 |

검수: 재부팅 후 `ip route get 10.20.30.20` → `via 10.20.40.1 dev <NIC2> src 10.20.40.10`, `ip route get 10.30.20.10` 동일.

## 2. 수집 대상 (에이전트·원격 로그)

```mermaid
flowchart LR
  subgraph SRC["출처"]
    W["001 웹 EC2<br/>Nginx · app · auditd · FIM"]
    P["002 SKY-PC01<br/>Security · Sysmon · PS"]
    D["003 SKY-DC01<br/>4769 · 4662 · hMail"]
    B["004 SKY-DB01<br/>general.log"]
    A["005 SKY-API01<br/>api.log · auditd"]
    F["SKY-FW01<br/>filterlog · Suricata EVE"]
  end
  subgraph MGR["SKY-SIEM01 Wazuh 4.14.11"]
    RM["remoted 1514/TCP"]
    SL["syslog 514/UDP"]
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
  F --> SL
  RM --> AN
  SL --> AN
  AN --> AR
  AN --> AL
  AR --> IX
  AL --> IX
  IX --> DS
  AL -->|"SSH · SCP 22"| AI["SKY-AI01"]
```

| ID | 출처 | 방식 | 수집 로그 |
| --- | --- | --- | --- |
| 001 | `skylogis-web-ec2` | Agent (WireGuard 경유) | Nginx JSON·error, `app.log`, `audit.log`, FIM(whodata) |
| 002 | `SKY-PC01` | Agent | Security, Sysmon, PowerShell/Operational, System, FIM |
| 003 | `SKY-DC01` | Agent | Security(4769·4662·4624·4776·1102), Sysmon, PowerShell, System, Directory Service, hMailServer 로그 |
| 004 | `SKY-DB01` | Agent | MySQL `general.log`·`error.log`, `auth.log`, `audit.log` |
| 005 | `SKY-API01` | Agent | `api.log`, `audit.log`, `auth.log` |
| — | `SKY-FW01` filterlog | syslog `514/UDP` | 방화벽 허용·차단 (RFC 5424) |
| — | `SKY-FW01` Suricata EVE | syslog 또는 TCP 전달 → `localfile json` | alert, dns, http, tls, smb, krb5, smtp |

> 에이전트 ID는 등록 순서에 따라 달라질 수 있다. 실제 ID는 등록 후 이 표를 갱신한다.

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

  <remote>                                    <!-- pfSense filterlog + Suricata EVE(syslog 1안) -->
    <connection>syslog</connection>
    <port>514</port>
    <protocol>udp</protocol>
    <allowed-ips>10.20.40.1</allowed-ips>
    <local_ip>10.20.40.10</local_ip>
  </remote>

  <!-- Suricata EVE 2안(TCP 전달) 채택 시: rsyslog가 기록한 파일을 읽는다 -->
  <!--
  <localfile>
    <log_format>json</log_format>
    <location>/var/log/skylogis/suricata-eve.json</location>
  </localfile>
  -->
</ossec_config>
```

| 추가 설정 | 값 | 이유 |
| --- | --- | --- |
| `/var/ossec/etc/local_internal_options.conf` | `remoted.verify_msg_id=0` | 웹 EC2 디스크 원복 후 에이전트 카운터(`rids`) 불일치로 인한 수신 거부 방지 |
| Filebeat | `archives.enabled: true` + 인덱스 패턴 `wazuh-archives-*` | 경보 없는 정상 이벤트도 대시보드에서 검색 (기준선·AI 입력) |
| 보관 | 실습 종료까지 삭제 없음, 디스크 70% 경보 | 증거 보존 |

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

## 6. AI 서버 연동

`SKY-AI01`은 인덱서(9200)를 쓰지 않고 `alerts.json`(판정 대상)과 `archives.json`(판정 맥락)을 SSH로 **증분 수집**해 상시 트리아지한다(D-31, D-53). Wazuh 설정·룰은 바꾸지 않는다.

| 항목 | 값 |
| --- | --- |
| 수집 대상 | `/var/ossec/logs/alerts/alerts.json`, `/var/ossec/logs/archives/archives.json`, 일별 `.json.gz` |
| 방식 | `SKY-AI01`(`10.20.40.20`) → `SKY-SIEM01` `22/TCP`, 주기적 증분 수집(읽은 위치부터 이어 받기, 파일 전체 반복 전송 금지) |
| 계정 | 전용 읽기 계정 `alertfetch` (`wazuh` 그룹만, sudo 없음, SSH 키 인증 전용). `alerts.json`은 `-rw-r----- wazuh:wazuh`이므로 `wazuh` 그룹 소속으로 읽기 가능. 비밀번호 로그인 비활성. 계정 상세는 `accounts-registry.md` §4. (D-44, 기존 `skysiem` 겸용에서 전환) |
| 방화벽 | §1 호스트 방화벽에서 22는 `10.20.40.20`과 관리자 호스트만 허용 |
| 12/04 실측 | 관제망 격리 모드에서 SSH 접속 성공, `alerts.json` 6,075건 수집·파싱 실패 0 |
| 주의 | AI 판정 대상은 경보(level 3 이상)다. 경보가 안 되는 이벤트는 `archives.json`에서 판정 근거로만 조회한다. 판정 대상으로 올려야 하면 §5.4처럼 가시화 룰을 추가한다 |

`archives.json` 선행 확인 (D-53). `2026-12-07T10:43Z` `logall_json yes` 적용·확인 완료, 크기·출처 실측은 `04-ai/local-llm-build-log.md` §6-3과 `04-ai/ai-anomaly-timeline-module.md` §4.1.1 미결 7:

```bash
sudo grep -n logall_json /var/ossec/etc/ossec.conf                  # yes 인지
ls -lh /var/ossec/logs/archives/                                     # 파일 존재·크기
sudo wc -l /var/ossec/logs/archives/archives.json                   # 오늘 누적 건수
sudo -u alertfetch head -c 200 /var/ossec/logs/archives/archives.json  # 읽기 권한
```

## 7. 구축 검수

| ID | 시험 | 합격 기준 |
| --- | --- | --- |
| SOC-01 | 노트북 B 유선(`10.20.40.202`)에서 `https://10.20.40.10` | 대시보드 로그인, 노트북 B Wi-Fi 기본 경로 유지 |
| SOC-02 | `agent_control -l` | 001~005 `Active` |
| SOC-03 | 출처별 식별 가능한 정상 이벤트 1건씩 (웹 배송 조회, PC 로그온 4624, DC 4769, DB 쿼리, API 요청, FW 차단, Suricata 테스트 경보) | 발생지 원본과 `archives.json`·대시보드 사본이 시각·식별자로 1:1 대조 (ONP-04) |
| SOC-04 | 가시화 룰 | `rule.id:100090`, `audit.key:web_app_exec` 검색 결과 ≥ 1 |
| SOC-05 | 재부팅 전후 경로·수신 | 정적 경로 유지, 에이전트 재연결 (ONP-05) |
| SOC-06 | `SKY-AI01`에서 AI 수집 계정으로 `alerts.json`·`archives.json` 수집 | 수집 성공, 같은 계정으로 쓰기 시도 거부 |
| SOC-07 | 디스크 여유 | archives 활성 후 하루 증가량 기록, 실습 기간 여유 확인 |

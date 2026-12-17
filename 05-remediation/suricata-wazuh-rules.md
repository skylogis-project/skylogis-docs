# 탐지·차단 룰 설계 (룰 ON) — Suricata · Wazuh · pfSense

> **담당:** R-REM (Wazuh 룰 R-SIEM, Suricata·pfSense 룰 R-NET, 웹 룰 검토 R-AWS) · **코드:** `remediation/suricata-rules/skylogis-ids-ips.rules`, `remediation/wazuh-rules/skylogis_custom_rules.xml`
> 이 문서의 룰은 **공격 수행(룰 OFF) 중에는 비활성**이다. 4단계 분석에서 실제 관측한 로그로 조건을 확정하고, `wazuh-logtest`·`suricata -T`로 문법·매칭을 검증한 뒤 5단계(룰 ON)에서 켠다.
> 아래 XML·룰 본문은 **초안**이다. 필드명은 실제 디코딩 결과로 맞춘다.

## 1. 원칙

| # | 원칙 |
| --- | --- |
| 1 | 보안 솔루션은 pfSense·Suricata·Wazuh 3종만 쓴다. 새 솔루션(WAF·EDR 등)을 추가하지 않는다 |
| 2 | **탐지(경보)와 차단(실제 거부)을 따로 판정**한다(`../00-ssot/project-plan.md` §2.2) |
| 3 | 차단은 원인 제거(패치·권한)가 1순위, 네트워크 차단은 보조. 정상 업무(배송 조회·도메인 로그온·메일)가 깨지면 안 된다 |
| 4 | 룰 ID는 `01-infra/onprem-wazuh-siem.md` §5.3 범위, Suricata SID는 `9000000`대 사용 |
| 5 | 모든 룰에 ATT&CK ID를 붙인다 |

## 2. 룰 카탈로그

공격 단계마다 어떤 센서가 보고 어떤 룰이 잡는지 정리한 그림이다.

```mermaid
flowchart LR
  subgraph ST["공격 단계"]
    S1["1 웹 침투 · DB 조회"]
    S2["2 피싱 · 실행"]
    S3["3 AD 장악"]
    S4["4 워터링홀 · 공급망"]
    S5["5 유출 · 영향"]
  end
  subgraph SE["센서"]
    NGX["Nginx · app.log"]
    AUD["auditd · FIM"]
    HM["hMailServer"]
    WIN["Windows · Sysmon"]
    MY["MySQL general.log"]
    SUR["Suricata"]
  end
  subgraph RU["팀 룰"]
    W1["100100~100104"]
    W2["100200~100202"]
    W3["100300~100305"]
    W4["100401~100402"]
    W5["100500~100503 · 100901"]
    SR["9000101~9000502"]
  end
  S1 --> NGX
  S1 --> AUD
  S1 --> SUR
  S2 --> HM
  S2 --> WIN
  S2 --> SUR
  S3 --> WIN
  S3 --> SUR
  S4 --> AUD
  S5 --> MY
  S5 --> WIN
  S5 --> SUR
  NGX --> W1
  AUD --> W1
  AUD --> W4
  HM --> W2
  WIN --> W2
  WIN --> W3
  WIN --> W5
  MY --> W5
  SUR --> SR
```

| 단계 | 룰 | 엔진 | 조건 요지 | 동작 | ATT&CK | 검증 시험 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `100100` | Wazuh | Nginx `uri`에 JNDI 패턴 (평문·URL 인코딩) | 경보 L12 | T1190 | V1-02 |
| 1 | `100101` | Wazuh | `user_agent`에 JNDI 패턴 | 경보 L12 | T1190 | V1-01 |
| 1 | `100102` | Wazuh | `api_version_hdr`에 JNDI 패턴 | 경보 L12 | T1190 | V1-01 |
| 1 | `100103` | Wazuh | auditd `web_app_exec`에서 `java` 자식이 셸·`curl`·`wget`·`nc` | 경보 L12 | T1059.004 | V1-01 |
| 1 | `100104` | Wazuh | auditd `skylogis_cred_access` (서비스 프로세스 외 열람) | 경보 L10 | T1552.001 | V1-03 |
| 1 | `9000101` | Suricata | `10.30.20.10 → 10.20.30.20:3306` 페이로드에 `employees` 또는 `information_schema`. 정상 포털 쿼리는 `v_partner_manager`만 조회하므로 걸리지 않는다 (D-47) | 경보 | T1213 | V1-04 |
| 2 | `100200` | Wazuh | hMailServer 로그: 외부/비인가 IP에서 `MAIL FROM` 내부 도메인 | 경보 L8 | T1566.001 | V2-01 |
| 2 | `100201` | Wazuh | Sysmon 1 `ParentImage=WinRAR.exe` & `Image ∈ {cmd, powershell, wscript, mshta}` | 경보 L13 | T1203 | V2-02 |
| 2 | `100202` | Wazuh | Sysmon 1 이미지 경로 `%TEMP%\Rar$DI*` 내 스크립트 실행 | 경보 L12 | T1204.002 | V2-02 |
| 2 | `9000201` | Suricata | `WORK` → 외부 비표준 포트 아웃바운드 TCP 세션 | 경보 → ON 시 차단 | T1071.001 | V2-03 |
| 3 | `100300` / `100301` | Wazuh | 4662 기본(L3) → 같은 계정 60초 내 50건 이상(L10) | 경보 | T1087.002 | V3-01 |
| 3 | `100302` | Wazuh | 4769 `TicketEncryptionType=0x17` & 서비스명이 `$`로 끝나지 않음 | 경보 L12 | T1558.003 | V3-02 |
| 3 | `100303` | Wazuh | Sysmon 10 `TargetImage=lsass.exe`, 허용 목록(Defender·Wazuh·Sysmon) 외 | 경보 L13 | T1003.001 | V3-03 |
| 3 | `100304` | Wazuh | 4624 `LogonType=9` & `LogonProcessName=seclogo` (PC 측 PtH 흔적) | 경보 L12 | T1550.002 | V3-04 |
| 3 | `100305` | Wazuh | DC 4624 `LogonType=3` & `NTLM` & 출발 업무망 & 관리자 계정 | 경보 L12 | T1550.002 | V3-04 |
| 3 | `9000301` | Suricata | Kerberos 약한 암호화(RC4) TGS 다수 | 경보 | T1558.003 | V3-02 |
| 3 | `9000302` | Suricata | 업무망 → DC `ADMIN$`/`C$` SMB 공유 접근 | 경보 | T1021.002 | V3-04 |
| 4 | `100401` | Wazuh | FIM `downloads/` 변경·추가 (550/553/554 자식) | 경보 L12 | T1189 | V4-01 |
| 4 | `100402` | Wazuh | 결산 폴더 FIM 변경 (`\\SKY-FS01\Finance`, D-54) | 경보 L10 | T1565.001 | V4-03 |
| 5 | `100500` / `100501` | Wazuh | Sysmon 11 `*.SKYLOCK` 기본(L3) → 60초 내 20건 이상(L13) | 경보 | T1486 | V5-03 |
| 5 | `100502` | Wazuh | Security 1102 / System 104 | 경보 L12 | T1070.001 | V5-04 |
| 5 | `100503` | Wazuh | auditd `skylogis_log_tamper` | 경보 L10 | T1070 | — |
| 5 | `100901` | Wazuh | MySQL `general.log`에서 `shipment_recipients`를 `WHERE` 없이 조회 | 경보 L12 | T1005 | V5-01 |
| 5 | `9000501` | Suricata | 내부 → 외부 단일 세션 클라이언트 전송량 > 400KB | 경보 → ON 시 차단 | T1048 | V5-02 |
| 5 | `9000502` | Suricata | DNS 질의 라벨 40자 이상 반복 (터널링) | 경보 | T1071.004 | V5-02 |

> Suricata는 같은 서버망 내부 통신(DC↔DB, API↔DB)을 보지 못한다. 5단계 덤프가 서버망 내부에서 일어나면 `100901`(DB 로그)이 1차 탐지다.

## 3. Wazuh 룰 초안 (`skylogis_custom_rules.xml`)

카탈로그 중 아래에 XML이 없는 룰(`100103`, `100104`, `100200`, `100202`, `100305`, `100402`, `100503`, `100901`)은 4단계에서 실제 로그 형식(auditd·hMailServer·MySQL 디코딩 결과)을 확인한 뒤 작성한다.

```xml
<!-- 1단계: Log4Shell (부모 100090 = Nginx JSON 가시화 룰) -->
<group name="skylogis,web,log4shell,">
  <rule id="100100" level="12">
    <if_sid>100090</if_sid>
    <field name="uri" type="pcre2">(?i)(\$\{|%24%7b|%2524%257b).*(jndi|lower|upper|:)</field>
    <description>SkyLogis Web: Log4Shell JNDI attempt in URI</description>
    <mitre><id>T1190</id></mitre>
  </rule>
  <rule id="100101" level="12">
    <if_sid>100090</if_sid>
    <field name="user_agent" type="pcre2">(?i)(\$\{|%24%7b).*(jndi|lower|upper|:)</field>
    <description>SkyLogis Web: Log4Shell JNDI attempt in User-Agent</description>
    <mitre><id>T1190</id></mitre>
  </rule>
  <rule id="100102" level="12">
    <if_sid>100090</if_sid>
    <field name="api_version_hdr" type="pcre2">(?i)(\$\{|%24%7b).*(jndi|lower|upper|:)</field>
    <description>SkyLogis Web: Log4Shell JNDI attempt in X-Api-Version header</description>
    <mitre><id>T1190</id></mitre>
  </rule>
</group>

<!-- 2단계: WinRAR CVE-2023-38831 실행 체인 -->
<group name="skylogis,endpoint,phishing,">
  <rule id="100201" level="13">
    <if_group>sysmon_event1</if_group>
    <field name="win.eventdata.parentImage" type="pcre2">(?i)\\WinRAR\.exe$</field>
    <field name="win.eventdata.image" type="pcre2">(?i)\\(cmd|powershell|pwsh|wscript|cscript|mshta)\.exe$</field>
    <description>SkyLogis PC: WinRAR spawned script interpreter (CVE-2023-38831)</description>
    <mitre><id>T1203</id><id>T1204.002</id></mitre>
  </rule>
</group>

<!-- 3단계: AD -->
<group name="skylogis,ad,">
  <rule id="100300" level="3">
    <decoded_as>windows_eventchannel</decoded_as>
    <field name="win.system.eventID">^4662$</field>
    <description>SkyLogis DC: directory service object access (baseline)</description>
  </rule>
  <rule id="100301" level="10" frequency="50" timeframe="60">
    <if_matched_sid>100300</if_matched_sid>
    <same_field>win.eventdata.subjectUserName</same_field>
    <description>SkyLogis DC: burst of directory reads by one account (possible SharpHound)</description>
    <mitre><id>T1087.002</id></mitre>
  </rule>
  <rule id="100302" level="12">
    <decoded_as>windows_eventchannel</decoded_as>
    <field name="win.system.eventID">^4769$</field>
    <field name="win.eventdata.ticketEncryptionType">^0x17$</field>
    <field name="win.eventdata.serviceName" type="pcre2" negate="yes">\$$</field>
    <description>SkyLogis DC: RC4 service ticket requested (possible Kerberoasting)</description>
    <mitre><id>T1558.003</id></mitre>
  </rule>
  <rule id="100303" level="13">
    <if_group>sysmon_event_10</if_group>
    <field name="win.eventdata.targetImage" type="pcre2">(?i)\\lsass\.exe$</field>
    <field name="win.eventdata.sourceImage" type="pcre2" negate="yes">(?i)\\(MsMpEng|wazuh-agent|Sysmon64?)\.exe$</field>
    <description>SkyLogis: LSASS process access by non-allowlisted image</description>
    <mitre><id>T1003.001</id></mitre>
  </rule>
  <rule id="100304" level="12">
    <decoded_as>windows_eventchannel</decoded_as>
    <field name="win.system.eventID">^4624$</field>
    <field name="win.eventdata.logonType">^9$</field>
    <field name="win.eventdata.logonProcessName" type="pcre2">(?i)^seclogo</field>
    <description>SkyLogis PC: NewCredentials logon via seclogo (possible Pass-the-Hash)</description>
    <mitre><id>T1550.002</id></mitre>
  </rule>
</group>

<!-- 4단계: 포털 다운로드 폴더 무결성 -->
<group name="skylogis,integrity,">
  <rule id="100401" level="12">
    <if_sid>550,553,554</if_sid>
    <field name="file">^/var/www/skylogis/downloads/</field>
    <description>SkyLogis Web: partner download file changed (possible watering hole)</description>
    <mitre><id>T1189</id></mitre>
  </rule>
</group>

<!-- 5단계: 랜섬웨어 모사·로그 삭제 -->
<group name="skylogis,impact,">
  <rule id="100500" level="3">
    <if_group>sysmon_event_11</if_group>
    <field name="win.eventdata.targetFilename" type="pcre2">(?i)\.SKYLOCK$</field>
    <description>SkyLogis: .SKYLOCK file created</description>
  </rule>
  <rule id="100501" level="13" frequency="20" timeframe="60">
    <if_matched_sid>100500</if_matched_sid>
    <same_field>agent.name</same_field>
    <description>SkyLogis: mass .SKYLOCK renaming (ransomware simulation)</description>
    <mitre><id>T1486</id></mitre>
  </rule>
  <rule id="100502" level="12">
    <decoded_as>windows_eventchannel</decoded_as>
    <field name="win.system.eventID">^1102$|^104$</field>
    <description>SkyLogis: Windows event log cleared</description>
    <mitre><id>T1070.001</id></mitre>
  </rule>
</group>
```

검증: `/var/ossec/bin/wazuh-logtest`에 4단계에서 확보한 실제 이벤트 JSON을 넣어 각 룰 매칭 → `systemctl restart wazuh-manager`. `if_group` 그룹명(`sysmon_event1`, `sysmon_event_10`, `sysmon_event_11`)은 설치된 기본 룰셋의 실제 그룹명으로 확인한다.

## 4. Suricata 룰 초안 (`skylogis-ids-ips.rules`)

```text
alert tcp 10.30.20.10 any -> 10.20.30.20 3306 (msg:"SKYLOGIS DB web account touched employees/information_schema"; flow:to_server,established; content:"employees"; nocase; classtype:policy-violation; sid:9000101; rev:1;)
alert tcp 10.30.20.10 any -> 10.20.30.20 3306 (msg:"SKYLOGIS DB schema enumeration from web"; flow:to_server,established; content:"information_schema"; nocase; classtype:attempted-recon; sid:9000102; rev:1;)
alert tcp 10.20.20.0/24 any -> !$HOME_NET ![53,80,123,443] (msg:"SKYLOGIS WORK outbound to non-standard port (possible C2)"; flow:to_server,established; classtype:trojan-activity; sid:9000201; rev:1;)
alert krb5 10.20.20.0/24 any -> 10.20.30.10 88 (msg:"SKYLOGIS Kerberos weak encryption requests (possible Kerberoasting)"; krb5.weak_encryption; threshold:type both, track by_src, count 2, seconds 60; classtype:attempted-user; sid:9000301; rev:1;)
alert smb 10.20.20.0/24 any -> 10.20.30.10 445 (msg:"SKYLOGIS admin share access from workstation"; smb.share; content:"ADMIN$"; nocase; classtype:attempted-admin; sid:9000302; rev:1;)
alert tcp $HOME_NET any -> !$HOME_NET any (msg:"SKYLOGIS large outbound transfer"; flow:to_server,established; stream_size:client,>,400000; threshold:type limit, track by_src, count 1, seconds 300; classtype:policy-violation; sid:9000501; rev:1;)
alert dns $HOME_NET any -> any 53 (msg:"SKYLOGIS long DNS label (possible tunneling)"; dns.query; pcre:"/[a-z0-9]{40,}\./i"; threshold:type both, track by_src, count 10, seconds 60; classtype:policy-violation; sid:9000502; rev:1;)
```

- `$HOME_NET`에 `10.20.0.0/16, 10.30.0.0/16`을 넣는다.
- 키워드 지원 여부(`krb5.weak_encryption`, `smb.share`, `stream_size`)는 설치된 Suricata 버전에서 `suricata -T`로 확인한다.
- ON 단계 차단: Suricata `Block Offenders`(Legacy 모드)를 C2·유출 룰(`9000201`, `9000501`)에만 적용하거나, 분석으로 확인한 IOC를 pfSense 차단 룰로 등록한다. 차단 증거는 Suricata drop/blocked 목록 + `filterlog`.

## 5. pfSense 차단 룰 (ON 단계 추가)

| # | 탭 | 동작 | 내용 | 근거 |
| --- | --- | --- | --- | --- |
| P1 | `WORK` | Block + Log | 업무망 → 인터넷: `80`/`443`/`53`(DC 경유) 외 차단 (W6 대체) | C2 출구 축소 |
| P2 | `DC` | Block + Log | 서버망 → 인터넷: 업데이트 저장소 외 차단 | 유출 출구 축소 |
| P3 | `OPT_WG` | 변경 | G1 유지, 단 웹 계정 최소권한 적용 후 / G2·G3 유지 | 정상 업무 유지 |
| P4 | 전역 | Block + Log | 분석에서 확인한 공격자 IP·콜백 주소 Alias `BL_ATTACKER` | IOC 차단 |

## 6. 오탐 관리

| 룰 | 예상 오탐 | 대응 |
| --- | --- | --- |
| `100302` | 레거시 서비스의 정상 RC4 티켓 | 하드닝 후 RC4 사용 계정 0개가 목표, 잔여는 예외 목록 |
| `100303` | 백신·관리 도구의 LSASS 접근 | `sourceImage` 허용 목록 |
| `100401` | 승인된 양식 배포 | 배포 시간 창 기록, 배포 후 해시 대조 |
| `9000201` | 업무 앱의 비표준 포트 | 허용 포트 목록 확정 |
| 기본 `92213` | PowerShell 실행정책 확인 임시 파일 `…\AppData\Local\Temp\__PSScriptPolicyTest_<8>.<3>.ps1` 생성(Sysmon 11, level 15). 기준선 level 15 57건 전부 | 5단계에 level 0 자식 억제 룰 적용: `image`가 `powershell(_ise).exe`이고 파일명이 정확한 형식일 때만. Temp `.ps1` 전체 억제 금지(2단계 드롭 은폐). 공격 기간에는 적용하지 않음(D-53 ⑥), 5.5 재수행으로 공격 경보 유지 확인 |

공격 기간 오탐은 `SKY-AI01` 트리아지 라벨로만 구분하고, AI가 낸 억제 룰 초안은 이 표에 추가한 뒤 5단계에 적용한다(D-53, 이전 구조 기록 `git show 5a8e068:04-ai/ai-anomaly-timeline-module.md` §4.1).

오탐·미탐 결과는 `verification-off-vs-on.md` §3 대조표에 기록한다.

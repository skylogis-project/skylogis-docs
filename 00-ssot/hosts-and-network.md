# 하늘로지스 호스트 및 네트워크 기준표 (SSOT)

> IP·호스트명·포트·라우팅·물리 배치의 단일 기준. 변경은 이 문서를 먼저 고치고 `decision-log.md`에 기록한다.
> 원칙: `project-plan.md` §2.3 · 구성도(`../assets/infra/architecture.png`) · 기준일 2026-12-05

## 1. 도메인 및 대역 요약

| 구분 | 값 |
| --- | --- |
| 내부 AD 도메인 | `skylogis.local` (NetBIOS `SKYLOGIS`, 도메인 기능 수준 2016) |
| 대외 서비스 도메인 | `skylogis.co` (Route 53 + ACM, ALB 443 종단) |
| 내부 메일 도메인 | `skylogis.co` (`SKY-DC01` hMailServer) |
| 모기업 도메인 (시나리오) | `skygroup.co` (`finance@skygroup.co`) |
| AWS VPC | `10.30.0.0/16` (`ap-northeast-2`) |
| VPN 터널 | `wg0` `10.99.0.0/30` — `.1` AWS 게이트웨이 EC2 / `.2` `SKY-FW01` |
| 온프레미스 전체 | `10.20.0.0/16` |
| 표준 시각 | 전 자산 UTC (`Etc/UTC`) |

### 1.1 서브넷

| 영역 | 이름 | CIDR | 게이트웨이 | 비고 |
| --- | --- | --- | --- | --- |
| AWS Public A | `skylogis-pub-2a` | `10.30.10.0/24` | IGW | 게이트웨이 EC2, ALB 노드 |
| AWS Public C | `skylogis-pub-2c` | `10.30.11.0/24` | IGW | ALB 노드 전용 (ALB 2AZ 요건) |
| AWS Private (DMZ) | `skylogis-priv-dmz-2a` | `10.30.20.0/24` | 게이트웨이 EC2 ENI | 배송 포털 웹 EC2 |
| 업무망 | pfSense `WORK` | `10.20.20.0/24` | `10.20.20.1` | 업무 PC |
| 서버망 | pfSense `DC` | `10.20.30.0/24` | `10.20.30.1` | DC·DB·API |
| 관제망 | pfSense `SIEM` | `10.20.40.0/24` | `10.20.40.1` | 물리 L2 폐쇄망, Wazuh·AI |

## 2. 자산별 호스트·IP·포트 명세

```mermaid
flowchart TB
  subgraph AWS["AWS VPC 10.30.0.0/16 · ap-northeast-2"]
    subgraph PUBA["pub-2a 10.30.10.0/24"]
      GW["skylogis-gw-ec2<br/>10.30.10.10 + EIP<br/>wg0 10.99.0.1"]
      C2["skylogis-c2-ec2<br/>10.30.10.20 + EIP<br/>SSH 리버스 터널"]
      ALBA["ALB 노드 A"]
    end
    subgraph PUBC["pub-2c 10.30.11.0/24"]
      ALBC["ALB 노드 C"]
    end
    subgraph PRIV["priv-dmz-2a 10.30.20.0/24"]
      WEB["skylogis-web-ec2<br/>10.30.20.10"]
    end
  end
  subgraph ONP["온프레미스 10.20.0.0/16"]
    FW["SKY-FW01<br/>WAN VMware NAT<br/>OPT_WG 10.99.0.2"]
    subgraph WORKN["WORK 10.20.20.0/24"]
      PC["SKY-PC01 .10"]
    end
    subgraph SRVN["DC 서버망 10.20.30.0/24"]
      DC["SKY-DC01 .10"]
      DB["SKY-DB01 .20"]
      API["SKY-API01 .30"]
      FS["SKY-FS01 .40"]
    end
    subgraph SOCN["SIEM 관제망 10.20.40.0/24"]
      SIEM["SKY-SIEM01 .10"]
      AI["SKY-AI01 .20"]
    end
  end
  ALBA --> WEB
  ALBC --> WEB
  WEB --> GW
  WEB -.->|"1389 · 8888 · 4444<br/>JNDI 콜백"| C2
  GW <==>|"WireGuard UDP 51820"| FW
  FW ---|".1"| WORKN
  FW ---|".1"| SRVN
  FW ---|".1"| SOCN
```

| 구분 | 호스트명 | 영역 | 사설 IP | OS / 스펙 | 주요 포트 / 역할 |
| --- | --- | --- | --- | --- | --- |
| AWS | `skylogis-alb` | Public 2a/2c | AWS Managed | ALB | `443/TCP`, `80→443` 리다이렉트. SG는 팀·Kali·거래처 핫스팟 공인 IP `/32`만 허용 |
| AWS | `skylogis-gw-ec2` | Public 2a | `10.30.10.10` + 고정 EIP | Ubuntu 24.04 `t3.micro` | `51820/UDP` WireGuard 서버(`10.99.0.1`), Private 아웃바운드 SNAT. Wazuh 미설치(GW ENI Flow Logs로 대체) |
| AWS | `skylogis-web-ec2` | Private 2a (DMZ) | `10.30.20.10` | Ubuntu 24.04 `t3.small`, EBS 30GB | Nginx `80` ← ALB, Spring Boot `127.0.0.1:8080`, Log4j 2.14.1. 공인 IP·SSH 없음(SSM 전용) |
| AWS | `skylogis-c2-ec2` | Public 2a | `10.30.10.20` + 고정 EIP | Ubuntu 24.04 `t3.micro`, EBS 8GB | **공격 시나리오 전용 C2 릴레이**(D-32). SSH 리버스 터널로 Kali 도구 중계(`1389` LDAP, `8888` HTTP, `4444` 리버스셸). `sshd_config` `GatewayPorts yes`. IAM 역할 없음. SG `skylogis-c2-sg`: `22/TCP` ← Kali IP `/32`, `1389·8888·4444/TCP` ← `skylogis-web-sg`. 12/28 해체까지 상시 가동(D-43, `TFVARS` `enable_c2 = true`). 공격이 없을 때는 Kali SSH 터널만 해제 |
| 경계 | `SKY-FW01` | 온프레미스 경계 | `10.20.20.1` / `10.20.30.1` / `10.20.40.1` / `10.99.0.2` | pfSense (FreeBSD) + Suricata | WireGuard 종단, 망분리 FW, IDS, NTP 기준원, `filterlog`→Wazuh |
| 업무망 | `SKY-PC01` | `WORK` | `10.20.20.10` | Windows 10 22H2 | 경영지원팀 업무 PC. Thunderbird, WinRAR 6.22, Sysmon, Wazuh Agent |
| 서버망 | `SKY-DC01` | `DC` | `10.20.30.10` | Windows Server 2022 | AD DS·DNS(53)·Kerberos(88)·LDAP(389/636/3268)·SMB(445), hMailServer SMTP(25/587)·IMAP(143) |
| 서버망 | `SKY-DB01` | `DC` | `10.20.30.20` | Ubuntu 24.04, MariaDB 10.11.14 | `3306/TCP`, DB `skylogis_db` |
| 서버망 | `SKY-API01` | `DC` | `10.20.30.30` | Ubuntu Server 24.04 LTS (1 vCPU/2GB/10GB) | `5000/TCP` FastAPI — 고객조회(`shipment_recipients`, `customer_api`) + 파트너 로그인 인증(`partner_accounts`, `partner_api`) 전담 (D-52) |
| 서버망 | `SKY-FS01` | `DC` | `10.20.30.40` | Ubuntu Server 24.04 LTS (1 vCPU/1GB/20GB) | `445/TCP` Samba — 파일 공유(`Finance` 결산, 포털 다운로드 양식). AD 도메인 조인, Wazuh Agent |
| 관제망 | `SKY-SIEM01` (OS 호스트명 `skysiem`) | `SIEM` | NIC2 `10.20.40.10` (NIC1 VMware NAT) | Ubuntu 24.04, Wazuh 4.14.11 일체형 | `1514/TCP` 에이전트, `1515/TCP` 등록, `514/UDP` syslog(filterlog), `514/TCP` rsyslog(Suricata EVE, D-55), `443/TCP` 대시보드, `9200/TCP` 인덱서(관제망 내부 전용) |
| 관제망 | `SKY-AI01` | `SIEM` | `10.20.40.20` | 맥미니(M6, 32GB), 로컬 `oMLX`(D-57). 노트북 C는 AI 노드에서 제외 | 로컬 LLM 분석 서버. Vector 수신 `8080/TCP`(`/ingest`), 사건 카드 화면 `8185/TCP`, 현황판 `8180/TCP`. 관제망 연결은 노트북 C와 같은 유선 연결(사용자 확정 2026-12-17). 호스트 방화벽은 아직 설정하지 않았고, 설정할 때 출발지는 `10.20.40.10`(`SKY-SIEM01`)만 허용한다(사용자 확정 2026-12-17) |
| 외부 | `kali-attacker` | 교육장 Wi-Fi | `<실습 시 기입>` | Kali Linux | 공격 수행. 공인 IP는 실습마다 `allowed_cidrs`에 등록 |

## 3. 허용 통신 매트릭스 (룰 OFF 기준선)

실선은 허용(F), 점선은 기본 차단(B) 경로다.

```mermaid
flowchart LR
  EXT["외부 허용 IP"] -->|"F-01 443"| ALB["ALB"]
  ALB -->|"F-02 80"| WEB["웹 EC2"]
  WEB -->|"F-03 3306"| DB["SKY-DB01"]
  WEB -->|"F-04 5000"| API["SKY-API01"]
  WEB -->|"F-05 1514-1515"| SIEM["SKY-SIEM01"]
  PC["SKY-PC01"] -->|"F-06 AD 포트"| DC["SKY-DC01"]
  PC -->|"F-07 메일"| DC
  PC -->|"F-08 1514"| SIEM
  SRV["서버망 DC · DB · API"] -->|"F-08 1514"| SIEM
  FW["SKY-FW01"] -->|"F-09 514"| SIEM
  SIEM -->|"F-17 8080"| AI["SKY-AI01"]
  PC -->|"F-12 인터넷"| NET(("인터넷"))
  PC -->|"F-16 445"| FS["SKY-FS01"]
  PC -.->|"B-01 차단"| DB
  WEB -->|"F-15 SMTP 25<br/>D-36"| DC
  WEB -.->|"B-02 그 외 차단"| DC
  PC -.->|"B-03 22 · 443 차단"| SIEM
```

> "룰 OFF"는 팀이 작성할 탐지·차단 룰을 적용하기 전 상태다. 아래 기본 방화벽·망분리 규칙은 실습 내내 유지한다. 세부 룰 순서는 `01-infra/onprem-pfsense-suricata.md` §3.

| # | 출발지 | 목적지 | 포트 | 적용 위치 | 업무 근거 |
| --- | --- | --- | --- | --- | --- |
| F-01 | 외부 허용 IP | `skylogis-alb` | `443`, `80` | `skylogis-alb-sg` | 배송 조회·자료실 |
| F-02 | `skylogis-alb` | `10.30.20.10` | `80` | `skylogis-web-sg` | ALB→Nginx |
| F-03 | `10.30.20.10` | `10.20.30.20` | `3306/TCP` | `OPT_WG` | 정상 배송 조회 (`webapp_user`) |
| F-04 | `10.30.20.10` | `10.20.30.30` | `5000/TCP` | `OPT_WG` | 고객조회 + 파트너 로그인 인증 API (D-52) |
| F-05 | `10.30.20.10` | `10.20.40.10` | `1514-1515/TCP` | `OPT_WG` | 웹 Wazuh 에이전트 |
| F-06 | `10.20.20.0/24` | `10.20.30.10` | AD: `53`, `88`, `123/UDP`, `135`, `389`, `445`, `464`, `636`, `3268`, `49152-65535/TCP` | `WORK` | 도메인 로그온·GPO (= 3단계 내부 이동 경로) |
| F-07 | `10.20.20.0/24` | `10.20.30.10` | 메일: `25`, `587`, `143` | `WORK` | Thunderbird ↔ hMailServer |
| F-08 | `10.20.20.0/24`, `10.20.30.0/24` | `10.20.40.10` | `1514/TCP` (상시), `1515/TCP` (등록 기간) | `WORK`, `DC` | 온프레미스 에이전트 |
| F-09 | `10.20.40.1` | `10.20.40.10` | `514/UDP` (filterlog), `514/TCP` (Suricata EVE, `syslog-ng` 전달, D-55) | `SKY-FW01` 로컬 송신 | 경계 로그 |
| F-10 | `10.20.40.20` | `10.20.40.10` | `22/TCP` (SSH/SCP로 `alerts.json` 읽기 전용 수집), `443/TCP` (대시보드 비교) | 관제망 L2 직접 | 이전 구조(D-31·D-53, 노트북 C) 기준 — D-57로 수집 방향이 바뀌어 F-17로 대체. 현재 사용 여부는 확인 불가(사용자 2026-12-17) |
| F-11 | 관리자 호스트 `10.20.40.201`·`10.20.40.202` | `10.20.40.1:443`, `10.20.40.10:443` | `443/TCP` | `SIEM` / Wazuh 호스트 방화벽 | pfSense·Wazuh 관리 |
| F-12 | 각 내부망 | 인터넷 | any | 각 탭 마지막 | 업데이트 (`SIEM`은 차단 권장, NIC1로 별도) |
| F-13 | Kali 공인 IP | `skylogis-c2-ec2` EIP | `22/TCP` | `skylogis-c2-sg` | SSH 리버스 터널 수립 (D-32) |
| F-14 | `10.30.20.10` | `10.30.10.20` | `1389`, `8888`, `4444/TCP` | `skylogis-c2-sg` | JNDI·HTTP·리버스셸 콜백 (VPC 로컬 경로, D-32) |
| F-15 | `10.30.20.10` | `10.20.30.10` | `25/TCP` | `OPT_WG` G3-1 | 피싱 메일 전달 — 웹 EC2 → hMailServer (D-36). 포털 알림 메일 업무로 정당화되는 "설정 미흡" 기준선 |
| F-16 | `10.20.20.0/24` | `10.20.30.40` | `445/TCP` | `WORK` | 업무 PC → 파일 서버 SMB 공유 (결산·양식) |
| F-17 | `10.20.40.10` | `10.20.40.20` | `8080/TCP` (Vector가 `archives.json` 원본을 `/ingest`로 전송) | 관제망 L2 직접 | AI 분석 원본 로그 수신 (D-57). 맥미니 호스트 방화벽은 아직 설정하지 않았고, 설정할 때 출발지는 `10.20.40.10`(`SKY-SIEM01`)만 허용한다(사용자 확정 2026-12-17) |
| B-01 | 내부망 간 그 외 전부 | `10.20.0.0/16` | any | 각 탭 (Log 체크) | 세그먼트 간 기본 차단 |
| B-02 | `OPT_WG` 그 외 전부 | any | any | `OPT_WG` 기본 차단 (Log) | 클라우드→내부 확산 차단 |
| B-03 | 업무망·서버망 | `10.20.40.0/24` | `22`, `443` | `WORK`, `DC` (Log) | 관제망 관리 포트 보호 |

- 같은 서버망 내부 통신(`SKY-API01`↔`SKY-DB01`, `SKY-DC01`↔`SKY-DB01`, `SKY-DC01`↔`SKY-FS01`)은 pfSense를 거치지 않는다 → 호스트 방화벽(`ufw`)과 MySQL 권한으로 통제하고, 증거는 호스트·DB 로그로 확보한다.
- 관제망 내부 통신(호스트↔Wazuh, `SKY-AI01`↔`SKY-SIEM01`)도 L2 직접 전달 → Wazuh·AI 서버 호스트 방화벽으로 출발지를 제한한다.
- 피싱 메일 전달 경로(D-36): 웹 EC2 경유로 확정 → `OPT_WG` G3-1에 `10.30.20.10 → 10.20.30.10:25` 추가 완료.

## 4. 라우팅

| 위치 | 목적지 | 다음 홉 | 비고 |
| --- | --- | --- | --- |
| AWS Public RT | `0.0.0.0/0` | IGW | `pub-2a`, `pub-2c` |
| AWS Private RT | `10.20.0.0/16`, `0.0.0.0/0` | 게이트웨이 EC2 ENI | `source_dest_check=false`, 독립 ENI라 `-replace` 후에도 유지 |
| 게이트웨이 EC2 | `10.20.0.0/16` | `wg0` (무 NAT) | 외부 NIC만 `MASQUERADE` |
| `SKY-FW01` | `10.30.0.0/16` | `10.99.0.1` (`OPT_WG`) | Upstream gateway `None`, 게이트웨이 모니터링 액션 해제, Outbound NAT Hybrid + `10.20.0.0/16 → OPT_WG` Do not NAT |
| `SKY-SIEM01` | `10.20.0.0/16`, `10.30.0.0/16`, `10.99.0.0/30` | `10.20.40.1` via NIC2 | 기본 경로는 NIC1(NAT) 하나만 |
| `SKY-AI01` | `10.20.40.0/24` | 노트북 C와 같은 유선 연결로 관제망 L2에 연결 (맥미니, D-57, 사용자 확정 2026-12-17). IP는 노트북 C 때의 `10.20.40.20` 그대로 | 구축 중에는 환경 세팅용 임시 원격 접속 경로(Wi-Fi 경유)가 있고, 구축이 끝나면 그 경로를 제거하고 Wi-Fi 연결을 끊는다(사용자 확정 2026-12-17). 노트북 C 시절의 Wi-Fi 동시 연결·UFW 규칙(D-46)은 이전 구조 기록이다. 맥미니의 호스트 방화벽은 아직 설정하지 않았고, 설정할 때 출발지는 `10.20.40.10`(`SKY-SIEM01`)만 허용한다(사용자 확정 2026-12-17) |
| 노트북 A·B 호스트 | `10.20.40.0/24` | 유선 NIC 직접 | 기본 게이트웨이 비움, 인터넷은 Wi-Fi 유지 |

## 5. WireGuard 파라미터

| 항목 | 게이트웨이 EC2 | `SKY-FW01` |
| --- | --- | --- |
| 터널 주소 | `10.99.0.1/30` | `10.99.0.2/30` |
| 포트 / 엔드포인트 | `ListenPort 51820` (차단 시 `443`) | `<게이트웨이_EIP>:51820` |
| AllowedIPs | `10.99.0.2/32, 10.20.0.0/16` | `10.99.0.1/32, 10.30.0.0/16` |
| Keepalive | 미설정 | `25` (교육장 NAT 세션 유지, 필수) |
| MTU / MSS | `1380` + `--clamp-mss-to-pmtu` | MTU `1380` / MSS `1340` |
| 개인키 보관 | SSM Parameter Store `SecureString` (`/skylogis/*`, 웹 Role 명시 Deny) | pfSense 설정 백업 (레포 미커밋) |

## 6. 물리 배치 (관제망 폐쇄망)

```mermaid
flowchart LR
  subgraph A["노트북 A · 온프레미스 운영"]
    AWIFI["Wi-Fi<br/>인터넷 · WireGuard 외곽"]
    FW["SKY-FW01"]
    PC["SKY-PC01"]
    DC["SKY-DC01"]
    DB["SKY-DB01"]
    API["SKY-API01"]
    FS["SKY-FS01"]
    ANIC["유선 NIC<br/>10.20.40.201"]
  end
  subgraph B["노트북 B · 관제"]
    SIEM["SKY-SIEM01<br/>NIC2 10.20.40.10"]
    BNIC["유선 NIC<br/>10.20.40.202"]
    BWIFI["Wi-Fi"]
  end
  subgraph C["맥미니 · AI 분석 (로컬 oMLX)"]
    AI["SKY-AI01<br/>맥미니 10.20.40.20"]
    CWIFI["Wi-Fi<br/>구축 시에만"]
  end
  SW{{"L2 스위치<br/>업링크 없음"}}
  FW -->|"WAN · VMnet8 NAT"| AWIFI
  FW -->|"SIEM NIC · VMnet0 브리지"| ANIC
  PC --- FW
  DC --- FW
  DB --- FW
  API --- FW
  FS --- FW
  ANIC === SW
  BNIC === SW
  AI === SW
  SIEM --- BNIC
  AI -.->|"온라인 모드에서만"| CWIFI
  SIEM -.->|"NIC1 NAT · 설치 · 업데이트"| BWIFI
```

| 장비 | 구동 VM | 관제망 연결 | 호스트 유선 IP |
| --- | --- | --- | --- |
| 노트북 A (온프레미스 운영, 32GB) | `SKY-FW01`, `SKY-PC01`, `SKY-DC01`, `SKY-DB01`, `SKY-API01`, `SKY-FS01` | `SKY-FW01` `SIEM` NIC(`10.20.40.1`) → VMnet0 브리지(유선 NIC 수동 지정) | `10.20.40.201` |
| 노트북 B (관제, 16GB) | `SKY-SIEM01` (4 vCPU / 8GiB / 80GB) | NIC2 `10.20.40.10` → VMnet0 브리지 | `10.20.40.202` |
| 맥미니 (AI 분석, 32GB) | `SKY-AI01` — VM이 아니라 호스트 자체(D-57). 노트북 C는 AI 노드에서 제외 | 노트북 C와 같은 유선 연결로 관제망 L2 스위치에 연결 | 해당 없음 (호스트가 `SKY-AI01`) |
| L2 스위치 | — | 인터넷 업링크 없음. A·B·C 유선 직결 (WAN 비운 공유기 LAN 포트 대체 가능) | — |

- 각 노트북의 Wi-Fi는 인터넷·WireGuard 외곽 연결용으로만 쓴다. 유선 NIC와 Wi-Fi 사이의 인터넷 연결 공유·브리지는 끈다.
- 노트북 A 내부: `WAN`은 VMnet8(NAT), `WORK`·`DC`는 서로 다른 LAN Segment(VMware DHCP 끔).

### 6.1 VM 자원 배정 (노트북 A)

| VM | vCPU / RAM / 디스크 |
| --- | --- |
| `SKY-FW01` | 2 / 3GiB / 24GB |
| `SKY-PC01` | 2 / 6GiB / 80GB |
| `SKY-DC01` | 2 / 4GiB / 64GB |
| `SKY-DB01` | 2 / 2GiB / 32GB |
| `SKY-API01` | 1 / 2GiB / 10GB |
| `SKY-FS01` | 1 / 1GiB / 20GB |

## 7. 시각 동기화 기준

| 자산 | 설정 | 확인 |
| --- | --- | --- |
| AWS EC2 | `Etc/UTC` + chrony → `169.254.169.123` | `chronyc tracking` 오프셋 `< 1s` |
| `SKY-FW01` | `Etc/UTC` + NTP 서비스(인터넷 풀 동기화) → 온프레미스 기준원 | `Status > NTP` |
| `SKY-DC01` | VM 시간 동기화 끔, `w32tm /config /manualpeerlist:10.20.30.1 /syncfromflags:manual /reliable:yes` | `w32tm /stripchart /computer:10.20.30.1 /samples:3` |
| `SKY-PC01` | 도메인 계층(DC) 추적 | `w32tm /query /status` |
| `SKY-DB01`, `SKY-API01` | UTC + chrony `server 10.20.30.1`, MySQL `default-time-zone='+00:00'` | `chronyc tracking`, `SELECT @@global.time_zone, NOW();` |
| `SKY-SIEM01` | UTC + chrony `server 10.20.40.1`, 대시보드 `dateFormat:tz=UTC` | `chronyc tracking` |
| `SKY-AI01` (맥미니) | 별도 동기화 설정을 정하지 않음(사용자 확정 2026-12-17) | — |

공격 직전 전 자산의 오프셋(`< 1s`)을 `03-dfir/master-timeline-ioc.md`의 시각 기준 표에 기록한다.

# 하늘로지스 호스트 및 네트워크 기준표 (SSOT)

## 1. 도메인 및 대역 요약
- **내부 AD 도메인:** `skylogis.local`
- **대외 서비스 도메인:** `skylogis.co`
- **모기업 도메인 (시나리오):** `skygroup.co` (`finance@skygroup.co`)
- **AWS VPC:** `10.30.0.0/16`
- **온프레미스 전체:** `10.20.0.0/16`
  - 업무망: `10.20.20.0/24` (GW `10.20.20.1`)
  - 서버망: `10.20.30.0/24` (GW `10.20.30.1`)
  - 관제망: `10.20.40.0/24` (GW `10.20.40.1`, 물리 L2 폐쇄망)

## 2. 자산별 호스트·IP·포트 명세

| 구분 | 호스트명 | 영역 / 서브넷 | 사설 IP | OS / 스펙 | 주요 포트 / 역할 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **AWS** | `skylogis-alb` | Public Subnet | AWS Managed | ALB (프리티어) | `443/TCP` (팀·Kali 공인 IP 화이트리스트만 허용) |
| **AWS** | `skylogis-gw-ec2` | Public Subnet | `<입력>` | Ubuntu / AL2023 (`t3.micro`) | `51820/UDP` WireGuard VPN 라우터 + Private NAT |
| **AWS** | `skylogis-web-ec2` | Private Subnet (DMZ) | `10.30.20.10` | Ubuntu 24.04 (`t3.small`, 30GB) | Java/Spring + Log4j 2.14.1, auditd(execve), 공인 IP 없음 |
| **경계** | `sky-pfsense` | 온프레미스 경계 | `10.20.40.1` (관제 NIC) | FreeBSD (pfSense+Suricata) | `51820/UDP` WireGuard 종단, 망분리·IDS(공격 시 룰 OFF) |
| **업무망** | `SKY-PC01` | 업무망 (`10.20.20.0/24`) | `<입력>` | Windows 10 22H2 | Thunderbird, 취약 WinRAR 6.22(CVE-2023-38831), Sysmon |
| **서버망** | `SKY-DC01` | 서버망 (`10.20.30.0/24`) | `10.20.30.10` | Windows Server 2022 | AD(`skylogis.local`), hMailServer(SMTP/IMAP), DNS/LDAP/Kerberos |
| **서버망** | `SKY-DB01` | 서버망 (`10.20.30.0/24`) | `10.20.30.20` | Ubuntu 24.04 | MySQL `3306/TCP`, DB명 `skylogis_db` |
| **서버망** | `SKY-API01` | 서버망 (`10.20.30.0/24`) | `10.20.30.30` | Ubuntu Server 24.04 LTS | 고객 개인정보(`shipment_recipients`) 내부 조회 전담 API |
| **관제망** | `sky-wazuh` | 관제망 (`10.20.40.0/24`) | `10.20.40.10` | Ubuntu | Wazuh SIEM (AWS·온프레미스·pfSense/Suricata 통합 수집) |
| **외부** | `kali-attacker` | 외부 영역 | `<실습 시 기입>` | Kali Linux | 공격 수행 (Log4Shell, swaks 피싱, C2 리스너) |

## 3. 물리 장비 배치 (관제망 폐쇄망 구성)
- **노트북 A (온프레미스 운영):** `pfSense(FW/IDS)`, `SKY-PC01`, `SKY-DC01`, `SKY-DB01`, `SKY-API01` 구동 / 관제 NIC(`10.20.40.1`) 유선 물리 NIC 브리지
- **L2 유선 스위치 (폐쇄망):** 인터넷 업링크 없이 노트북 A ↔ 노트북 B 관제망(`10.20.40.0/24`) 직결
- **노트북 B (관제):** `sky-wazuh` VM (`VM NIC2: 10.20.40.10`) 구동 / 유선 물리 NIC 브리지
# 하늘로지스 계정 및 자격증명 대장 (SSOT)

> **보안 원칙:** 이 레포는 반드시 **Private**을 유지한다. 랩 실습 전용 계정만 기록하며, 실제 AWS Access Key·팀원 개인 계정·개인 공인 IP는 절대 기록하지 않는다.

## 1. AD 및 내부 메일 계정 (`skylogis.local` / `skylogis.co`)

| 구분 | 아이디 / 이메일 | 소속 / 권한 | 비밀번호 (실습용) | 시나리오 용도 |
| :--- | :--- | :--- | :--- | :--- |
| **도메인 관리자** | `Administrator` | Domain Admins | `<입력>` | AD 초기 구축 및 관리 |
| **물류운영팀** | `lee.jh` (`lee.jh@skylogis.co`) | Domain Users | `<입력>` | 2단계 피싱 발신자 사칭 대상 |
| **경영지원팀** | `<입력>` (`<입력>@skylogis.co`) | Domain Users | `<입력>` | 2단계 결산 피싱 수신 표적 (`SKY-PC01` 로그인) |
| **퇴사자 계정** | `kim.jh2` | SPN 등록 (미삭제) | `<입력>` | 3단계 Kerberoasting 크랙 대상 |
| **백업 서비스** | `svc_backup` | SPN 등록 + Domain Admins | `<입력>` | 3단계 Kerberoasting → DC 장악 대상 |

## 2. 데이터베이스 계정 (`SKY-DB01` · `skylogis_db`)

| DB 아이디 | 허용 접근 테이블 | 차단 테이블 | 비밀번호 (실습용) | 사용처 / 비고 |
| :--- | :--- | :--- | :--- | :--- |
| `root` | 전체 | 없음 | `<입력>` | DB 초기 구축 및 관리 |
| `webapp_user` | `employees`, `shipments` 등 | `shipment_recipients` 차단 | `<입력>` | 웹 EC2 `application.properties` 평문 저장 (①-2 조회 표적) |
| `customer_api` | `shipment_recipients` 포함 조회 | - | `<입력>` | `SKY-API01` 내부 API 전용 |

## 3. 인프라 · 보안 솔루션 관리 계정

| 자산 | 접속 방식 / URL | 아이디 | 비밀번호 (실습용) | 비고 |
| :--- | :--- | :--- | :--- | :--- |
| `sky-pfsense` | Web UI (`https://10.20.40.1`) | `admin` | `<입력>` | FW/IDS·WireGuard 관리 |
| `sky-wazuh` | Dashboard (`https://10.20.40.10`) | `admin` | `<입력>` | SIEM 통합 관제 |
| `skylogis-web-ec2` | SSH (Gateway 경유) | `ubuntu` | 키 파일(`.pem`) | 키 파일은 팀원 로컬 별도 보관 |
| `SKY-DB01` / `SKY-API01` | SSH | `<입력>` | `<입력>` | Ubuntu 24.04 관리자 |
| `kali-attacker` | 로컬 / SSH | `kali` | `<입력>` | 공격자 머신 |
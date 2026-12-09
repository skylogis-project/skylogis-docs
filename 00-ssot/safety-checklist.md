# 실습 안전 점검표 (SSOT)

> 원칙: `project-plan.md` §2.4 + 클라우드 세부계획서 V1.2 §7.2(비용 가드레일). 매 실습 세션 시작·종료 때 이 표로 점검하고, 공격 수행일에는 점검 결과를 `03-dfir/master-timeline-ioc.md`의 세션 기록에 남긴다.

## 1. 불변 원칙

| # | 원칙 | 위반 시 위험 |
| --- | --- | --- |
| S-01 | ALB SG 인바운드는 팀 작업실·Kali·거래처 핫스팟 공인 IP `/32`만 허용. **`0.0.0.0/0` 금지** (테라폼 변수 Validation으로 강제) | 외부 자동 스캐너가 취약 Log4j 포털을 실제로 공격 |
| S-02 | 웹 EC2는 Private Subnet, 공인 IP 없음, SSH 22 없음 (SSM 전용) | 공격 표면 확대 |
| S-03 | AWS↔온프레미스는 WireGuard `UDP 51820` 터널로만 연결 | 내부망 직접 노출 |
| S-04 | `SKY-FW01` WAN에 GUI·SSH·서비스 포트포워딩 금지 | 온프레미스 직접 노출 |
| S-05 | 관제망(`10.20.40.0/24`)은 인터넷 업링크 없는 물리 L2 스위치. 노트북 호스트의 유선↔Wi-Fi 공유·브리지 금지 | 증거 로그 서버 노출 |
| S-06 | 공개 레드팀·보안 점검 도구(Mimikatz, Rubeus, Impacket, SharpHound, Atomic Red Team 등)는 **프로젝트 랩 자산 대상으로만** 사용한다. 야생 악성코드 샘플, 실제로 암호화하는 랜섬웨어, 자가 전파 코드는 사용·작성하지 않는다. 직접 만드는 페이로드·모사 파일은 표식 생성·랩 내부 리버스셸처럼 무해한 동작만 한다(EICAR·테스트 페이로드 포함) | 실제 감염·확산 |
| S-07 | 모사 악성 파일(`.zip`, 랜섬웨어 모사 스크립트, `.SKYLOCK`)의 **랩 외부 반출·업로드·메일 발송 금지**. Git에도 올리지 않는다(`.gitignore`의 `*.zip`) | 외부 유포 |
| S-08 | 랜섬웨어 모사 대상은 실습용 더미 파일로 한정한다. XOR 등 단순 가역 암호화는 허용하되, 복호화 키를 `05-restore-extensions.ps1`에 포함하여 즉시 원복 가능하게 한다 | 복구 불능 |
| S-09 | 개인정보는 합성 데이터만 사용 (실존 개인정보 금지) | 실제 개인정보 유출 |
| S-10 | AWS 자격증명·개인키·팀원 개인 공인 IP·개인 이메일은 레포·문서·캡처에 남기지 않는다. 캡처 시 마스킹 | 계정 탈취 |
| S-11 | 공격 대상은 이 프로젝트 자산(`hosts-and-network.md` §2)으로 한정. 교육장 다른 장비·AWS 서비스 자체 공격 금지 | 무단 공격 |

## 2. 세션 시작 점검

담당 코드의 사람은 `wbs-schedule.md` §1. 항목별 담당이 점검하고, **최종 확인은 R-PM(팀장)**이 한다.

```mermaid
sequenceDiagram
  autonumber
  participant T as 팀원
  participant TF as Terraform · CI
  participant GW as 게이트웨이 EC2
  participant WEB as 웹 EC2
  participant FW as SKY-FW01
  participant WZ as SKY-SIEM01
  T->>T: 교육장 공인 IP 확인
  T->>TF: IP가 바뀐 날만 allowed_cidrs 갱신 · TFVARS 동기화
  T->>GW: 상태 확인 · 상시 가동 D-42
  GW-->>T: 상태 OK · SSM Online
  FW->>GW: WireGuard 핸드셰이크 · Keepalive 25
  GW-->>FW: 핸드셰이크 성공 · 180초 이내
  T->>WEB: 상태 확인
  WEB->>WZ: 에이전트 재연결
  T->>WZ: 에이전트 Active · 시각 오프셋 확인
  Note over T,WZ: 중지하지 않음 - 재기동이 필요할 때만 게이트웨이 다음 웹 순서
```

| # | 항목 | 확인 방법 | 담당 | 결과 |
| --- | --- | --- | --- | --- |
| 1 | 오늘 교육장 공인 IP가 `allowed_cidrs`·`c2_ssh_allowed_cidrs`와 같은지 확인, 다르면 갱신 | `checkip.amazonaws.com` → `terraform.tfvars` + CI Secret `TFVARS` 갱신 → `gh workflow run terraform -f apply=true` (main 병합·push만으로는 apply되지 않음) | R-AWS | ☐ |
| 2 | ALB SG에 `0.0.0.0/0` 없음 | `aws ec2 describe-security-groups --group-ids <alb-sg>` | R-AWS | ☐ |
| 3 | `gw`·`web` `running` · SSM Online · WireGuard 핸드셰이크 `< 180초` (상시 가동 D-42. 재기동할 때만 `gw` → `web` 순서) | `wg show`, SSM 콘솔 | R-AWS (WireGuard 핸드셰이크 R-NET) | ☐ |
| 3-1 | C2 EC2 상시 가동 확인 (D-43): `skylogis-c2-ec2` `running`. 최초 1회 `TFVARS`에 `enable_c2 = true` + `c2_ssh_allowed_cidrs = ["<Kali 공인 IP>/32"]`(`/32`만 허용) + `c2_ssh_public_key = "<Kali 공개키 한 줄>"`(개인키 금지) | EC2 콘솔 `running`, `terraform output c2_public_ip` | R-AWS | ☐ |
| 4 | 관제망 스위치 업링크 미연결, A·B·C 호스트 유선에 기본 게이트웨이 없음 | 육안 + `route print -4` | R-NET | ☐ |
| 5 | 전 자산 시각 오프셋 `< 1s` (UTC) | `hosts-and-network.md` §7 | R-SIEM | ☐ |
| 6 | Wazuh 에이전트 전부 `Active` | `/var/ossec/bin/agent_control -l` | R-SIEM | ☐ |
| 7 | 공격 수행일: 룰 상태(OFF/ON) 확인 및 기록 | `05-remediation/verification-off-vs-on.md` §2 | R-ATK | ☐ |
| 8 | `termination_protection = true` (web, 12/07부터 상시 적용 D-42) 유지 확인 + 공격 수행일: VM 스냅샷·DB 백업 확보 | `aws ec2 describe-instance-attribute --attribute disableApiTermination`, VMware 스냅샷 목록 | R-AWS (VM 스냅샷·DB 백업은 노트북 A 운영자) | ☐ |

## 3. 세션 종료 점검

| # | 항목 | 확인 방법 | 담당 | 결과 |
| --- | --- | --- | --- | --- |
| 1 | `web`·`gw`는 12/28 해체까지 **상시 가동** — 중지·destroy하지 않고 변경은 `apply`로만 반영 (D-42) | EC2 콘솔 `running` | R-AWS | ☐ |
| 2 | 리버스셸·리스너·C2 세션 종료 + **C2 EC2 SSH 터널 해제** | Kali 프로세스 확인, `ssh` 세션 종료 | R-ATK | ☐ |
| 2-1 | C2 EC2는 중지하지 않음 (상시 가동 D-43) — 2번 터널 해제만 확인 | Kali `ssh` 세션 0개 | R-ATK | ☐ |
| 3 | 모사 악성 파일이 랩 밖(개인 PC 다운로드 폴더, 메신저, 클라우드 드라이브)에 없음 | 파일 검색 | R-ATK | ☐ |
| 4 | 비용 확인 (Budgets 8~24시간 지연 → Billing 콘솔 병행) | `$30` / `$60` / `$100` 경보 | R-AWS | ☐ |
| 5 | 당일 증거·캡처를 증거 보관소로 이동하고 해시 기록 | `03-dfir/triage-and-wazuh-logs.md` §4 | R-DFIR | ☐ |

## 4. 비용 가드레일 ($150 크레딧)

1. Managed NAT Gateway·VPC Interface Endpoint 생성 금지 (게이트웨이 EC2로 대체)
2. 두 EC2 모두 `cpu_credits = "standard"`, Maven 빌드는 로컬 PC에서 수행
3. AWS Budgets `$30` / `$60` / `$100` 경보 (`include_credit = false`). 상시 가동(D-42·D-43)이면 `$30` 경보는 12월 중순에 정상적으로 울린다
4. CloudWatch Logs 대량 적재 금지 — 로그는 S3 직접 적재
5. 예상 비용: 상시 가동(D-42·D-43) 12/07~12/27 21일 약 `$53~58` (VAT 별도). 웹·GW·C2 EC2 약 `$26.2`, ALB 약 `$11.3`(+LCU `$0~4`), 공인 IPv4 4개 약 `$10.1`, EBS 54GB 약 `$3.5`, 호스팅 존 `$0.5`, 로그·스냅샷 약 `$2`

## 5. 프로젝트 종료 해체 (2026-12-28)

| 순서 | 작업 | 결과 |
| --- | --- | --- |
| 1 | 최종 증적·보고서용 로그 로컬 백업 완료 확인 | ☐ |
| 2 | `termination_protection = false` 적용 | ☐ |
| 3 | 로그 생산자(CloudTrail·Flow Logs·Resolver Query Log·ALB 로그) 먼저 제거 → 10분 대기 | ☐ |
| 4 | S3 증거 버킷 비우기 후 `list-object-versions` 빈 상태 확인 | ☐ |
| 5 | `terraform destroy` | ☐ |
| 6 | 도메인 등록처 네임서버를 기본값으로 원복 (dangling delegation 방지) | ☐ |
| 6-1 | C2 EC2 제거: `enable_c2 = false`로 `terraform apply` (`skylogis-c2-ec2`·EIP·`skylogis-c2-sg`·키 페어 함께 삭제, D-43) → 인스턴스·EIP·SG 0개 확인 | ☐ |
| 7 | 스냅샷·임시 볼륨·인스턴스·SSM WireGuard 키 0개 확인 | ☐ |
| 8 | 원격 State 버킷 비운 뒤 bootstrap `terraform destroy` (State 버킷·OIDC Role·Route 53 호스팅 존 — 반드시 6번 NS 원복 후) | ☐ |
| 9 | 온프레미스: 모사 악성 파일 삭제, VM 스냅샷·메모리 덤프는 팀 합의된 보관소로 이동 후 노트북에서 삭제 | ☐ |

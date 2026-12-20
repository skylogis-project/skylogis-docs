# 프로젝트 계획 개요 — 하늘로지스 하이브리드 침해사고 원인 분석 및 대응방안 도출

> **살아 있는 계획 문서.** 프로젝트의 목적·원칙·범위·절차만 담는다. IP·계정·일정·공격 절차 같은 **값과 세부는 §7의 소유 문서 한 곳에만** 있고, 이 문서는 링크로 가리킨다. 계획이 바뀌면 해당 소유 문서를 고치고, 원칙·범위가 바뀌면 이 문서를 고친 뒤 §8에 기록한다.
> 출발점: 프로젝트 계획서 v2.0 원문(2026-12-04 합의, 커밋 `d4d1f55`). 최종 수정 2026-12-15.

![하늘로지스 인프라 구성도](../assets/infra/architecture.png)

같은 구조를 역할 중심으로 단순화한 그림이다. 주소·포트 같은 값은 [`hosts-and-network.md`](hosts-and-network.md)에 있다.

```mermaid
flowchart TB
  subgraph EXT["외부"]
    USER["거래처 · 고객"]
    KALI["공격자 Kali"]
  end
  subgraph AWS["AWS 대외 DMZ"]
    ALB["ALB · HTTPS"]
    WEB["배송 포털 웹 EC2<br/>Java/Spring + Log4j"]
    GW["게이트웨이 EC2<br/>WireGuard · NAT"]
    ALB --> WEB
    WEB --> GW
  end
  subgraph ONP["온프레미스"]
    FW["pfSense + Suricata<br/>FW · IDS · VPN 종단"]
    subgraph WORK["업무망"]
      PC["업무 PC"]
    end
    subgraph SRV["서버망"]
      DC["DC · AD · 메일"]
      DB[("배송 · 거래처 DB")]
      API["고객조회 · 인증 API"]
      FS["파일 서버 · Samba"]
    end
    subgraph SOC["관제망 · 물리 폐쇄"]
      SIEM["Wazuh SIEM"]
      AI["AI 서버 · 로컬 LLM"]
    end
  end
  USER --> ALB
  KALI --> ALB
  GW <==>|WireGuard| FW
  FW --- PC
  FW --- DC
  FW --- DB
  FW --- API
  FW --- FS
  WEB -.->|웹 로그| SIEM
  GW -.->|NAT · 포워딩 로그| SIEM
  FW -.->|FW · IDS 로그| SIEM
  PC -.->|에이전트| SIEM
  DC -.->|에이전트| SIEM
  DB -.->|에이전트| SIEM
  API -.->|에이전트| SIEM
  FS -.->|에이전트| SIEM
  SIEM -->|원본 로그| AI
```

## 1. 목적과 범위

- **프로젝트명:** 하늘로지스 하이브리드 환경 침해사고 원인 분석 및 대응방안 도출
- **기간·팀:** 2026-12-02 ~ 2026-12-28 (4주), 3명 — 일정·역할은 [`wbs-schedule.md`](wbs-schedule.md)
- **목적:** 통합 로그·메모리·디스크 증거로 배송 포털과 업무망에서 발생한 모의 사고의 원인과 피해 범위를 조사한다. 탐지·접근통제·보안 패치의 효과를 검증하고, 신뢰할 수 있는 배송 양식을 복원한 뒤 정상 배송 조회가 되는지 확인한다. 결과를 ISMS 기반 지침·매뉴얼에 반영한다.
- **범위:** 가상 물류회사 하늘로지스의 AWS 대외 웹(DMZ)과 온프레미스(업무망·서버망·관제망). 거래처·모기업 측 2차 피해는 로그·해시로 범위만 산정하고 실제 외부 시스템은 만들지 않는다.

## 2. 기본 원칙

### 2.1 보안 솔루션 3종 제한 · 최소 구성

`pfSense`(FW), `Suricata`(IDS, pfSense 내장), `Wazuh`(SIEM) 3종만 쓴다. WAF·ELK·EDR 등 중복 솔루션은 도입하지 않는다. 구축 지연을 막기 위해 구성은 최소로 유지한다.

| 역할 | 솔루션 | 담당 |
| --- | --- | --- |
| 방화벽 | pfSense | AWS↔온프레미스 WireGuard 경계 통제, 내부 망분리 |
| IDS | Suricata | 클라우드→내부 DB 조회, 피싱 C2, 내부 이동(LDAP·Kerberos·SMB), 유출 패킷 탐지 |
| SIEM | Wazuh | AWS 웹·온프레미스 에이전트·FW/IDS 로그 통합 수집·상관분석·ATT&CK 매핑 |
| (기본 기능) | AWS IGW·ALB·Security Group | 서브넷 격리, HTTPS 허용 IP 제한 — 솔루션 수에 포함하지 않음 |

**산정 기준:** Sysmon·auditd·Wazuh Agent는 수집 **에이전트**, Volatility 3·EZ Tools는 사후 **분석 도구**, 로컬 LLM은 **분석 보조 모듈**이므로 3종에 포함하지 않는다.

```mermaid
flowchart LR
  subgraph AGT["수집 에이전트 · 솔루션 수 제외"]
    SYS["Sysmon"]
    AUD["auditd"]
    WA["Wazuh Agent"]
  end
  subgraph SOL["보안 솔루션 3종"]
    PF["pfSense<br/>경계 · 망분리"]
    SU["Suricata<br/>네트워크 탐지"]
    WZ["Wazuh<br/>통합 수집 · 상관분석"]
  end
  subgraph TOOL["분석 도구 · 모듈 · 솔루션 수 제외"]
    VOL["Volatility 3"]
    EZ["EZ Tools"]
    LLM["로컬 LLM"]
  end
  SYS --> WA
  AUD --> WA
  WA --> WZ
  PF -->|filterlog| WZ
  SU -->|EVE| WZ
  WZ --> LLM
  VOL --> LLM
  EZ --> LLM
```

### 2.2 룰 OFF → 분석 → 룰 ON 재검증

- 공격은 **룰 OFF** 상태에서 수행하고, 분석 후 탐지/차단 룰·시큐어코딩을 적용해 **같은 공격을 다시 수행(룰 ON)**해 검증한다.
- **OFF 범위:** OFF는 팀이 새로 작성할 탐지·차단 룰을 적용하기 전 상태다. 기본 방화벽·망분리, Wazuh 기본 수집·룰, Suricata 로깅은 실습 내내 유지한다.
- ON 이후에도 **경보 발생과 실제 접근 거부를 각각 판정**하고, 정상 업무가 유지되는지 함께 확인한다 — [`verification-off-vs-on.md`](../05-remediation/verification-off-vs-on.md)
- 기준선 구축 문서(`01-infra/`)와 룰·패치 문서(`05-remediation/`)를 섞지 않는다.

### 2.3 하이브리드 아키텍처

- 대외 배송 포털은 AWS Private Subnet(DMZ)에 두고 ALB 뒤에서만 공개한다. 핵심 업무·계정·데이터는 온프레미스에 둔다.
- AWS↔온프레미스는 게이트웨이 EC2와 pfSense 간 **WireGuard VPN + 아웃바운드 NAT**로 연결한다. 근거: 관리형 VPN 과금 절감, 교육장 NAT(유동 공인 IP) 대응, 경계(pfSense·Suricata)의 터널 트래픽 가시성 확보.
- 관제망은 인터넷 업링크 없는 물리 L2 폐쇄망으로 분리한다.
- 세부 값(대역·호스트·포트·허용 통신·물리 배치)은 [`hosts-and-network.md`](hosts-and-network.md).

### 2.4 안전 원칙

외부 노출 최소화(ALB 허용 IP 화이트리스트, 웹 EC2 공인 IP 없음, pfSense WAN 비노출), 모사 악성 행위의 랩 외부 유포 금지, 야생 악성코드·실제 파괴적 암호화·실존 개인정보 사용 금지(랜섬웨어 모사는 실습용 더미 파일 한정 XOR 가역 암호화 허용 + 복호화 스크립트 포함, D-56), 클라우드 EC2는 12/28 해체까지 상시 가동(D-42·D-43, 비용은 크레딧 `$150` 안에서 관리). 점검 항목은 [`safety-checklist.md`](safety-checklist.md).

## 3. 시나리오

가상 물류회사 **하늘로지스(Sky Logis)**는 모기업 **하늘그룹(Sky Group)**에 결산을 정기 제출한다. 거래처·고객이 쓰는 Java/Spring 배송 포털은 AWS에서 공개 운영하고, 사내 계정·데이터는 온프레미스에서 운영한다. 회사·조직·의도적 취약점은 [`company-profile.md`](company-profile.md).

공격자는 정상 업무 연결과 신뢰 관계를 악용해 5단계로 침투한다. 실제 악성코드 대신 에뮬레이션과 무해한 모사 파일로 재현한다.

| 단계 | 요지 | 상세 |
| --- | --- | --- |
| 1 | 웹 포털 Log4j 미패치 취약점으로 침투 → 설정파일 평문 DB 계정 → VPN 너머 DB에서 직원 정보 수집 (고객 개인정보는 별도 계정으로 분리되어 접근 불가 → 추가 침투 동기) | [`stage1`](../02-attack/stage1-log4shell-db.md) |
| 2 | 내부 직원을 사칭한 결산 피싱, 취약 압축 프로그램(WinRAR)으로 업무 PC 감염 | [`stage2`](../02-attack/stage2-phishing-winrar.md) |
| 3 | AD 정찰·Kerberoasting·자격증명 덤프·Pass-the-Hash로 도메인 장악 (CVE가 아닌 설정·권한 미흡) | [`stage3`](../02-attack/stage3-ad-lateral.md) |
| 4 | 포털 다운로드 파일 교체로 거래처 2차 감염(워터링홀), 별도 파일 서버(`SKY-FS01`)의 모기업 제출 결산 파일 오염(공급망) | [`stage4`](../02-attack/stage4-wateringhole-supply.md) |
| 5 | 고객 개인정보 유출, 랜섬웨어 모사(더미 파일 한정 XOR 가역 암호화, D-56) — 포렌식 증거 보존을 위해 로그 삭제·타임스톰핑은 생략 | [`stage5`](../02-attack/stage5-exfil-skylock.md) |

**용어:** 포털 파일 변조를 통한 2차 확산은 엄밀히 워터링홀이며, 거래처로 파급된다는 점에서 "워터링홀을 통한 공급망 확산"으로 표기한다. 전체 흐름·ATT&CK·미정 사항은 [`killchain-overview.md`](../02-attack/killchain-overview.md).

## 4. 수행 절차 (6단계)

```mermaid
flowchart LR
  P1["1 기획"] --> P2["2 피해 환경 구축<br/>룰 OFF · 로그 연동 사전 테스트"]
  P2 --> BASE[("기준선 스냅샷")]
  BASE --> P3["3 공격 수행<br/>룰 OFF"]
  P3 --> P4["4 사고 대응 · 분석<br/>AI 보조"]
  P4 --> RULE["룰 · 패치 작성"]
  RULE --> RESTORE["원복<br/>증거 보존 후"]
  RESTORE --> P5["5 재발방지 검증<br/>룰 ON · 동일 공격 재수행"]
  P5 -->|"미탐 · 과차단"| RULE
  P5 --> P6["6 ISMS 지침 · 매뉴얼<br/>산출물"]
```

| 단계 | 내용 | 주 문서 |
| --- | --- | --- |
| 1. 기획 | 가상기업, 자산 식별 대장, 인프라 구성도, WBS | `00-ssot/` |
| 2. 피해 환경 구축 | AWS·온프레미스 인프라와 솔루션 구축. 기본 룰만 적용, 팀 탐지/차단 룰 OFF. **로그 연동 사전 테스트 필수** | `01-infra/` |
| 3. 공격 수행 | 5단계 킬체인 수행, 단계별 로그 발생 확인 | `02-attack/` |
| 4. 사고 대응·분석 | 초동대응 증거 수집, 로그·메모리·디스크·무결성·이상징후 분석 → 침입 경로·타임라인·근본 원인 → 분석 보고서 (AI 모듈 연계) | `03-dfir/`, `04-ai/` |
| 5. 재발방지 검증 | 룰·시큐어코딩 적용 → 동일 공격 재수행 → 경보·차단 확인, 오탐/미탐 점검, 조치 전/후 화면 대조 | `05-remediation/` |
| 6. ISMS 지침·매뉴얼 | 조직도·R&R·비상연락망·등급 기준·사고대응 프로세스 지침, 유형별 대응 매뉴얼 | `06-compliance/` |

## 5. 분석 범위

### 5.1 포렌식

| 영역 | 도구·방법 | 상세 |
| --- | --- | --- |
| 로그 | Wazuh 상관분석, AD 인증 로그(Kerberoasting·LDAP 질의 포함), ATT&CK 매핑 | [`triage-and-wazuh-logs.md`](../03-dfir/triage-and-wazuh-logs.md) |
| 메모리 | Volatility 3 — 악성 프로세스·인젝션·C2·LSASS 덤프 흔적 | [`memory-vol3-and-disk-eztools.md`](../03-dfir/memory-vol3-and-disk-eztools.md) |
| 디스크·엔드포인트 | EZ Tools — `$MFT`·Prefetch·Amcache·MOTW | 동일 |
| 악성 파일 | 피싱 압축 정적 분석 + 실행 체인 동적 분석 | 동일 |
| 파일 무결성 | 원본 vs 변조 해시·변경 시각, 다운로드 건수 기반 피해 범위 | [`integrity-wateringhole.md`](../03-dfir/integrity-wateringhole.md) |
| 이상징후 | 공격 전 기준선 대비 신규 프로세스·계정·지속성 비교 | [`ai-anomaly-timeline-module.md`](../04-ai/ai-anomaly-timeline-module.md) |

### 5.2 AI 활용 모듈

문서 작성 보조가 아니라 **관제·분석 파이프라인에 직접 결합**한다(D-57). 사람이 실행하지 않고 상시 자동으로 Wazuh `archives.json` 원본 로그(게이트웨이 커널 로그 포함)를 Vector로 AI 서버(`SKY-AI01` · 로컬 `oMLX`)에 전송·보관한다. Wazuh 룰 판정(위험도·설명)에 의존하지 않고, 원본을 거르지 않은 채 도착 1분 창 단위로 정규화·분할·패킹해 로컬 모델(Qwen4)이 직접 읽으며, 사람에게는 사건 카드와 한국어 번역·요약을 올린다. 경보 삭제·Wazuh 변경은 하지 않는다(D-53 원칙 유지). AI 출력은 사람이 원본 증거로 확인한 항목만 보고서에 반영한다. 상세는 [`ai-anomaly-timeline-module.md`](../04-ai/ai-anomaly-timeline-module.md)(설계 개요)와 [`ai-server-live-analysis.md`](../04-ai/ai-server-live-analysis.md)(현행 구조).

## 6. 법규·컴플라이언스와 산출물

- **개인정보보호법:** 유출 신고·통지 의무와 기한, 유출 규모 산정
- **ISMS-P 미흡 통제 진단:** 접근통제, 암호화, 로그·백업, 취약점·패치 관리
- **관리적 원인:** 패치 지연, 과도한 권한, 경계·망분리 관리 미흡 등 기술·관리 연계 분석
- 진단: [`pipa-ismsp-gap-diagnosis.md`](../06-compliance/pipa-ismsp-gap-diagnosis.md)

**최종 산출물 7종:** ① 발표자료(`pptx`) ② 시연 영상(룰 OFF 공격 성공 + 룰 ON 탐지·차단) ③ 자산 식별 대장(`xlsx`) ④ 인프라 구성도 ⑤ 침해사고 분석 결과 보고서 ⑥ 침해사고 예방 및 대응 지침(`docx`) ⑦ 유형별 대응 매뉴얼(`docx`) — 현황·검수 기준은 [`deliverables-checklist.md`](../06-compliance/deliverables-checklist.md).

## 7. 값의 소유 문서

각 값은 아래 문서 **한 곳에만** 정의한다. 다른 문서는 값을 다시 적지 않고 링크하거나, 적더라도 소유 문서와 다르면 소유 문서가 맞다.

| 값·내용 | 소유 문서 |
| --- | --- |
| 목적·원칙·범위·절차 | 이 문서 |
| 결정의 이유, 미정 사항(O-xx), 참조 문서 개정 목록 | [`decision-log.md`](decision-log.md) |
| 가상기업 조직·R&R·의도적 취약점 | [`company-profile.md`](company-profile.md) |
| 도메인·대역·호스트·IP·포트·허용 통신·라우팅·물리 배치·시각 기준 | [`hosts-and-network.md`](hosts-and-network.md) |
| 계정·권한·실습 비밀번호 | [`accounts-registry.md`](accounts-registry.md) |
| 안전 원칙 점검·비용·해체 | [`safety-checklist.md`](safety-checklist.md) |
| 팀 역할(R-xx)·담당자·마일스톤·일정 | [`wbs-schedule.md`](wbs-schedule.md) |
| 자산별 구성·설정 | `01-infra/` 각 문서 |
| 공격 단계별 절차·증거 | `02-attack/` |
| 증거 ID 형식·증거 해시 대장 | [`../03-dfir/triage-and-wazuh-logs.md`](../03-dfir/triage-and-wazuh-logs.md) §3 |
| 마스터 타임라인·IOC | [`../03-dfir/master-timeline-ioc.md`](../03-dfir/master-timeline-ioc.md) |
| 탐지 룰 ID·패치·검증 시험 ID | `05-remediation/` |
| 산출물 7종 현황 | [`../06-compliance/deliverables-checklist.md`](../06-compliance/deliverables-checklist.md) |
| 멘토·강사 피드백 원문 | `../07-feedback/feedback-0N-*.md` (수정 금지) |
| 피드백 반영 현황 | [`../07-feedback/feedback-tracker.md`](../07-feedback/feedback-tracker.md) |
| 코드 경로 ↔ 문서 대응 | 각 문서 머리말의 `**코드:**` |
| 문서 작성·Git·AI 작업 규칙 | [`../AGENTS.md`](../AGENTS.md) |

## 8. 변경 이력

```mermaid
timeline
  title 설계 이력
  2026-12-02 : 1차 멘토 피드백 : 프로젝트 착수
  2026-12-03 : 2차 강사 피드백 : 3차 멘토 피드백 - 공유기 관제망 직결
  2026-12-04 : 계획서 v2.0 합의 - WireGuard 확정
  2026-12-05 : docs SSOT 설계 : 계획서를 살아 있는 개요로 전환
  2026-12-07 : 클라우드 상시 가동(D-42·43) : AI 상시 트리아지 전환(D-53)
  2026-12-08 : 파일 서버 SKY-FS01 분리 신설(D-54)
  2026-12-09 : 5단계 XOR 가역 암호화 허용(D-56)
  2026-12-10 : 5단계 안티포렌식 생략 확정
  2026-12-14 : AI 노드 교체(로컬 oMLX) 및 원본 로그 기반 전환
  2026-12-17 : AI 서버 로컬 oMLX 대체 확정(D-57)
```

계획의 원칙·범위·절차가 바뀔 때 기록한다. 값 변경은 소유 문서와 Git 이력으로 추적하고, 이유가 중요한 결정은 `decision-log.md`에 남긴다.

| 날짜 | 변경 | 근거 |
| --- | --- | --- |
| 2026-12-04 | 프로젝트 계획서 v2.0 합의 (원문: 커밋 `d4d1f55`) | — |
| 2026-12-05 | 계획서 원문 사본을 이 개요 문서로 전환. 원문의 값(IP·계정·킬체인 세부)은 `00-ssot/`·`02-attack/`로 이관 | `decision-log.md` D-26 |
| 2026-12-05 | 분석 보조용 AI 서버를 관제망에 두고 로컬 LLM 사용 (원문 구성도 반영) | D-14 |
| 2026-12-05 | 팀 역할을 기능 단위 코드 12개 + 정·부 담당으로 재편 | D-30 |
| 2026-12-05 | AI 노드를 노트북 C 직접 설치 Ubuntu로 확정, AI 입력은 Wazuh `alerts.json` 단일 | D-31 |
| 2026-12-07 | 클라우드(웹·GW·ALB) 및 C2 EC2를 12/28 해체까지 상시 가동으로 확정 | D-42, D-43 |
| 2026-12-07 | AI 노드를 사후 수동 실행에서 상시 자동 경보 트리아지 구조로 전환 | D-53 |
| 2026-12-08 | 파일 서버(`SKY-FS01`) 분리 신설 — 결산 공유 및 포털 다운로드 양식 이전 | D-54 |
| 2026-12-09 | 5단계 랜섬웨어 모사 안전 원칙(S-08) 완화 — 더미 파일 한정 XOR 가역 암호화 허용 | D-56 |
| 2026-12-10 | 5단계 안티포렌식(로그 삭제·타임스톰핑) 생략 확정 — 포렌식 증거 최대 보존 | [`stage5-exfil-skylock.md`](../02-attack/stage5-exfil-skylock.md) |
| 2026-12-12 | 게이트웨이 EC2 커널 NAT·포워딩 로그(`GW-FWD-*`)의 Wazuh SIEM 전송 추가 | `skylogis-cloud` (`ac87cbe`) |
| 2026-12-14 | AI 노드를 로컬 `oMLX` 서버로 교체하고 `archives.json` 원본 로그 기반으로 전환 (2026-12-17 D-57로 확정, 4단계 파이프라인안은 창 단위 구조로 대체) | `skylogis-ai`, D-57 |
| 2026-12-17 | AI 서버를 로컬 `oMLX` 서버로 대체 확정, `SKY-AI01` 호스트명·`10.20.40.20` 유지, 노트북 C는 AI 노드에서 제외 | D-57 |

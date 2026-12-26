# 최종 산출물 7종 진행 현황

> **담당:** 산출물별 정·부 (아래 표, 정본은 `wbs-schedule.md` §1.5) · **근거:** `../00-ssot/project-plan.md` §6 · **저장:** 원본 파일은 `deliverables/<번호>-*/`(통합 코드 레포 기준 경로, D-37. D-58로 통합 레포를 만들지 않아 이 경로를 둘 레포는 `<미정: 담당>`) 또는 팀 공유 드라이브, 이 레포에는 상태·링크·검수 기준만 둔다(대용량·바이너리는 `.gitignore`).
> 마감: 초안 12/23, 최종 제출 12/28, 발표 12/28(D-59, 사용자 확정 2026-12-20). 기준일 2026-12-20.

## 1. 현황표

| # | 산출물 | 형식 | 주 입력 문서 | 담당 | 마감 | 상태 | 위치 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 발표자료 | `pptx` | `project-plan.md`, 구성도, `master-timeline-ioc.md`, `verification-off-vs-on.md` | 최락영 / 전원 | 12/28 | ⏳ | `deliverables/01-presentation/` |
| 2 | 시연 영상 | `video` (`mp4`) | `verification-off-vs-on.md` §6 | 심수용 / 최락영 | 12/28 | ⏳ | 레포 밖 (링크 `<URL>`) |
| 3 | 자산 식별 대장 | `xlsx` | `00-ssot/hosts-and-network.md`, 자산 대장 초안 | 구건호 / 심수용 | 12/11 (초안) / 12/28 | 🔄 (초안 작성 완료 12/07, 최종본은 룰 ON 후 확정) | `deliverables/03-asset-inventory/skylogis-asset-inventory.xlsx` |
| 4 | 인프라 구성도 | `png`/`drawio` (발표자료 반영) | `assets/infra/architecture.png` | 심수용 / 구건호 | 12/04 / 12/28 개정 | ⏳ 개정 필요(PNG 12/05 기준, v2.0 합의본) | `deliverables/04-architecture-diagrams/` |
| 5 | 침해사고 분석 결과 보고서 | `docx` | `03-dfir/` 전체, `04-ai/`, `pipa-ismsp-gap-diagnosis.md` | 심수용 / 전원 | 12/21 (초안) / 12/28 | ⏳ | `deliverables/05-analysis-report/` |
| 6 | 침해사고 예방 및 대응 지침 | `docx` | `company-profile.md` §3, `pipa-ismsp-gap-diagnosis.md` §2.2·§4, 정책 자료 [`skylogis-security-policy`](https://github.com/skylogis-project/skylogis-security-policy) | 심수용 / 전원 | 12/23 (초안) / 최종 확인 필요 | [v1.1 보강](../05-remediation/remediation-implementation-log.md#14-지침매뉴얼-v11-보강) · 최종 검수 미확인 | `deliverables/06-isms-policy/` |
| 7 | 침해사고 유형별 대응 매뉴얼 | `docx` | `02-attack/`, `03-dfir/`, `05-remediation/`, 분석 가이드(매뉴얼 아님) [`skylogis-forensic` `docs/05-manual-analysis-guide.md`](https://github.com/skylogis-project/skylogis-forensic/blob/main/docs/05-manual-analysis-guide.md)(비공개 레포) | 심수용 / 전원 | 12/28 | [v1.1 보강](../05-remediation/remediation-implementation-log.md#14-지침매뉴얼-v11-보강) · 최종 검수 미확인 | `deliverables/07-incident-manuals/` |

## 2. 산출물별 필수 구성과 검수 기준

### 1. 발표자료

- [ ] 프로젝트 기획: 가상기업, 시나리오, 보안 솔루션 3종 원칙, **인프라 구성도**
- [ ] 공격 흐름 (5단계 킬체인 다이어그램)
- [ ] 분석 결과: 침입 경로, UTC 타임라인, 근본 원인, IOC, AI 결과(AI 서버 `SKY-AI01` 로컬 `oMLX`의 창 단위 티켓과 검증 기록, `04-ai/ai-server-live-analysis.md` §7, D-57)
- [ ] 재발방지 검증: OFF/ON 대조표, 정상 업무 회귀
- [ ] 컴플라이언스: 통지·신고 판단, ISMS-P 미흡 통제
- [ ] 공인 IP·비밀번호 마스킹 확인

### 2. 시연 영상

- [ ] 룰 OFF 공격 성공 화면 + 룰 ON 탐지·차단 화면 쌍 (최소 V1-01, V2-02, V3-02, V4-01, V5-03)
- [ ] 화면에 UTC 시각·자산명 노출, 민감값 마스킹
- [ ] 복구 후 정상 배송 조회·승인 원본 다운로드 해시 일치 장면

### 3. 자산 식별 대장 (`xlsx`)

- [x] 서버·단말·클라우드·보안 장비 전 자산 (`hosts-and-network.md` §2 — `SKY-API01`, `SKY-AI01`, 게이트웨이 EC2, ALB 포함)
- [x] 열: 자산 코드, 자산명, 호스트명, IP, OS·버전, 위치, 관리 부서, 역할, C/I/A, 중요도(상/중/하), 등급 근거
- [ ] 등급 기준은 지침(산출물 6)의 자산 등급 기준과 일치 (산출물 3에 기준 시트 선반영, 산출물 6 작성 시 상호 대조)
- [x] 개인정보 보유 자산(`SKY-DB01`, `SKY-API01`) 표시

| 자산 (초안 등급) | 중요도 | 핵심 속성 | 근거 |
| --- | --- | --- | --- |
| `SKY-DB01` | 상 | C | 개인정보 다량 보유 |
| `SKY-DC01` | 상 | I | 도메인 전체 통제 |
| `SKY-API01` | 상 | C | 개인정보 조회 전담 |
| `skylogis-web-ec2` | 중 | A | 외부 공개 진입점 |
| `SKY-PC01` | 중 | C | 직원 자격증명, 내부 이동 발판 |
| `SKY-FW01` | 중 | I | 경계·망분리 |
| `SKY-SIEM01` | 중 | I | 증거 로그 보관 |
| `skylogis-gw-ec2` | 중 | A | 하이브리드 연결 |
| `skylogis-alb` | 중 | A | 대외 서비스 앞단 |
| `SKY-AI01` | 하 | I | 분석 보조 (증거 사본만 보유) |

### 4. 인프라 구성도

- [ ] 망 구성(AWS Public/Private, 온프레미스 3개 망, 관제 폐쇄망), 보안 솔루션 배치, WireGuard·로그 수집 경로
- [ ] 노트북 A·B·C 물리 배치
- [ ] v2.0 대비 변경(있으면) 반영

### 5. 침해사고 분석 결과 보고서

- [ ] 개요·범위·분석 방법(로그·메모리·디스크·악성 파일·무결성·이상징후·AI)
- [ ] 침입 경로 (단계별), UTC 마스터 타임라인, ATT&CK 매핑
- [ ] 피해 범위: 유출 건수, 워터링홀 피해 다운로드 건수, 결산 파일 오염
- [ ] 근본 원인 (기술·설정·관리)
- [ ] 기술적 대응방안 + 재발방지 검증 결과
- [ ] 컴플라이언스 진단
- [ ] 부록: 증거 목록(해시), 쿼리, IOC

### 6. 침해사고 예방 및 대응 지침 (`docx`)

- [ ] 가상 기업 조직도, R&R (`company-profile.md` §3)
- [ ] 비상연락망 (가상 담당자 이름·직책·연락처 — 실존 정보 금지)
- [ ] 사고 등급 기준, 자산 등급 기준
- [ ] 사고대응 프로세스 (탐지·접수 → 분석 → 격리 → 근절 → 복구 → 사후 검토), 개인정보 유출 72시간 절차

### 7. 침해사고 유형별 대응 매뉴얼 (`docx`)

- [ ] 유형: ① 웹 취약점 침투(Log4Shell) ② 표적 피싱(압축파일 취약점) ③ AD 자격증명 공격(Kerberoasting·PtH) ④ 워터링홀·공급망 ⑤ 개인정보 유출·랜섬웨어
- [ ] 유형별: 탐지 징후 → 점검 로그 경로 → 초동 조치 → 분석 절차 → 차단 룰 → 시큐어코딩·하드닝 패치 가이드 → 복구 확인
- [ ] 로그 경로·룰 ID·명령은 이 레포 문서의 값과 일치

## 3. 레포 문서 ↔ 산출물 추적

```mermaid
flowchart LR
  subgraph DOC["docs"]
    P["company-profile"]
    H["hosts-and-network"]
    A["02-attack"]
    D["03-dfir"]
    I["04-ai"]
    R["05-remediation"]
    C["pipa-ismsp"]
  end
  subgraph OUT["산출물"]
    O1["1 발표자료"]
    O2["2 시연 영상"]
    O3["3 자산 식별 대장"]
    O4["4 인프라 구성도"]
    O5["5 분석 보고서"]
    O6["6 대응 지침"]
    O7["7 대응 매뉴얼"]
  end
  P --> O1
  P --> O6
  H --> O3
  H --> O4
  A --> O1
  A --> O5
  A --> O7
  D --> O5
  D --> O7
  I --> O1
  I --> O5
  R --> O1
  R --> O2
  R --> O5
  R --> O7
  C --> O5
  C --> O6
```

| 레포 문서 | 반영 산출물 |
| --- | --- |
| `00-ssot/company-profile.md` | 1, 6 |
| `00-ssot/hosts-and-network.md` | 3, 4 |
| `02-attack/*` | 1, 5, 7 |
| `03-dfir/*` | 5, 7 |
| `04-ai/*` | 1, 5 |
| `05-remediation/*` | 1, 2, 5, 7 |
| `06-compliance/pipa-ismsp-gap-diagnosis.md` | 5, 6 |

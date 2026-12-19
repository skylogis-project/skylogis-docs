# 피드백 반영 현황

> 멘토·강사 피드백 원문(`feedback-0N-*.md`)의 항목별 반영 상태를 추적한다. 기록·갱신은 R-DOC, 반영 여부 결정은 R-PM이 한다(`../00-ssot/wbs-schedule.md` §1.4). 원문은 고치지 않고, 반영 여부·위치는 이 표에서만 관리한다.
> 피드백 1~3차는 계획서 v2.0 합의(12/04) **이전**에 받은 것이라, 상당수는 v2.0과 현재 docs에 이미 반영되어 있다. 기준일 2026-12-05.
> 상태: ✅ 반영 · 🔄 일부 반영 · ⏳ 미반영(검토 필요) · ℹ️ 참고(조치 없음)

## 원문 목록

| 차수 | 피드백 주체 | 파일 | 수령일 (원문 작성일 기준) |
| --- | --- | --- | --- |
| 1차 | 멘토 | [`feedback-01-mentor.md`](feedback-01-mentor.md) | 2026-12-02 |
| 2차 | 강사 | [`feedback-02-instructor.md`](feedback-02-instructor.md) | 2026-12-03 |
| 3차 | 멘토 | [`feedback-03-mentor.md`](feedback-03-mentor.md) | 2026-12-03 |
| 4차 | 멘토 | [`feedback-04-mentor.md`](feedback-04-mentor.md) | 2026-12-15 (녹음 파일 날짜 기준) |
| 5차 | 강사 | [`feedback-05-instructor.md`](feedback-05-instructor.md) | 2026-12-15 (녹음 파일 날짜 기준) |
| 6차 | 멘토 | [`feedback-06-mentor.md`](feedback-06-mentor.md) | 2026-12-18 (녹음 파일 날짜 기준) |
| 6차 | 강사 | [`feedback-06-instructor.md`](feedback-06-instructor.md) — 6차 멘토 피드백의 발표 순서 질문에 이어지는 답 | 2026-12-19 (녹음 파일 날짜 기준) |

## 1차 — 멘토

| ID | 피드백 요지 | 상태 | 반영 위치 / 메모 |
| --- | --- | --- | --- |
| FB1-01 | 지침·매뉴얼은 ISMS(-P) 기반 | ✅ | `06-compliance/pipa-ismsp-gap-diagnosis.md`, 산출물 6·7 |
| FB1-02 | 온프레미스는 피싱으로 초기 침투하는 게 현실적 | ✅ | `02-attack/stage2-phishing-winrar.md` |
| FB1-03 | 기업은 업무 PC 하나로 인터넷·내부망 겸용 → 감염 PC가 내부 거점 | ✅ | `hosts-and-network.md` F-06·F-12 (업무망 인터넷 허용 + DC 접근) |
| FB1-04 | 표적은 **서버 관리자 PC**가 효과적 (서버접근제어 솔루션으로 서버 세션 유지) | ⏳ | 현재 표적은 경영지원팀(계획서 v2.0, D-04). 관리자 PC를 추가 경유지로 둘지 검토 — 서버접근제어 솔루션은 3종 제한상 도입하지 않고, 관리자 세션 잔존으로 모사 가능(`decision-log.md` O-04 후보 ③) |
| FB1-05 | 모기업 결산 파일에 악성 파일 포함 가능, 제출 전 탐지 시나리오도 가능 | ✅ | `stage4-wateringhole-supply.md` 4-②, O-05 |
| FB1-06 | BloodHound로 계정·세션이 붙은 PC 확인 → 이동 → Mimikatz → DC | ✅ | `stage3-ad-lateral.md` A3-01~A3-07 |
| FB1-07 | 레거시 NTLM 환경의 Pass-the-Hash | ✅ | `stage3-ad-lateral.md` A3-06, 룰 `100304`·`100305` |
| FB1-08 | OT 확장, 터널링 → 북한 계열 귀속 가능성 | ℹ️ | OT는 범위 외. 터널링은 5단계 유출 채널 후보(O-07). 귀속 추정은 보고서 서술 옵션 |
| FB1-09 | 취약 환경은 Windows Server 2012/2016, Windows 10 | ⏳ | 현재 DC는 Server 2022 + 기능 수준 2016(계획서 v2.0). 공격은 설정 미흡(Kerberoasting·RC4·NTLM)으로 재현하므로 유지 가능. 재현이 막히면 2016으로 낮추는 대안 검토 |
| FB1-10 | Log4j·워터링홀(공급망) 선택 좋음 | ✅ | `stage1`, `stage4` |
| FB1-11 | 보고서 흐름: ① 탐지·인지 → ② 초동 분석 → ③ 상세 분석(침투 경로) → ④ 결론 | 🔄 | 대응 절차는 `03-dfir/triage-and-wazuh-logs.md` §1에 있음. 산출물 5 목차(`deliverables-checklist.md` §2-5)를 이 순서로 바꿀지 검토 |
| FB1-12 | 횡적 이동 탐지 예: 같은 IP에서 로그인 실패 5회 이상 | ⏳ | 4625 반복 실패 룰이 카탈로그에 없음 → `05-remediation/suricata-wazuh-rules.md`에 추가 검토 |
| FB1-13 | 취약점 조치 이행 확인은 회사 몫, 프로젝트는 재발방지까지 | ✅ | `project-plan.md` §4 |
| FB1-14 | 재발방지 예: OS 업데이트, DCSync, AD CS 취약점 | 🔄 | AD 하드닝은 `secure-coding-and-hardening.md` §5. DCSync·AD CS 점검 항목은 없음 → 실제 분석 결과에 따라 추가 |
| FB1-15 | Kerberoasting 탐지: 4624 Type 3 실패 반복 후 성공, SMB로 4624 다량 | ℹ️ | 설계는 Kerberoasting = 4769 `0x17`(`100302`), PtH·원격 로그인 = 4624 Type 3 NTLM(`100305`). 멘토가 말한 패턴은 원격 로그인·PtH 지표에 해당 → 보고서에서 두 지표를 구분해 설명 |
| FB1-16 | 워터링홀은 실제로 찾기 어려움 (특정 IP·시간에만 드라이브 바이) | ℹ️ | 보고서 한계로 서술. 재현은 거래처 핫스팟 IP 분리(`stage4` §2) |
| FB1-17 | 유출 탐지: 압축 파일 생성 PC($MFT) + 같은 시간대 방화벽 외부 전송 기록 | ✅ | `stage5-exfil-skylock.md` A5-03·A5-04, `memory-vol3-and-disk-eztools.md` §3 |
| FB1-18 | AI는 선택. 한다면 분석 단계 이벤트 로그 요약(타임라인 요약기), SIEM에 붙이는 형태 | ✅ | `04-ai/ai-anomaly-timeline-module.md` |
| FB1-19 | 개인정보 유출 시 KISA 신고, 72시간 이내 | ✅ | `pipa-ismsp-gap-diagnosis.md` §2 |
| FB1-20 | 외주 개발사 VPN을 통한 공급망 침투 (회사 하나 추가) | ⏳ | 현재 공급망은 워터링홀·모기업 결산 파일. 외주사 추가 여부는 범위 결정 필요 |

## 2차 — 강사

| ID | 피드백 요지 | 상태 | 반영 위치 / 메모 |
| --- | --- | --- | --- |
| FB2-01 | 구성도에 로그 수집 경로(연결선)가 없음 | ✅ | `assets/infra/architecture.png`에 로그 수집 점선 반영(v2.0) |
| FB2-02 | DB 조회 기록도 Wazuh로 수집 | ✅ | `onprem-servers-dc-db-api.md` §2.1·§2.5 (`general_log` → Wazuh) |
| FB2-03 | AWS→온프레미스 VPN 구간 트래픽이 로그로 남아야 함 | ✅ | VPN은 Tailscale → WireGuard로 변경(D-02). `filterlog`, Suricata `DC` 인터페이스, GW·Web VPC Flow Logs |
| FB2-04 | Log4j 하나만이면 단순, 다른 웹 취약점은? (추가는 자유) | ℹ️ | 현재 추가 없음. 진행 중 필요하면 `stage1`에 추가하고 decision-log에 기록 |
| FB2-05 | 물류회사 업무 기준으로 자산 중요도 산정 | 🔄 | 초안 등급은 `deliverables-checklist.md` §2-3. 업무 영향(배송 조회 중단, 개인정보) 근거 보강 필요 |
| FB2-06 | 자산 식별 엑셀 양식을 계획 단계에서 미리 작성 | 🔄 | `wbs-schedule.md` 1.2, 열 정의는 `deliverables-checklist.md` §2-3 |
| FB2-07 | Atomic Red Team 검토, Windows라 도구가 매끄럽지 않을 수 있음 | ℹ️ | R-ATK 리서치 |
| FB2-08 | AD는 중앙집중 구조, AD를 직접 구축해 보면 구성도·시나리오가 바뀔 수 있음 | ℹ️ | 바뀌면 소유 문서 수정 + decision-log D 항목 |
| FB2-09 | AI를 억지로 끼운 느낌이 나지 않게 | 🔄 | 분석 파이프라인에 직접 결합하도록 설계(`04-ai` §2), 효과는 평가 지표(§4)로 제시 |
| FB2-10 | 계획서가 너무 매끄럽고 인간미 없음 (AI 작성 티) | ⏳ | 보고서·발표 작성 시 팀원이 직접 다듬기 |

## 3차 — 멘토

| ID | 피드백 요지 | 상태 | 반영 위치 / 메모 |
| --- | --- | --- | --- |
| FB3-01 | 공유기로 관제망 직결 + pfSense로 로그 일괄 수집 OK, IP 대역만 나눠도 논리 분리 OK | ✅ | `hosts-and-network.md` §6, D-15·D-16 |
| FB3-02 | 분석 시 IOC가 있으면 좋음 | ✅ | `03-dfir/master-timeline-ioc.md` §4 |
| FB3-03 | 꼭 악성코드가 아니어도 됨 (사회공학 사례), 링크 다운로드·공개 샘플 사용도 가능 | ℹ️ | 공개 악성코드 샘플은 안전 원칙(실제 악성코드 금지, `safety-checklist.md` S-06)상 사용하지 않음 |
| FB3-04 | 리버싱을 넣으면 보고서 품질이 올라감. 직접 만든 EXE/DLL 추천 (난독화 없음) | ⏳ | 현재 2단계 페이로드는 스크립트. 정해진 기능(표식 생성·리버스셸)만 하는 자체 제작 EXE로 바꾸고 `memory-vol3-and-disk-eztools.md` §4에 리버싱 분석 추가 검토 |
| FB3-05 | BloodHound 그래프용으로 PC VM 3대 정도, 추가 2대는 시각화용 → 보고서에 "추가 PC 이동 증적 없음" 서술 가능 | ⏳ | 현재 업무 PC는 `SKY-PC01` 1대. 노트북 A 자원(ONP-07) 확인 후 경량 VM 추가 검토 |
| FB3-06 | 보고서 양식 자율, MITRE ATT&CK 전술 단위 정리도 가능 | 🔄 | 타임라인에 ATT&CK 열 있음(`master-timeline-ioc.md` §3). 보고서 구성 방식 결정 필요 |
| FB3-07 | 발표 대본이 있으면 수월 | ⏳ | 산출물 1 체크리스트에 대본 항목 추가 검토 |

## 피드백 처리 흐름

```mermaid
flowchart LR
  FB["피드백 수령"] --> RAW["07-feedback 원문 추가<br/>수정 금지"]
  RAW --> TR["tracker에 항목 분해 · ID 부여"]
  TR --> J{"현재 설계와 비교"}
  J -->|이미 반영| OK["✅ 위치 기록"]
  J -->|일부| PT["🔄 남은 작업 기록"]
  J -->|"다름 · 없음"| RV["⏳ 검토 필요 표"]
  J -->|조치 불필요| INF["ℹ️ 참고"]
  RV --> DEC["팀 결정"]
  DEC --> DL["decision-log D 항목<br/>소유 문서 수정"]
  DL --> TR
```

## 검토 필요 항목 (⏳)

| ID | 결정할 내용 | 제안 담당 | 결정 시 갱신할 문서 |
| --- | --- | --- | --- |
| FB1-04 | 서버 관리자 PC 경유 여부 | R-ATK → R-PM 결정 | `decision-log.md`, `stage3`, `hosts-and-network.md` |
| FB1-09 | DC OS 버전 유지(2022) 또는 2016 | R-WIN | `hosts-and-network.md`, `onprem-servers-dc-db-api.md` |
| FB1-12 | 로그인 반복 실패 탐지 룰 추가 | R-SIEM | `suricata-wazuh-rules.md` |
| FB1-20 | 외주사 VPN 공급망 시나리오 추가 여부 | 팀 | `project-plan.md` §3, `02-attack/` |
| FB2-10 | 산출물 문체 다듬기 | 팀 | 산출물 1·5·6·7 |
| FB3-04 | 자체 제작 EXE 페이로드·리버싱 분석 | R-ATK, R-DFIR | `stage2`, `memory-vol3-and-disk-eztools.md` |
| FB3-05 | BloodHound용 추가 PC VM | R-WIN | `hosts-and-network.md`, `accounts-registry.md` |
| FB3-07 | 발표 대본 | 팀 | `deliverables-checklist.md` |

결정이 나면 이 표의 상태를 바꾸고, 값이나 시나리오가 바뀌는 결정은 `00-ssot/decision-log.md`에 D 항목으로 남긴다.

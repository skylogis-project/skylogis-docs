# skylogis-docs AI 작업 규칙

## 1. 기준 문서 (값의 소유 문서)
- 각 값은 **소유 문서 한 곳에만** 정의한다. 목록은 `00-ssot/project-plan.md` §7. 두 문서가 다르면 그 값의 소유 문서가 맞고, 다른 쪽을 고친다.
- 목적·원칙(보안 솔루션 3종 제한, 룰 OFF→ON 검증)·범위·절차는 `00-ssot/project-plan.md`를 따른다. 이 문서는 계획이 바뀌면 고치는 살아 있는 문서이며, 원칙이 바뀌면 §8 변경 이력에 남긴다.
- 모든 IP, 호스트명, 포트, 허용 통신, 물리 배치는 `00-ssot/hosts-and-network.md`를 따른다.
- 모든 AD, 메일, DB, OS, 서비스 계정 정보는 `00-ssot/accounts-registry.md`를 따른다.
- 결정의 이유와 미정 사항은 `00-ssot/decision-log.md`에 있다. 다른 문서에 값을 다시 적기보다 소유 문서를 링크한다.
- 파일명에 버전을 붙이지 않는다. 이력은 Git으로 관리하고, 계획서 v2.0 원문은 커밋 `d4d1f55`에서 찾는다(`git show d4d1f55:00-ssot/project-plan.md`).
- 폐기된 값(예: `sky_portal_app`, `skylogis.com`, Tailscale, `SkyLogis_Waybill_Template_2026.xlsx`, `SKY202612…` 운송장 형식)을 새로 쓰지 않는다. 발견하면 소유 문서의 현재 값으로 고친다.

## 2. 파트별 코드 ↔ 문서 매핑
- AWS Terraform·게이트웨이 EC2·배송 포털 작업 → `01-infra/cloud-aws-web-dmz.md`
- WireGuard·pfSense·Suricata 작업 → `01-infra/onprem-pfsense-suricata.md`, `05-remediation/suricata-wazuh-rules.md`
- 업무 PC(Win10·WinRAR·Sysmon) 작업 → `01-infra/onprem-workstation-sky-pc01.md`
- SKY-DC01·SKY-DB01·SKY-API01 작업 → `01-infra/onprem-servers-dc-db-api.md`
- Wazuh·AI 로그 분석 파이프라인 작업 → `01-infra/onprem-wazuh-siem.md`, `04-ai/ai-anomaly-timeline-module.md`
- 공격 재현 및 포렌식 작업 → `02-attack/`, `03-dfir/`
- 탐지 룰·패치·재검증 작업 → `05-remediation/`
- 산출물 작업 → `06-compliance/deliverables-checklist.md`
- 멘토·강사 피드백 → 원문은 `07-feedback/feedback-0N-*.md`(수정 금지), 반영 상태는 `07-feedback/feedback-tracker.md`

## 3. 작성 및 보안 규칙
- 코드나 설정을 수정하면 대응하는 `.md` 문서의 설정값·명령어·검증 결과를 함께 갱신한다.
- IP·계정·호스트명이 변경되면 그 값의 소유 문서를 먼저 수정하고, 이유가 중요한 결정이면 `decision-log.md`에 D 항목을 추가한다.
- 정해지지 않은 값을 추측해 채우지 않는다. `[미정 O-xx]`로 두고 `decision-log.md` §2에 등록한다.
- 실제 AWS Access Key, SSH·WireGuard 개인키, 팀원 개인 공인 IP, 개인 이메일, 개인 GitHub 계정명은 평문으로 기록하지 않고 `<PLACEHOLDER>`로 마스킹한다. 실습용 비밀번호는 `accounts-registry.md`에만 기록한다.
- 탐지·차단 룰과 패치는 `05-remediation/`에만 둔다. `01-infra/` 문서는 룰 OFF 기준선만 다룬다.
- 시각은 UTC로 기록한다.
- Mermaid 다이어그램은 값을 소유한 문서의 해당 절 안에 둔다. 다이어그램을 추가·수정하면 `node tools/diagram-gallery.mjs`로 갤러리를 생성해 오류 0개인지 확인한다.

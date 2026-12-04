# skylogis-docs AI 작업 규칙

## 1. 최우선 기준 문서 (SSOT)
- 모든 IP, 호스트명, 포트, 물리 배치는 `00-ssot/hosts-and-network.md`를 따른다.
- 모든 AD, DB, OS, 서비스 계정 정보는 `00-ssot/accounts-registry.md`를 따른다.
- 시나리오·원칙(보안 솔루션 3종 제한, 룰 OFF→ON 검증)은 `00-ssot/project-plan-v2.0.md`를 따른다.

## 2. 파트별 코드 ↔ 문서 매핑
- AWS Terraform·게이트웨이 EC2·배송 포털 작업 → `01-infra/cloud-aws-web-dmz.md`
- WireGuard·pfSense·Suricata 작업 → `01-infra/onprem-pfsense-suricata.md`, `05-remediation/suricata-wazuh-rules.md`
- 업무 PC(Win10·WinRAR·Sysmon) 작업 → `01-infra/onprem-workstation-sky-pc01.md`
- SKY-DC01·SKY-DB01·SKY-API01 작업 → `01-infra/onprem-servers-dc-db-api.md`
- Wazuh·AI 로그 분석 파이프라인 작업 → `01-infra/onprem-wazuh-siem.md`, `04-ai/ai-anomaly-timeline-module.md`
- 공격 재현 및 포렌식 작업 → `02-attack/`, `03-dfir/`

## 3. 작성 및 보안 규칙
- 코드나 설정을 수정하면 대응하는 `.md` 문서의 설정값·명령어·검증 결과를 함께 갱신한다.
- IP·계정·호스트명이 변경되면 `00-ssot/` 문서를 먼저 수정한다.
- 실제 AWS Access Key, 팀원 개인 공인 IP, 개인 이메일은 평문으로 기록하지 않고 `<PLACEHOLDER>`로 마스킹한다.
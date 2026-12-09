# 파일 무결성 분석 — 워터링홀 · 결산 파일

> **담당:** R-DFIR (포털 파일 분석은 R-AWS 담당자, 결산 파일은 R-WIN 담당자 — `wbs-schedule.md` §1.4) · **코드:** `dfir/integrity-check/wateringhole-hash-diff.csv`, 승인 원본은 `infra/seed-data/golden-files/`(레포 밖 보관 시 해시만 기록) · **근거:** `../00-ssot/project-plan.md` §5.1

## 1. 분석 질문

1. 포털 다운로드 파일이 언제, 어떤 프로세스·계정에 의해 바뀌었는가
2. 변조 기간에 몇 건·몇 곳(IP)이 변조 파일을 내려받았는가 (피해 범위)
3. 모기업 제출 결산 파일이 오염됐는가, 오염본이 제출됐는가
4. 승인 원본으로 복원한 뒤 사용자가 받는 파일이 원본과 같은가 (복구 검증)

## 2. 승인 원본 해시 대장 (Golden Hash)

구축 단계에서 기록하고, 이후 변경하지 않는다. 변경이 필요하면 새 버전 행을 추가한다.

| 파일 | 버전 | 경로 | SHA-256 | 기록 UTC | 기록자 | DB 반영 |
| --- | --- | --- | --- | --- | --- | --- |
| `skylogis_waybill_form.zip` | 1.0 | `/var/www/skylogis/downloads/` | `fe16b0521651eecdfb442d8c97e32c9e78eddc860d6ffa03f6e922f187dca266` (레포 `infra/seed-data/golden-files/` 원본과 일치) | `2026-12-07T03:02Z` | R-AWS | 미반영 (`portal_downloads.sha256`, `published_at` — 아래 SQL을 `SKY-DB01`에서 실행 필요) |
| `모기업_결산_202612.xlsx` (D-54) | 2026-12 | `\\SKY-FS01\Finance\` | `<구축 시 기록>` | | R-WIN | — |
| `skylogis-portal.jar` | Log4j 2.14.1 | `/opt/skylogis/` | `d58bfba38d6fa7a2f9ad050ed5dd16100c19bd1c11185c58d46b47fbc92d6cd7` (로컬 빌드 산출물과 일치, 내장 `log4j-core-2.14.1.jar`) | `2026-12-07T03:02Z` | R-AWS | — |
| `skylogis-portal.jar` (v2, **현행**) | Log4j 2.14.1 | `/opt/skylogis/` | `84e0a1230aaaab0805a183c441f0a2dea42fbb923264c481d4ab8f92ff97f8af` (포털 `main` `8c63287` 로컬 빌드와 일치 — 푸터 정리 + 파트너 로그인 API 위임 D-52, 내장 `log4j-core-2.14.1.jar`). 위 v1은 대체됨 | `2026-12-07T15:22Z` | R-AWS | — |
| `skylogis-portal.jar` (v3) | Log4j 2.14.1 | `/opt/skylogis/` | `9ea75fe60b6c461c253dcf3dfa2bd09e91f9926a15ccfaff7a83d31b43df8e6b` (포털 `main` `260ee31` = PR #6 로컬 빌드와 일치 — 메타 노출 제거, 내장 `log4j-core-2.14.1.jar`. **같은 커밋을 다시 빌드해도 zip 메타데이터 때문에 해시가 달라진다**(엔트리 CRC는 동일)이므로 이 값은 실제 배포한 파일의 값이다). 위 v2는 대체됨. 공격 시험 기간 중 배포(`cloud-aws-web-dmz.md` §8 "2026-12-09 메타 노출 제거 배포") | `2026-12-09T05:56Z` | R-AWS | — |

```sql
-- 승인 원본 해시를 DB에 반영 (SKY-DB01 로컬 관리자)
UPDATE skylogis_db.portal_downloads
   SET sha256 = '<SHA256>', published_at = UTC_TIMESTAMP()
 WHERE file_name = 'skylogis_waybill_form.zip' AND version = '1.0';
```

## 3. 변조 분석 절차

```mermaid
flowchart TB
  G[("승인 원본 SHA-256<br/>portal_downloads.sha256")] --> CMP{"현재 파일 해시 일치?"}
  CUR["증거 사본의 현재 파일"] --> CMP
  CMP -->|일치| OK["변조 없음"]
  CMP -->|불일치| T1["stat ctime · FIM whodata<br/>변경 시각 · 프로세스 · uid"]
  T1 --> T2["auditd 실행 체인<br/>1단계 셸과 연결"]
  T2 --> T3["피해 다운로드 산정<br/>Nginx ↔ ALB 로그 교차"]
  T3 --> R["원복 → 재다운로드 해시 검증<br/>ONP-11"]
```

| # | 작업 | 근거 |
| --- | --- | --- |
| 1 | 증거 스냅샷(또는 사본)에서 현재 파일 SHA-256 계산 → 승인 원본과 비교 | `sha256sum` |
| 2 | `stat`으로 mtime·ctime·소유자 확인 (mtime 위장 시 ctime이 실제 변경 시각) | 파일시스템 |
| 3 | Wazuh FIM(whodata) 이벤트로 변경 시각·프로세스·uid·해시 before/after 확인 | `syscheck.path:*skylogis_waybill_form.zip*` |
| 4 | auditd `web_app_exec`로 같은 시각의 `cp`/`mv`/`curl` 실행 체인 확인 → 1단계 셸과 연결 | `ausearch` |
| 5 | 변조 ZIP 구조 분석 (CVE-2023-38831 구조 여부, 페이로드) | `memory-vol3-and-disk-eztools.md` §4 |
| 6 | 결과를 `wateringhole-hash-diff.csv`에 기록 | 아래 형식 |

`wateringhole-hash-diff.csv` 열: `file,role(original|tampered|restored),sha256,size,mtime_utc,ctime_utc,owner,source_evidence_id`

## 4. 피해 다운로드 건수 산정

| 항목 | 기준 |
| --- | --- |
| 대상 요청 | `uri == "/downloads/skylogis_waybill_form.zip"`, `method == GET`, `status ∈ {200, 206}` (`HEAD`·`304` 제외) |
| 기간 | FIM 변경 UTC ~ 승인 원본 복원 UTC |
| 완료 판정 | `client_ip`별 `bytes_sent` 합(분할 `range` 합산) ≥ 변조 파일 크기 |
| 제외 | Kali 공인 IP, 팀 작업실 IP (실습일 IP 대장 기준) |
| 교차 대조 | Nginx JSON ↔ S3 `alb-access/` (같은 기간·IP·건수), 차이가 있으면 원인 기록 |
| 산출 | 완료 다운로드 건수, 고유 IP 수, 거래처 라벨별 건수 → 분석 보고서 "피해 범위" |

| 거래처 라벨 | 공인 IP (`/32`, 마스킹) | 요청 수 | 완료 다운로드 | 최초 UTC | 마지막 UTC |
| --- | --- | --- | --- | --- | --- |
| 거래처-핫스팟-1 | `<MASKED>` | | | | |

## 5. 결산 파일 (공급망) 분석

| 확인 | 방법 |
| --- | --- |
| 오염 여부 | 승인 해시와 비교, 내용 차이(추가 시트·스푸핑 구조) |
| 변경 주체·시각 | Windows 개체 접근 감사(4663, 설정 시)·Sysmon 11·`$MFT`, SMB 세션(Suricata) |
| 제출 여부 | 제출 경로(메일·폴더) 기록 — 랩 내부 모사이므로 "제출되었다면 모기업 영향" 형태로 기술 |

## 6. 복구 검증 (ONP-11)

| # | 작업 | 합격 기준 |
| --- | --- | --- |
| R1 | 증거 스냅샷 `completed` 확인 후 원복 (Replace Root Volume 또는 승인 원본 재배치) | 체인 오브 커스터디 기록 존재 |
| R2 | 5단계 권한 하드닝 적용 (`downloads/` `0755 root:www-data`, 파일 `0644`) | `stat -c %a` = `755` |
| R3 | 거래처 단말에서 `https://skylogis.co/resources` → 양식 재다운로드 | 내려받은 파일 SHA-256 = 승인 원본 |
| R4 | `SL-202612-000003` 정상 배송 조회 | 배송완료, 이력 6건, 완료 시각 일치 |
| R5 | 결산 파일 승인본 복원 | 해시 일치 |

R3·R4 화면은 `assets/verify-on/`에 저장한다(`../00-ssot/project-plan.md` §1 목적: "신뢰할 수 있는 배송 양식을 복원한 뒤 정상 배송 조회 확인").

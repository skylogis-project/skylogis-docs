# 4단계 — 워터링홀을 통한 공급망 확산

> **담당:** R-ATK (+ R-AWS 지원) · **코드:** [`skylogis-killchain/stage4-wateringhole-supply/`](https://github.com/skylogis-project/skylogis-killchain/tree/main/stage4-wateringhole-supply) (`01-build-watering-zip.sh`, `02-replace-portal-download.sh`) · **근거:** `project-plan.md` §3 · **상태:** 설계 확정, 2026-12-10 실행(WBS 3.4 ✅, [`killchain-overview.md` §5.1](killchain-overview.md#51-2026-12-10-실행-기록-룰-off)) (기준일 2026-12-20)
> **ATT&CK:** T1189, T1080, T1565.001
> 용어: 포털 파일 변조를 통한 2차 확산은 엄밀히 **워터링홀**이며, 거래처로 파급된다는 점에서 "워터링홀을 통한 공급망 확산"으로 표기한다(`../00-ssot/project-plan.md` §3).

## 1. 목표와 성공 조건

| # | 목표 | 성공 조건 |
| --- | --- | --- |
| 4-① | 포털 다운로드 파일 교체 (거래처 2차 감염) | `/var/www/skylogis/downloads/skylogis_waybill_form.zip`이 악성 모사 ZIP으로 바뀌고, 정상 거래처 역할 단말이 내려받음 |
| 4-② | 모기업 제출 결산 파일 오염 (공급망) | `\\SKY-FS01\Finance\모기업_결산_202612.xlsx`(D-54)가 모사 오염본으로 바뀜 |

## 2. 전제 조건

| 항목 | 상태 |
| --- | --- |
| 웹 EC2 셸 (`skylogis`, 1단계) | 유지 중이면 그대로 사용. 끊겼으면 C2 EC2 상시 가동(D-43) 상태에서 동일 JNDI 페이로드 재전송으로 재획득 |
| `downloads/` `skylogis:www-data 2775`(SGID), 파일 `0664` — WAS 계정 쓰기 가능 | 기준선 |
| 승인 원본 SHA-256 사전 기록 (`portal_downloads.sha256`, `03-dfir/integrity-wateringhole.md` §2) | 구축 시 |
| 정상 거래처 역할 단말: 구건호가 휴대폰 핫스팟 IP로 접속. ALB SG에 해당 IP `/32`를 `partner-ghk` 라벨로 등록. 다운로드 2~3회 (다른 시각) | 실습일 준비 |
| Domain Admin 권한 (3단계) — 결산 파일 접근 | 3단계 결과 |

## 3. 모사 파일 원칙

- 교체 ZIP은 2단계와 같은 CVE-2023-38831 구조를 재사용하되 페이로드는 **실행 표식 파일 생성만**(리버스셸 없음 — 거래처 단말이 랩 밖 기기일 수 있으므로).
- 파일 이름은 원본과 같게 유지한다(거래처가 의심하지 않는 조건).
- 결산 오염본: 원본 결산 `.xlsx`에 "오염 표식" 시트/셀을 추가하거나 확장자 스푸핑 ZIP으로 바꾼 무해한 모사. 실제 매크로 악성코드 금지.
- 교체 전후 해시를 공격 기록에 남긴다(분석 후 대조용).

## 4. 수행 절차

```mermaid
flowchart LR
  subgraph W["웹 EC2"]
    SH["1단계 셸 · skylogis"] -->|"A4-02 덮어쓰기<br/>SGID 2775로 쓰기 가능"| F["downloads/<br/>skylogis_waybill_form.zip"]
  end
  F -->|"A4-04 다운로드"| P["거래처 단말<br/>핫스팟 IP"]
  P --> P2(("거래처 2차 감염<br/>워터링홀"))
  DA["3단계 Domain Admin"] -->|"A4-05 SMB 교체"| CF["\\\\SKY-FS01\\Finance<br/>D-54"]
  CF -->|"A4-06 제출 모사"| SG(("모기업 2차 확산<br/>공급망"))
  F -.->|"FIM whodata · Nginx 로그"| WZ["Wazuh"]
```

| 행위 ID | 행위 | 경로 | 비고 |
| --- | --- | --- | --- |
| A4-01 | 셸에서 `ls -la /var/www/skylogis/downloads/`, 원본 해시 확인 | 웹 EC2 | auditd `web_app_exec` |
| A4-02 | 모사 ZIP 업로드(셸 내 다운로드 또는 인코딩 전송) 후 원본 파일 덮어쓰기 | Kali → 웹 EC2 | FIM whodata `modified`, `ctime` 변경 |
| A4-03 | (선택) `touch -r`로 mtime을 원본처럼 되돌리기 | 웹 EC2 | ctime은 바뀜 → 분석 포인트 |
| A4-04 | 정상 거래처 단말이 `/resources` → 양식 다운로드 (2~3회, 다른 시각) | 거래처 IP → ALB → Nginx | 피해 건수 산정용 |
| A4-05 | DA 권한으로 `\\SKY-FS01\Finance\모기업_결산_202612.xlsx` 접근 → 오염본으로 교체 | `SKY-PC01` → `SKY-FS01` SMB 445 (D-54) | FS01 Samba `full_audit`, Wazuh FIM `syscheck` |
| A4-06 | (모사) 모기업 제출 — 메일 발송 또는 제출 폴더 이동 | 랩 내부만 | 실제 외부 발송 금지 |

## 5. 남는 증거

| 위치 | 로그 / 아티팩트 | 확인 포인트 |
| --- | --- | --- |
| 웹 EC2 | Wazuh FIM (whodata) | `skylogis_waybill_form.zip` 변경, `audit.process.name`, `uid=1500`, 해시 before/after |
| 웹 EC2 | auditd `web_app_exec` | `cp`/`mv`/`curl`/`base64` 실행 |
| 웹 EC2 | 파일시스템 | `stat` — mtime·ctime 불일치, 소유자 `skylogis:www-data`(SGID 상속) |
| 웹 EC2 | Nginx JSON | `uri=/downloads/skylogis_waybill_form.zip`, `status 200/206`, `bytes_sent`, `client_ip`, `range` |
| AWS | S3 `alb-access/` | 같은 기간 다운로드 요청 교차 대조 |
| 결산 파일 위치 | Windows 4663(개체 접근 감사 설정 시)·Sysmon 11, 파일 해시 | 수정 시각·계정 |
| DB | `portal_downloads.sha256` | 승인 원본 해시와 현재 파일 불일치 |

### 5.1 피해 다운로드 건수 산정식

- 필터: `uri == "/downloads/skylogis_waybill_form.zip"` AND `method == "GET"` AND `status ∈ {200, 206}` (`HEAD`·`304` 제외)
- 기간: FIM 변경 UTC ~ 원본 복원 UTC
- 산정: `client_ip`별 `bytes_sent` 합계(분할 `range` 합산)가 변조 파일 크기 이상인 **완료 다운로드 수**와 **고유 IP 수** → S3 ALB 로그와 교차 대조. Kali IP·팀 IP는 제외하고 거래처 라벨 IP만 피해로 센다.

## 6. 기대 결과와 검증 연계

| 시험 ID | 행위 | 룰 OFF 기대 | 룰 ON 기대 |
| --- | --- | --- | --- |
| V4-01 | 포털 파일 교체 | 교체 성공 (FIM 기본 경보 가능) | `downloads/` `0755 root` + `ProtectSystem=strict` → `Permission denied`, FIM 경보 `100401` |
| V4-02 | 변조 파일 다운로드 | 다운로드 성공 | (교체 실패로) 승인 원본만 제공, 해시 일치 |
| V4-03 | 결산 파일 오염 | 교체 성공 | 결산 폴더 무결성 감시 경보 `100402` |

## 7. 안전 수칙

- 거래처 역할 단말에서 내려받은 모사 ZIP은 실행 확인 후 즉시 삭제한다. 실제 거래처·외부인에게 링크를 공유하지 않는다.
- 4단계 종료 후에도 원본 복원은 **증거 스냅샷 완료 이후**에만 한다.

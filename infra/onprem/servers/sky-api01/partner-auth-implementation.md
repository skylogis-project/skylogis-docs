# SKY-API01 — 파트너 로그인 인증(`/api/partner/auth`) 구현 작업서

> **담당:** R-DB · **코드:** `infra/onprem/servers/sky-api01/` · **근거:** `decision-log.md` D-52 / `01-infra/onprem-servers-dc-db-api.md` §3.2.2 · **상태:** 구현 대기 — SKY-API01 `/api/partner/auth` 미구현 (기준일 2026-12-07)

파트너 로그인 자격증명(`partner_accounts`)을 고객 PII와 동일하게 API 서버 뒤로 격리하는 D-52의 **API 서버 쪽 코드 작업**만 모은 문서다. 웹 포털(`/login` 위임)은 별도 작업(레포 `skylogis-cloud-portal`, 담당 R-AWS).

**구조(방식 b):** 인증 로직은 **별도 모듈 `partner_auth.py`**에 두고, 신규 **`main.py`**가 기존 `customer_api.py`의 `app`을 가져와 파트너 라우터를 얹는다. **`customer_api.py`는 수정하지 않는다.** uvicorn 엔트리를 `main:app`으로 바꾼다.

## 0. 전제 — 이미 끝난 것 (다시 할 필요 없음)

| 항목 | 상태 |
| --- | --- |
| DB 계정 `partner_api`@`10.20.30.30` (`SELECT` + `UPDATE(failed_count, locked, last_login_at)`) | ✅ 라이브 적용 완료 (`migrate-partner-api-segregation.sql`, 2026-12-07) |
| `webapp_user`의 `partner_accounts` 직접 권한 회수 | ✅ 완료 |
| 방화벽/네트워크 — 웹 EC2(`10.30.20.10`) → `:5000` (F-04 / pfSense G2 / `ufw`) | ✅ 기존 고객조회와 동일 경로, 추가 없음 |

> **남은 건 SKY-API01의 코드 작업뿐이다.** 포트·방화벽·DB 계정은 건드리지 않는다.

## 1. `api.env`에 `partner_api` 커넥션 추가

현재 `api.env`는 `customer_api` 커넥션만 있다. 파트너 인증 전용 계정을 추가한다(평문은 `accounts-registry.md` §3). 호스트·포트·DB명은 기존 값을 재사용한다.

```properties
# 기존 (customer_api — 고객조회)
DB_HOST=10.20.30.20
DB_PORT=3306
DB_USER=customer_api
DB_PASS=CustApi#2025
DB_NAME=skylogis_db

# 추가 (partner_api — 파트너 로그인 인증, D-52)
PARTNER_DB_USER=partner_api
PARTNER_DB_PASS=PartApi#2026
```

> `api.env`는 `0600`·`skyapi` 소유 유지. auditd `skylogis_api_cred`(`-w …/api.env -p r`)가 읽기를 감시한다.

## 2. 의존성에 `bcrypt` 추가

`setup-api.sh`의 pip 설치 줄(현재 `fastapi uvicorn pymysql python-dotenv`)에 `bcrypt`를 추가한다. 이미 구동 중인 VM에는 즉시 설치:

```bash
sudo -u skyapi /home/skyapi/skylogis-api/venv/bin/pip install bcrypt
```

## 3. `partner_auth.py` (신규) — 인증 로직

```python
"""SKY-API01: 파트너 로그인 인증 API (FastAPI APIRouter) — D-52"""

import os
import logging

import bcrypt
import pymysql
from fastapi import APIRouter
from pydantic import BaseModel

PARTNER_DB_HOST = os.getenv("DB_HOST", "10.20.30.20")
PARTNER_DB_PORT = int(os.getenv("DB_PORT", "3306"))
PARTNER_DB_USER = os.getenv("PARTNER_DB_USER", "partner_api")
PARTNER_DB_PASS = os.getenv("PARTNER_DB_PASS", "")
PARTNER_DB_NAME = os.getenv("DB_NAME", "skylogis_db")
LOCK_THRESHOLD = 5   # 5회 실패 시 잠금 (D-47)
BCRYPT_MAX_BYTES = 72   # bcrypt 입력 한계. 5.x는 초과 시 예외라 미리 거른다
# 없는 계정도 같은 cost로 한 번 검증해 응답 시간으로 계정 존재가 드러나지 않게 한다
_DUMMY_HASH = bcrypt.hashpw(b"dummy", bcrypt.gensalt(12))

logger = logging.getLogger("customer_api")   # customer_api.py가 만든 api.log 핸들러 재사용
router = APIRouter()


def get_partner_connection():
    return pymysql.connect(
        host=PARTNER_DB_HOST, port=PARTNER_DB_PORT,
        user=PARTNER_DB_USER, password=PARTNER_DB_PASS,
        database=PARTNER_DB_NAME, charset="utf8mb4",
        cursorclass=pymysql.cursors.DictCursor,
    )


class PartnerAuthReq(BaseModel):
    login_id: str
    password: str


@router.post("/api/partner/auth")
def partner_auth(req: PartnerAuthReq):
    # 자격증명은 로그에 남기지 않는다 (username만; 웹이 Log4Shell 주입 지점으로 별도 로깅)
    # %r: 줄바꿈 등 제어문자를 이스케이프해 api.log에 가짜 줄을 끼워 넣지 못하게
    logger.info("POST /api/partner/auth login_id=%r", req.login_id[:64])
    pw = req.password.encode()
    pw_ok_len = len(pw) <= BCRYPT_MAX_BYTES
    conn = None
    try:
        conn = get_partner_connection()
        with conn.cursor() as cur:
            cur.execute(
                "SELECT password_hash, partner_id, locked "
                "FROM partner_accounts WHERE login_id = %s",
                (req.login_id,),
            )
            row = cur.fetchone()

            if row is None:                      # 계정 없음 — 열거 방지: 같은 응답·같은 bcrypt 시간
                bcrypt.checkpw(pw[:BCRYPT_MAX_BYTES], _DUMMY_HASH)
                return {"result": "FAILURE"}
            if row["locked"]:
                return {"result": "LOCKED"}

            # 72바이트 초과 비밀번호는 맞을 수 없으므로 실패로 센다
            if pw_ok_len and bcrypt.checkpw(pw, row["password_hash"].encode()):
                cur.execute(
                    "UPDATE partner_accounts SET failed_count = 0, "
                    "last_login_at = UTC_TIMESTAMP() WHERE login_id = %s",
                    (req.login_id,),
                )
                conn.commit()
                # 웹은 partner_accounts를 못 읽으므로 세션용 partner_id를 함께 준다 (해시는 주지 않는다)
                return {"result": "SUCCESS", "partner_id": row["partner_id"]}

            # 실패 카운트는 DB에서 원자적으로 증가 — 동시 요청이 증가분을 덮어써 잠금을 우회하지 못하게.
            # SET은 왼쪽부터 평가되므로 locked 판단에는 증가된 failed_count가 쓰인다.
            cur.execute(
                "UPDATE partner_accounts SET failed_count = failed_count + 1, "
                "locked = (failed_count >= %s) WHERE login_id = %s",
                (LOCK_THRESHOLD, req.login_id),
            )
            cur.execute("SELECT locked FROM partner_accounts WHERE login_id = %s", (req.login_id,))
            locked = cur.fetchone()["locked"]
            conn.commit()
            return {"result": "LOCKED" if locked else "FAILURE"}
    except Exception as e:
        logger.error("partner auth failed: %s", e)
        return {"result": "ERROR"}
    finally:
        if conn:
            conn.close()
```

**권한 경계:** `partner_api`는 `SELECT` + `UPDATE(failed_count, locked, last_login_at)`만 가진다. 위 쿼리 외 — `password_hash` 변경·계정 `INSERT` — 는 권한 오류. 비밀번호 변경·가입 기능은 D-52 범위 밖이므로 별도 설계가 필요하다.

## 4. `main.py` (신규) — 엔트리, 두 라우터 통합

`customer_api.py`를 **수정하지 않고** 그 `app`을 가져와 파트너 라우터만 얹는다.

```python
"""SKY-API01 엔트리 — 고객조회(customer_api) + 파트너 인증(partner_auth) 통합"""

from customer_api import app
from partner_auth import router as partner_router

app.include_router(partner_router)
```

## 5. `setup-api.sh` 수정

| 위치 | 변경 |
| --- | --- |
| Step 2 배포 | `cp` 대상에 `partner_auth.py`, `main.py` 추가 |
| Step 2 pip | 설치 목록에 `bcrypt` 추가 |
| Step 2 권한 | `chmod 600 "$APP_DIR/api.env"` (DB 비밀번호 2개) |
| Step 3 systemd | `ExecStart` 의 `customer_api:app` → **`main:app`** |
| Step 4 auditd | 감시에 `partner_auth.py`, `main.py` 추가 |

auditd 규칙(`/etc/audit/rules.d/skylogis-api.rules`) 추가분:

```
-w /home/skyapi/skylogis-api/partner_auth.py -p wa -k skylogis_api_change
-w /home/skyapi/skylogis-api/main.py -p wa -k skylogis_api_change
```

systemd `ExecStart` 최종형:

```
ExecStart=$APP_DIR/venv/bin/uvicorn main:app --host 10.20.30.30 --port 5000 --access-log
```

## 6. 배포·재시작

이미 구동 중인 VM 기준(파일을 `/home/skyapi/skylogis-api/`에 복사했다고 가정):

```bash
sudo -u skyapi /home/skyapi/skylogis-api/venv/bin/pip install bcrypt
sudo sed -i 's/customer_api:app/main:app/' /etc/systemd/system/skylogis-api.service
sudo augenrules --load && sudo systemctl restart auditd
sudo systemctl daemon-reload && sudo systemctl restart skylogis-api
systemctl is-active skylogis-api      # active
```

> 신규 구축이면 위 수정이 반영된 `setup-api.sh`를 `sudo bash setup-api.sh`로 한 번에 실행.

## 7. 검증 (SKY-API01 로컬에서)

```bash
# 정상 로그인 — partner001 평문은 accounts-registry.md §4
curl -s -X POST http://10.20.30.30:5000/api/partner/auth \
  -H 'Content-Type: application/json' \
  -d '{"login_id":"partner001","password":"SkyPartner2026!"}'
# 기대: {"result":"SUCCESS","partner_id":1}

# 기존 고객조회가 그대로 동작하는지 (main:app 전환 회귀 확인)
curl -s -o /dev/null -w "customer HTTP %{http_code}\n" http://10.20.30.30:5000/api/customer/1

# 틀린 비번 5회 → 잠금
curl -s -X POST http://10.20.30.30:5000/api/partner/auth \
  -H 'Content-Type: application/json' \
  -d '{"login_id":"partner001","password":"wrong"}'
# 기대: {"result":"FAILURE"} … 5회째 {"result":"LOCKED"}, DB locked=1
```

잠금 테스트 뒤 데모 계정 복구(로컬 관리자):

```bash
sudo mysql skylogis_db -e \
  "UPDATE partner_accounts SET failed_count=0, locked=0 WHERE login_id='partner001';"
```

## 8. 체크리스트

- [ ] `api.env`에 `PARTNER_DB_USER`·`PARTNER_DB_PASS` 추가
- [ ] `partner_auth.py` 생성
- [ ] `main.py` 생성
- [ ] `setup-api.sh`: 파일 2개 복사 + `bcrypt` + `ExecStart main:app` + auditd 2줄
- [ ] `bcrypt` 설치, `ExecStart`→`main:app`, 서비스 재시작
- [ ] curl로 `SUCCESS`/`FAILURE`/`LOCKED` + 기존 `/api/customer` 회귀 확인

## 참고 (값 소유 문서)

- 로그인 플로우·세션·`username` 로깅: `01-infra/cloud-aws-web-dmz.md` §4.1
- `partner_accounts` 스키마: `01-infra/onprem-servers-dc-db-api.md` §2.2
- `partner_api` 계정·권한: 동 문서 §2.3 / `accounts-registry.md` §3
- 엔드포인트 명세: 동 문서 §3.2.2
- 설계 결정: `decision-log.md` D-52 (격리), D-47 (5회 잠금·bcrypt cost 12)

"""SKY-API01: 파트너 로그인 인증 API (FastAPI APIRouter) — D-52

파트너 로그인 자격증명(partner_accounts)은 고객 PII와 동일하게 API 서버 뒤로 격리한다.
웹 포털 /login 이 이 엔드포인트에 검증을 위임하고, 웹은 partner_accounts 를 직접 조회하지 않는다.
DB 접속은 partner_api 계정(SELECT + UPDATE(failed_count, locked, last_login_at)만)으로 한다.
"""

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

"""SKY-API01: 고객 배송 수취인 조회 API (FastAPI)"""

import os
import logging
from logging.handlers import RotatingFileHandler
from pathlib import Path
from contextlib import asynccontextmanager

import pymysql
from fastapi import FastAPI, HTTPException
from dotenv import load_dotenv

load_dotenv(Path(__file__).parent / "api.env")

DB_HOST = os.getenv("DB_HOST", "10.20.30.20")
DB_PORT = int(os.getenv("DB_PORT", "3306"))
DB_USER = os.getenv("DB_USER", "customer_api")
DB_PASS = os.getenv("DB_PASS", "")
DB_NAME = os.getenv("DB_NAME", "skylogis_db")

log_dir = Path(__file__).parent / "logs"
log_dir.mkdir(exist_ok=True)
handler = RotatingFileHandler(log_dir / "api.log", maxBytes=10_000_000, backupCount=5)
handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
logger = logging.getLogger("customer_api")
logger.setLevel(logging.INFO)
logger.addHandler(handler)

db_connected = False


def get_connection():
    return pymysql.connect(
        host=DB_HOST, port=DB_PORT, user=DB_USER, password=DB_PASS,
        database=DB_NAME, charset="utf8mb4",
        cursorclass=pymysql.cursors.DictCursor,
    )


@asynccontextmanager
async def lifespan(app: FastAPI):
    global db_connected
    try:
        conn = get_connection()
        conn.close()
        db_connected = True
        logger.info("DB connection verified on startup")
    except Exception as e:
        logger.warning("DB not reachable on startup: %s", e)
        db_connected = False
    yield


app = FastAPI(title="SKY-API01 Customer API", lifespan=lifespan)


def mask_name(name):
    """첫 글자만 남긴다(포털 RecipientInfo.maskName과 동일). 이미 마스킹된 값을 다시 넣어도 같은 결과."""
    if not name:
        return name
    return name[0] + "*" * (len(name) - 1)


def mask_phone(phone):
    """끝 4자리만 남긴다(포털 RecipientInfo.maskPhone과 동일). 4자 이하는 ****. 멱등."""
    if not phone:
        return phone
    if len(phone) <= 4:
        return "****"
    return "*" * (len(phone) - 4) + phone[-4:]


@app.get("/api/customer/{shipment_id}")
def get_customer(shipment_id: int):
    logger.info("GET /api/customer/%d", shipment_id)

    if not db_connected:
        try:
            conn = get_connection()
            conn.close()
        except Exception:
            raise HTTPException(
                status_code=501,
                detail={"server": "SKY-API01", "code": "CUSTOMER_DB_NOT_CONNECTED"},
            )

    try:
        conn = get_connection()
        with conn.cursor() as cur:
            cur.execute(
                "SELECT recipient_name, recipient_phone, address_line1 "
                "FROM shipment_recipients WHERE shipment_id = %s",
                (shipment_id,),
            )
            row = cur.fetchone()
        conn.close()
    except Exception as e:
        logger.error("DB query failed: %s", e)
        raise HTTPException(
            status_code=501,
            detail={"server": "SKY-API01", "code": "CUSTOMER_DB_NOT_CONNECTED"},
        )

    if not row:
        raise HTTPException(status_code=404, detail="shipment not found")

    # 포털이 화면에 보여 주는 것보다 많이 주지 않는다: 이름·전화는 마스킹, 기본 주소만 그대로
    return {
        "recipient_name": mask_name(row["recipient_name"]),
        "recipient_phone": mask_phone(row["recipient_phone"]),
        "address_line1": row["address_line1"],
    }

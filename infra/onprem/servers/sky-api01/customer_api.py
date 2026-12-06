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

    return {
        "recipient_name": row["recipient_name"],
        "recipient_phone": row["recipient_phone"],
        "address_line1": row["address_line1"],
    }

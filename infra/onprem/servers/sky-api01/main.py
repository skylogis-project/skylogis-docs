"""SKY-API01 엔트리 — 고객조회(customer_api) + 파트너 인증(partner_auth) 통합

customer_api.py 의 app 을 그대로 가져와 파트너 인증 라우터만 얹는다
(customer_api.py 는 수정하지 않는다). uvicorn 엔트리: main:app
"""

from customer_api import app
from partner_auth import router as partner_router

app.include_router(partner_router)

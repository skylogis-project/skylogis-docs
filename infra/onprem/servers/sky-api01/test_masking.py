"""customer_api.py의 mask_name·mask_phone 자가 검사. 실행: python test_masking.py
fastapi·pymysql 없이 돌도록 두 함수만 소스에서 꺼내 실행한다(import 시 logs 폴더·DB 접속 부작용 방지)."""
import ast
from pathlib import Path

src = (Path(__file__).parent / "customer_api.py").read_text(encoding="utf-8")
ns = {}
for node in ast.parse(src).body:
    if isinstance(node, ast.FunctionDef) and node.name in ("mask_name", "mask_phone"):
        exec(compile(ast.Module([node], []), "customer_api.py", "exec"), ns)
mask_name, mask_phone = ns["mask_name"], ns["mask_phone"]

# 포털 RecipientInfo.maskName/maskPhone과 같은 결과
assert mask_name("홍길동") == "홍**" and mask_name("김") == "김" and mask_name("") == "" and mask_name(None) is None
assert mask_phone("010-1234-5678") == "*********5678"
assert mask_phone("1234") == "****" and mask_phone("12") == "****" and mask_phone(None) is None
assert len(mask_phone("TEST-R-00001")) == 12 and mask_phone("TEST-R-00001").endswith("0001")
# 포털이 한 번 더 마스킹해도 결과가 같다(멱등)
for n in ("홍길동", "김", "남궁민수"):
    assert mask_name(mask_name(n)) == mask_name(n)
for p in ("010-1234-5678", "TEST-R-00001", "1234", "12345"):
    assert mask_phone(mask_phone(p)) == mask_phone(p)
print("ok")

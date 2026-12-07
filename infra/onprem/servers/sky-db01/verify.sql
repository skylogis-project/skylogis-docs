-- verify.sql — SKY-DB01 skylogis_db post-seed verification
-- Expected: row counts match (36,774), inconsistent_shipments = 0, dept breakdown 6/5/3/3/3

USE skylogis_db;

-- 1. Row counts
SELECT '=== Row Counts ===' AS '';
SELECT 'partners'             AS tbl, COUNT(*) AS cnt, 200   AS expected FROM partners
UNION ALL SELECT 'partner_contacts',   COUNT(*), 300   FROM partner_contacts
UNION ALL SELECT 'logistics_centers',  COUNT(*), 2     FROM logistics_centers
UNION ALL SELECT 'shipments',          COUNT(*), 5000  FROM shipments
UNION ALL SELECT 'shipment_recipients',COUNT(*), 5000  FROM shipment_recipients
UNION ALL SELECT 'shipment_events',    COUNT(*), 26250 FROM shipment_events
UNION ALL SELECT 'portal_downloads',   COUNT(*), 1     FROM portal_downloads
UNION ALL SELECT 'employees',          COUNT(*), 20    FROM employees
UNION ALL SELECT 'partner_accounts',   COUNT(*), 1     FROM partner_accounts;

-- 2. Consistency: every shipment has a matching recipient
SELECT '=== Consistency ===' AS '';
SELECT 'inconsistent_shipments (expect 0)' AS chk,
       COUNT(*) AS cnt
FROM shipments s
LEFT JOIN shipment_recipients r ON s.shipment_id = r.shipment_id
WHERE r.shipment_id IS NULL;

SELECT 'orphan_recipients (expect 0)' AS chk,
       COUNT(*) AS cnt
FROM shipment_recipients r
LEFT JOIN shipments s ON r.shipment_id = s.shipment_id
WHERE s.shipment_id IS NULL;

-- 3. Department breakdown (expect 6/5/3/3/3)
SELECT '=== Dept Breakdown ===' AS '';
SELECT department, COUNT(*) AS cnt
FROM employees
GROUP BY department
ORDER BY cnt DESC;

-- 4. Shipment status distribution
SELECT '=== Shipment Status ===' AS '';
SELECT current_status, COUNT(*) AS cnt,
       ROUND(COUNT(*) * 100.0 / 5000, 1) AS pct
FROM shipments
GROUP BY current_status
ORDER BY FIELD(current_status,
  'ACCEPTED','PICKUP_DONE','HUB_ARRIVAL',
  'HUB_DEPARTURE','OUT_FOR_DELIVERY','DELIVERED');

-- 5. Event count per status (should average ~5.25)
SELECT '=== Event Stats ===' AS '';
SELECT COUNT(*) AS total_events,
       ROUND(COUNT(*) / 5000.0, 2) AS avg_per_shipment
FROM shipment_events;

-- 6. Partner contract status
SELECT '=== Partner Status ===' AS '';
SELECT contract_status, COUNT(*) AS cnt FROM partners
GROUP BY contract_status;

-- 7. Access control verification
SELECT '=== Access Control ===' AS '';
SELECT 'webapp_user grants' AS chk, COUNT(*) AS grant_count
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%";

-- 8. webapp_user must NOT have access to shipment_recipients
SELECT 'webapp_user shipment_recipients access (expect 0)' AS chk,
       COUNT(*) AS cnt
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%"
  AND TABLE_NAME = 'shipment_recipients';

-- 9. Partner → employee assignment (expect 34/34/33/33/33/33, 물류운영팀 EMP-001~006)
SELECT '=== Partner Assignment ===' AS '';
SELECT assigned_employee_no, COUNT(*) AS cnt
FROM partners
GROUP BY assigned_employee_no
ORDER BY assigned_employee_no;

SELECT 'unassigned_partners (expect 0)' AS chk, COUNT(*) AS cnt
FROM partners WHERE assigned_employee_no IS NULL;

-- 10. v_partner_manager: 물류운영팀 6명, 모든 거래처 담당자가 뷰에 있어야 함 (D-47)
SELECT '=== Partner Manager View ===' AS '';
SELECT 'v_partner_manager rows (expect 6)' AS chk, COUNT(*) AS cnt FROM v_partner_manager;

SELECT 'partners whose manager is not in view (expect 0)' AS chk, COUNT(*) AS cnt
FROM partners p
LEFT JOIN v_partner_manager v ON v.employee_no = p.assigned_employee_no
WHERE v.employee_no IS NULL;

-- 11. 포털 담당자 뷰: webapp_user v_partner_manager SELECT (D-47)
SELECT 'webapp_user v_partner_manager SELECT (expect 1)' AS chk, COUNT(*) AS cnt
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%"
  AND TABLE_NAME = 'v_partner_manager' AND PRIVILEGE_TYPE = 'SELECT';

-- 12. partner_accounts는 API 서버 전용 계정(partner_api)으로만 접근 (D-52).
--     webapp_user는 직접 권한 없음, 포털 로그인은 API에 위임 (shipment_recipients/customer_api와 동일 패턴)
SELECT 'webapp_user partner_accounts table privs (expect 0)' AS chk, COUNT(*) AS cnt
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%" AND TABLE_NAME = 'partner_accounts';

SELECT 'webapp_user partner_accounts column privs (expect 0)' AS chk, COUNT(*) AS cnt
FROM information_schema.COLUMN_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%" AND TABLE_NAME = 'partner_accounts';

SELECT 'partner_api partner_accounts SELECT (expect 1)' AS chk, COUNT(*) AS cnt
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'partner_api'%"
  AND TABLE_NAME = 'partner_accounts' AND PRIVILEGE_TYPE = 'SELECT';

SELECT 'partner_api partner_accounts UPDATE columns (expect 3)' AS chk, COUNT(*) AS cnt
FROM information_schema.COLUMN_PRIVILEGES
WHERE GRANTEE LIKE "'partner_api'%"
  AND TABLE_NAME = 'partner_accounts' AND PRIVILEGE_TYPE = 'UPDATE';

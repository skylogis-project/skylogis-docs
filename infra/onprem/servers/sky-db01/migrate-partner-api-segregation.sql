-- migrate-partner-api-segregation.sql — 이미 구축된 SKY-DB01에 한 번 실행 (D-52)
-- partner_accounts(파트너 로그인 자격증명) 접근을 webapp_user에서 회수하고
-- API 서버 전용 계정(partner_api)으로 격리한다. shipment_recipients/customer_api 패턴과 동일.
-- 전제: migrate-partner-login.sql 적용 완료(커밋 427a4fe). 포털은 로그인 검증을 API 서버에 위임한다.
-- 실행: sudo mysql skylogis_db < migrate-partner-api-segregation.sql  (로컬 관리자 = root@localhost)
-- 1회 실행용. 재실행 시 §1 REVOKE는 이미 회수돼 있으면 "there is no such grant" 오류가 나는데 무시하고 진행하면 된다.
-- 새로 구축할 때는 seed.sh가 같은 결과를 만들므로 실행하지 않는다.

USE skylogis_db;

-- 1. webapp_user의 partner_accounts 직접 권한 회수 (담당자 표시용 v_partner_manager SELECT는 유지)
REVOKE SELECT ON skylogis_db.partner_accounts FROM 'webapp_user'@'%';
REVOKE UPDATE (failed_count, locked, last_login_at) ON skylogis_db.partner_accounts FROM 'webapp_user'@'%';

-- 2. API 서버 전용 인증 계정 신설 (평문은 accounts-registry.md §3)
CREATE USER IF NOT EXISTS 'partner_api'@'10.20.30.30' IDENTIFIED BY 'PartApi#2026';
GRANT SELECT ON skylogis_db.partner_accounts TO 'partner_api'@'10.20.30.30';
GRANT UPDATE (failed_count, locked, last_login_at) ON skylogis_db.partner_accounts TO 'partner_api'@'10.20.30.30';
FLUSH PRIVILEGES;

-- 3. 확인 (결과를 PR 댓글로 공유)
SELECT 'webapp_user partner_accounts table privs (expect 0)' AS chk, COUNT(*) AS cnt
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%" AND TABLE_NAME = 'partner_accounts'
UNION ALL SELECT 'webapp_user partner_accounts column privs (expect 0)', COUNT(*)
FROM information_schema.COLUMN_PRIVILEGES
WHERE GRANTEE LIKE "'webapp_user'%" AND TABLE_NAME = 'partner_accounts'
UNION ALL SELECT 'partner_api partner_accounts SELECT (expect 1)', COUNT(*)
FROM information_schema.TABLE_PRIVILEGES
WHERE GRANTEE LIKE "'partner_api'%" AND TABLE_NAME = 'partner_accounts' AND PRIVILEGE_TYPE = 'SELECT'
UNION ALL SELECT 'partner_api partner_accounts UPDATE columns (expect 3)', COUNT(*)
FROM information_schema.COLUMN_PRIVILEGES
WHERE GRANTEE LIKE "'partner_api'%" AND TABLE_NAME = 'partner_accounts' AND PRIVILEGE_TYPE = 'UPDATE';

SHOW GRANTS FOR 'webapp_user'@'%';
-- expect: 기존 7개 테이블 SELECT + v_partner_manager SELECT (partner_accounts 없음)
SHOW GRANTS FOR 'partner_api'@'10.20.30.30';
-- expect: partner_accounts SELECT + UPDATE(failed_count, locked, last_login_at)

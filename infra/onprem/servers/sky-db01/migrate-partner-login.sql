-- migrate-partner-login.sql — 이미 구축된 SKY-DB01에 한 번 실행하는 변경분 (D-47)
-- 전제: partners.assigned_employee_no + fk_emp 적용 완료 (커밋 1c630a4)
-- 실행: sudo mysql skylogis_db < migrate-partner-login.sql   (로컬 관리자 = root@localhost)
-- 다시 실행해도 안전하다 (IF NOT EXISTS / OR REPLACE / INSERT IGNORE).
-- 새로 구축할 때는 seed.sh가 같은 내용을 만들므로 실행하지 않는다.

SET NAMES utf8mb4;
USE skylogis_db;

-- 1. 파트너 포털 로그인 계정 테이블
CREATE TABLE IF NOT EXISTS partner_accounts (
  login_id      VARCHAR(30)  PRIMARY KEY,
  password_hash CHAR(60) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  partner_id    INT UNSIGNED NOT NULL,
  failed_count  TINYINT UNSIGNED NOT NULL DEFAULT 0,
  locked        TINYINT(1)   NOT NULL DEFAULT 0,
  last_login_at DATETIME,
  FOREIGN KEY (partner_id) REFERENCES partners(partner_id)
) ENGINE=InnoDB;

-- 2. 데모 계정 (partner001 → partner_id 1 세종물류-001, 담당 EMP-001). 평문은 accounts-registry.md §4
INSERT IGNORE INTO partner_accounts (login_id, password_hash, partner_id) VALUES
  ('partner001', '$2a$12$Zrrj/c5WSJ91hNIkBOsCseFUW4x09sPcb0CG5E/Aq.IYpgE/gahPm', 1);

-- 3. 포털 담당자 표시용 뷰 (물류운영팀만)
CREATE OR REPLACE DEFINER = 'root'@'localhost' SQL SECURITY DEFINER VIEW v_partner_manager AS
  SELECT employee_no, employee_name, work_email, extension_no
  FROM employees
  WHERE department = '물류운영팀';

-- 4. webapp_user 기준선 권한 추가. employees SELECT는 회수하지 않는다 (의도된 1단계 취약점)
GRANT SELECT ON skylogis_db.v_partner_manager TO 'webapp_user'@'%';
-- 아래 webapp_user partner_accounts 권한은 D-47 당시의 것으로, D-52에서 폐기됐다.
-- partner_accounts는 API 서버 전용(partner_api)으로 격리 → migrate-partner-api-segregation.sql로 회수한다.
-- (이 파일을 이미 실행한 DB는 그 마이그레이션을 이어서 실행. 신규 구축은 seed.sh가 최종 상태를 만든다.)
GRANT SELECT ON skylogis_db.partner_accounts  TO 'webapp_user'@'%';
GRANT UPDATE (failed_count, locked, last_login_at) ON skylogis_db.partner_accounts TO 'webapp_user'@'%';
FLUSH PRIVILEGES;

-- 5. 확인 (결과를 PR 댓글로 공유)
SELECT 'partner_accounts rows (expect 1)' AS chk, COUNT(*) AS cnt FROM partner_accounts
UNION ALL SELECT 'v_partner_manager rows (expect 6)', COUNT(*) FROM v_partner_manager
UNION ALL SELECT 'partners whose manager is not in view (expect 0)', COUNT(*)
  FROM partners p LEFT JOIN v_partner_manager v ON v.employee_no = p.assigned_employee_no
  WHERE v.employee_no IS NULL;

SELECT a.login_id, p.partner_code, p.partner_name, v.employee_no, v.employee_name
FROM partner_accounts a
JOIN partners p ON p.partner_id = a.partner_id
LEFT JOIN v_partner_manager v ON v.employee_no = p.assigned_employee_no;
-- expect: partner001 | PT-0001 | 세종물류-001 | EMP-001 | 이준호

SHOW GRANTS FOR 'webapp_user'@'%';
-- expect: 기존 7개 테이블 SELECT + v_partner_manager SELECT + partner_accounts SELECT
--         + UPDATE (failed_count, locked, last_login_at) ON partner_accounts

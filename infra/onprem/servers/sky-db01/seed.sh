#!/bin/bash
# seed.sh — SKY-DB01 full setup: config → schema → seed → accounts → ufw
# MariaDB 10.11.14 / Ubuntu 24.04 (10.20.30.20)
# Usage: chmod +x seed.sh && sudo bash seed.sh

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DB=skylogis_db

echo "=============================================="
echo " SKY-DB01: $DB setup"
echo " $(date '+%Y-%m-%d %H:%M:%S')"
echo "=============================================="
echo ""

# ==============================================
# Step 0: MariaDB configuration
# ==============================================
echo "[0/6] Configuring MariaDB..."

cat > /etc/mysql/mariadb.conf.d/99-skylogis.cnf <<'CNF'
[mysqld]
bind-address        = 10.20.30.20
default-time-zone   = '+00:00'
general_log         = 1
general_log_file    = /var/log/mysql/general.log
log_error           = /var/log/mysql/error.log
CNF

mkdir -p /var/log/mysql
chown mysql:mysql /var/log/mysql
systemctl restart mariadb
echo "  MariaDB restarted with skylogis config."

# ==============================================
# Step 1: Schema (DDL)
# ==============================================
echo "[1/6] Creating database and tables..."
mysql < "$SCRIPT_DIR/skylogis_db-schema.sql"
echo "  9 tables + 1 view (v_partner_manager) created."

# ==============================================
# Step 2: Static seed data
# ==============================================
echo "[2/6] Inserting static data..."
mysql "$DB" <<'SQL'
-- logistics_centers (2)
INSERT INTO logistics_centers (center_code, center_name, region) VALUES
  ('ICN01', '인천허브센터', '인천광역시'),
  ('EUM02', '음성허브센터', '충청북도');

-- portal_downloads (1) — sha256 is NULL (baseline; set after build)
INSERT INTO portal_downloads (file_name, version, relative_path, sha256, published_at, is_current) VALUES
  ('skylogis_waybill_form.zip', '1.0', '/downloads/skylogis_waybill_form.zip', NULL, '2026-11-15 09:00:00', 1);

-- employees (20)
INSERT INTO employees (employee_no, employee_name, department, work_email, extension_no) VALUES
  ('EMP-001', '이준호', '물류운영팀', 'lee.jh@skylogis.co',  '2101'),
  ('EMP-002', '김수빈', '물류운영팀', 'kim.sb@skylogis.co',  '2102'),
  ('EMP-003', '박정우', '물류운영팀', 'park.jw@skylogis.co', '2103'),
  ('EMP-004', '최예린', '물류운영팀', 'choi.yr@skylogis.co', '2104'),
  ('EMP-005', '정동현', '물류운영팀', 'jung.dh@skylogis.co', '2105'),
  ('EMP-006', '한지민', '물류운영팀', 'han.jm@skylogis.co',  '2106'),
  ('EMP-007', '오세진', '고객지원팀', 'oh.sj@skylogis.co',   '2107'),
  ('EMP-008', '윤서연', '고객지원팀', 'yoon.sy@skylogis.co', '2108'),
  ('EMP-009', '송민재', '고객지원팀', 'song.mj@skylogis.co', '2109'),
  ('EMP-010', '임태윤', 'IT운영팀',   'lim.ty@skylogis.co',  '2110'),
  ('EMP-011', '김정훈', 'IT운영팀',   'kim.jh2@skylogis.co', '2111'),
  ('EMP-012', '조은서', 'IT운영팀',   'cho.es@skylogis.co',  '2112'),
  ('EMP-013', '박지영', '경영지원팀', 'park.jy@skylogis.co', '2113'),
  ('EMP-014', '강현우', '경영지원팀', 'kang.hw@skylogis.co', '2114'),
  ('EMP-015', '이수진', '경영지원팀', 'lee.sj@skylogis.co',  '2115'),
  ('EMP-016', '정하나', '경영지원팀', 'jung.hn@skylogis.co', '2116'),
  ('EMP-017', '백지훈', '경영지원팀', 'baek.jh@skylogis.co', '2117'),
  ('EMP-018', '신우진', '정보보안팀', 'shin.wj@skylogis.co', '2118'),
  ('EMP-019', '류성민', '정보보안팀', 'ryu.sm@skylogis.co',  '2119'),
  ('EMP-020', '문혜진', '정보보안팀', 'moon.hj@skylogis.co', '2120');
SQL
echo "  Static data inserted (2 centers, 1 download, 20 employees)."

# ==============================================
# Step 3: Bulk seed data via stored procedure
# ==============================================
echo "[3/6] Generating bulk data (~36,750 rows, 30-60 sec)..."
mysql "$DB" <<'SQL'
SET autocommit = 0;
SET unique_checks = 0;
SET foreign_key_checks = 0;

DELIMITER //

CREATE PROCEDURE seed_bulk_data()
BEGIN
  DECLARE i INT DEFAULT 1;
  DECLARE v_rand DOUBLE;
  DECLARE v_status_idx INT;
  DECLARE v_accepted DATETIME;
  DECLARE v_event_at DATETIME;
  DECLARE j INT;

  -- ---- partners (200) ----
  WHILE i <= 200 DO
    INSERT INTO partners (partner_code, partner_name, partner_type, contract_status, contracted_at, assigned_employee_no)
    VALUES (
      CONCAT('PT-', LPAD(i, 4, '0')),
      CONCAT(ELT(1 + (i % 5), '한빛','세종','드림','글로벌','스카이'),
             ELT(1 + ((i DIV 5) % 3), '물류','운송','로지스틱스'),
             '-', LPAD(i, 3, '0')),
      ELT(1 + (i % 3), 'SHIPPER', 'CARRIER', 'BROKER'),
      IF(i <= 180, 'ACTIVE', IF(i <= 190, 'SUSPENDED', 'TERMINATED')),
      DATE_SUB('2026-12-01', INTERVAL (30 + FLOOR(RAND() * 1065)) DAY),
      CONCAT('EMP-', LPAD(1 + ((i - 1) % 6), 3, '0'))  -- 물류운영팀 EMP-001~006 라운드로빈 (34/34/33/33/33/33)
    );
    SET i = i + 1;
  END WHILE;

  -- ---- partner_contacts (300) ----
  -- partners 1-100: 2 contacts each (primary + secondary)
  -- partners 101-200: 1 contact each (primary only)
  SET i = 1;
  WHILE i <= 300 DO
    IF i <= 200 THEN
      INSERT INTO partner_contacts (partner_id, contact_name, department, email, phone, is_primary)
      VALUES (
        i,
        CONCAT(
          ELT(1 + (i % 10), '김','이','박','최','정','강','조','윤','장','임'),
          ELT(1 + ((i DIV 10) % 8), '민수','서연','지호','하은','준서','예은','도현','수빈')
        ),
        ELT(1 + (i % 4), '영업팀', '물류팀', '재무팀', '운영팀'),
        CONCAT('contact', i, '@example.com'),
        CONCAT('TEST-C-', LPAD(i, 5, '0')),
        1
      );
    ELSE
      INSERT INTO partner_contacts (partner_id, contact_name, department, email, phone, is_primary)
      VALUES (
        i - 200,
        CONCAT(
          ELT(1 + (i % 10), '김','이','박','최','정','강','조','윤','장','임'),
          ELT(1 + ((i DIV 10) % 8), '현우','지민','은서','태윤','성민','혜진','우진','하나')
        ),
        ELT(1 + (i % 4), '영업팀', '물류팀', '재무팀', '운영팀'),
        CONCAT('contact', i, '@example.com'),
        CONCAT('TEST-C-', LPAD(i, 5, '0')),
        0
      );
    END IF;
    SET i = i + 1;
  END WHILE;

  COMMIT;

  -- ---- shipments (5000) + recipients (5000) + events (~26250) ----
  SET i = 1;
  WHILE i <= 5000 DO
    -- status distribution: 75% DELIVERED → avg 5.25 events/shipment → ~26,250 total
    SET v_rand = RAND();
    IF    v_rand < 0.75 THEN SET v_status_idx = 6;   -- DELIVERED
    ELSEIF v_rand < 0.80 THEN SET v_status_idx = 5;  -- OUT_FOR_DELIVERY
    ELSEIF v_rand < 0.85 THEN SET v_status_idx = 4;  -- HUB_DEPARTURE
    ELSEIF v_rand < 0.90 THEN SET v_status_idx = 3;  -- HUB_ARRIVAL
    ELSEIF v_rand < 0.95 THEN SET v_status_idx = 2;  -- PICKUP_DONE
    ELSE SET v_status_idx = 1;                        -- ACCEPTED
    END IF;

    SET v_accepted = DATE_SUB('2026-12-06 00:00:00',
                              INTERVAL FLOOR(RAND() * 43200) MINUTE);

    INSERT INTO shipments
      (tracking_no, partner_id, origin_center_id, service_type,
       current_status, accepted_at, delivered_at)
    VALUES (
      CONCAT('SL-202612-', LPAD(i, 6, '0')),
      1 + FLOOR(RAND() * 200),
      1 + (i % 2),
      ELT(1 + (i % 3), 'STANDARD', 'EXPRESS', 'ECONOMY'),
      ELT(v_status_idx,
          'ACCEPTED','PICKUP_DONE','HUB_ARRIVAL',
          'HUB_DEPARTURE','OUT_FOR_DELIVERY','DELIVERED'),
      v_accepted,
      IF(v_status_idx = 6,
         DATE_ADD(v_accepted, INTERVAL (24 + FLOOR(RAND() * 96)) HOUR),
         NULL)
    );

    -- recipient (1:1)
    INSERT INTO shipment_recipients
      (shipment_id, recipient_name, recipient_phone,
       postal_code, address_line1, address_line2, delivery_note)
    VALUES (
      i,
      CONCAT(
        ELT(1 + (i % 10), '김','이','박','최','정','강','조','윤','장','임'),
        ELT(1 + ((i DIV 10) % 15),
            '민수','서연','지호','하은','준서','예은','도현',
            '수빈','시우','하윤','현우','지민','은서','태윤','성민')
      ),
      CONCAT('TEST-R-', LPAD(i, 5, '0')),
      LPAD(10000 + (i * 7 % 53644), 5, '0'),
      CONCAT(
        ELT(1 + (i % 8),
            '서울특별시 강남구','부산광역시 해운대구',
            '대구광역시 수성구','인천광역시 연수구',
            '경기도 수원시 영통구','경기도 성남시 분당구',
            '대전광역시 유성구','광주광역시 북구'),
        ' 테스트로 ', 1 + (i % 200), '번길 ', 1 + (i % 50)
      ),
      CONCAT(ELT(1 + (i % 5), 'A동','B동','C동','D동','E동'),
             ' ', 100 + (i % 2000), '호'),
      IF(i % 2 = 0,
         ELT(1 + (i % 4),
             '부재시 경비실','문 앞에 놓아주세요',
             '배송 전 연락주세요','부재시 택배함'),
         NULL)
    );

    -- events (1~6 per shipment depending on status)
    SET j = 1;
    SET v_event_at = v_accepted;
    WHILE j <= v_status_idx DO
      SET v_event_at = DATE_ADD(v_event_at,
                                INTERVAL (2 + FLOOR(RAND() * 10)) HOUR);
      INSERT INTO shipment_events
        (shipment_id, event_seq, event_status, event_at, center_id)
      VALUES (
        i,
        j,
        ELT(j, 'ACCEPTED','PICKUP_DONE','HUB_ARRIVAL',
               'HUB_DEPARTURE','OUT_FOR_DELIVERY','DELIVERED'),
        v_event_at,
        IF(j IN (3, 4), 1 + (i % 2), NULL)
      );
      SET j = j + 1;
    END WHILE;

    IF i % 1000 = 0 THEN
      COMMIT;
      SELECT CONCAT('  ... ', i, ' / 5000 shipments') AS progress;
    END IF;

    SET i = i + 1;
  END WHILE;

  COMMIT;
END//

DELIMITER ;

CALL seed_bulk_data();
DROP PROCEDURE IF EXISTS seed_bulk_data;

SET foreign_key_checks = 1;
SET unique_checks = 1;
SET autocommit = 1;

-- partner_accounts (1) — 포털 데모 계정, bcrypt(cost 12). 평문은 accounts-registry.md §4 (D-47)
INSERT INTO partner_accounts (login_id, password_hash, partner_id) VALUES
  ('partner001', '$2a$12$Zrrj/c5WSJ91hNIkBOsCseFUW4x09sPcb0CG5E/Aq.IYpgE/gahPm', 1);
SQL
echo "  Bulk data generation complete (+1 partner account)."

# ==============================================
# Step 4: Database accounts
# ==============================================
echo "[4/6] Creating database accounts..."
mysql <<'SQL'
-- webapp_user: web EC2 — employees SELECT is intentional over-permission
-- (포털은 v_partner_manager만 사용. employees는 뷰 전환 후 회수 누락 권한, D-47)
CREATE USER IF NOT EXISTS 'webapp_user'@'%' IDENTIFIED BY 'W3bApp2025!';
GRANT SELECT ON skylogis_db.shipments         TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.shipment_events   TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.partners          TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.partner_contacts  TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.logistics_centers TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.employees         TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.portal_downloads  TO 'webapp_user'@'%';
GRANT SELECT ON skylogis_db.v_partner_manager TO 'webapp_user'@'%';
-- partner_accounts(파트너 로그인 자격증명)는 webapp_user에 부여하지 않는다.
-- shipment_recipients/customer_api 패턴과 동일하게 API 서버 전용 계정으로만 접근 (D-52)

-- customer_api: API server only — 고객 수취인 조회 전담
CREATE USER IF NOT EXISTS 'customer_api'@'10.20.30.30' IDENTIFIED BY 'CustApi#2025';
GRANT SELECT ON skylogis_db.shipment_recipients TO 'customer_api'@'10.20.30.30';

-- partner_api: API server only — 파트너 로그인 인증 전담 (D-52, shipment_recipients 격리와 동일 패턴)
CREATE USER IF NOT EXISTS 'partner_api'@'10.20.30.30' IDENTIFIED BY 'PartApi#2026';
GRANT SELECT ON skylogis_db.partner_accounts TO 'partner_api'@'10.20.30.30';
GRANT UPDATE (failed_count, locked, last_login_at) ON skylogis_db.partner_accounts TO 'partner_api'@'10.20.30.30';

-- backup_admin: DC svc_backup — ALL PRIVILEGES is intentional over-permission
CREATE USER IF NOT EXISTS 'backup_admin'@'10.20.30.10' IDENTIFIED BY 'Backup@Sky2026!';
GRANT ALL PRIVILEGES ON skylogis_db.* TO 'backup_admin'@'10.20.30.10';

FLUSH PRIVILEGES;
SQL
echo "  4 accounts created (webapp_user, customer_api, partner_api, backup_admin)."

# ==============================================
# Step 5: UFW firewall rules
# ==============================================
echo "[5/6] Configuring UFW firewall..."
ufw allow from 10.20.30.10 to any port 22 proto tcp comment 'DC SSH mgmt'
ufw allow from 10.30.20.10 to any port 3306 proto tcp comment 'Web EC2 -> MySQL'
ufw allow from 10.20.30.30 to any port 3306 proto tcp comment 'API server -> MySQL'
ufw allow from 10.20.30.10 to any port 3306 proto tcp comment 'DC svc_backup -> MySQL'
ufw default deny incoming
ufw --force enable
echo "  UFW configured (SSH from DC, MySQL from EC2/API/DC)."

# ==============================================
# Step 6: Quick row count check
# ==============================================
echo "[6/6] Quick verification..."
echo ""
mysql "$DB" -e "
SELECT 'partners'            AS tbl, COUNT(*) AS cnt FROM partners
UNION ALL SELECT 'partner_contacts',   COUNT(*) FROM partner_contacts
UNION ALL SELECT 'logistics_centers',  COUNT(*) FROM logistics_centers
UNION ALL SELECT 'shipments',          COUNT(*) FROM shipments
UNION ALL SELECT 'shipment_recipients',COUNT(*) FROM shipment_recipients
UNION ALL SELECT 'shipment_events',    COUNT(*) FROM shipment_events
UNION ALL SELECT 'portal_downloads',   COUNT(*) FROM portal_downloads
UNION ALL SELECT 'employees',          COUNT(*) FROM employees
UNION ALL SELECT 'partner_accounts',   COUNT(*) FROM partner_accounts;
"

echo ""
echo "=============================================="
echo " Setup complete!"
echo " Detailed verify: mysql $DB < $SCRIPT_DIR/verify.sql"
echo "=============================================="

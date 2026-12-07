-- skylogis_db-schema.sql
-- Sky Logis DB schema: 8 tables
-- Target: MariaDB 10.11.14 / Ubuntu 24.04 (SKY-DB01)

CREATE DATABASE IF NOT EXISTS skylogis_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE skylogis_db;

-- -------------------------------------------------------
-- 1. partners (200)
-- -------------------------------------------------------
CREATE TABLE partners (
  partner_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  partner_code    VARCHAR(20)  NOT NULL UNIQUE,
  partner_name    VARCHAR(100) NOT NULL,
  partner_type    ENUM('SHIPPER','CARRIER','BROKER') NOT NULL,
  contract_status ENUM('ACTIVE','SUSPENDED','TERMINATED') NOT NULL DEFAULT 'ACTIVE',
  contracted_at   DATE NOT NULL,
  assigned_employee_no VARCHAR(10)   -- 담당 물류운영팀 직원. FK는 employees 생성 후 파일 끝에서 추가
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 2. partner_contacts (300)
-- -------------------------------------------------------
CREATE TABLE partner_contacts (
  contact_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  partner_id   INT UNSIGNED NOT NULL,
  contact_name VARCHAR(50)  NOT NULL,
  department   VARCHAR(50),
  email        VARCHAR(100) NOT NULL,
  phone        VARCHAR(30)  NOT NULL,
  is_primary   TINYINT(1)   NOT NULL DEFAULT 0,
  FOREIGN KEY (partner_id) REFERENCES partners(partner_id)
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 3. logistics_centers (2)
-- -------------------------------------------------------
CREATE TABLE logistics_centers (
  center_id    INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  center_code  VARCHAR(10)  NOT NULL UNIQUE,
  center_name  VARCHAR(100) NOT NULL,
  region       VARCHAR(50)  NOT NULL
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 4. shipments (5,000)
-- -------------------------------------------------------
CREATE TABLE shipments (
  shipment_id      INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  tracking_no      VARCHAR(30)  NOT NULL UNIQUE,
  partner_id       INT UNSIGNED NOT NULL,
  origin_center_id INT UNSIGNED NOT NULL,
  service_type     ENUM('STANDARD','EXPRESS','ECONOMY') NOT NULL,
  current_status   ENUM('ACCEPTED','PICKUP_DONE','HUB_ARRIVAL',
                        'HUB_DEPARTURE','OUT_FOR_DELIVERY','DELIVERED') NOT NULL,
  accepted_at      DATETIME NOT NULL,
  delivered_at     DATETIME,
  FOREIGN KEY (partner_id)       REFERENCES partners(partner_id),
  FOREIGN KEY (origin_center_id) REFERENCES logistics_centers(center_id)
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 5. shipment_recipients (5,000) — PII, exfil target
-- -------------------------------------------------------
CREATE TABLE shipment_recipients (
  shipment_id     INT UNSIGNED PRIMARY KEY,
  recipient_name  VARCHAR(50)  NOT NULL,
  recipient_phone VARCHAR(30)  NOT NULL,
  postal_code     VARCHAR(10)  NOT NULL,
  address_line1   VARCHAR(200) NOT NULL,
  address_line2   VARCHAR(200),
  delivery_note   VARCHAR(200),
  FOREIGN KEY (shipment_id) REFERENCES shipments(shipment_id)
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 6. shipment_events (26,250)
-- -------------------------------------------------------
CREATE TABLE shipment_events (
  event_id     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  shipment_id  INT UNSIGNED NOT NULL,
  event_seq    TINYINT UNSIGNED NOT NULL,
  event_status ENUM('ACCEPTED','PICKUP_DONE','HUB_ARRIVAL',
                    'HUB_DEPARTURE','OUT_FOR_DELIVERY','DELIVERED') NOT NULL,
  event_at     DATETIME NOT NULL,
  center_id    INT UNSIGNED,
  FOREIGN KEY (shipment_id) REFERENCES shipments(shipment_id),
  FOREIGN KEY (center_id)   REFERENCES logistics_centers(center_id)
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 7. portal_downloads (1)
-- -------------------------------------------------------
CREATE TABLE portal_downloads (
  download_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  file_name     VARCHAR(100) NOT NULL,
  version       VARCHAR(10)  NOT NULL,
  relative_path VARCHAR(200) NOT NULL,
  sha256        CHAR(64),
  published_at  DATETIME NOT NULL,
  is_current    TINYINT(1) NOT NULL DEFAULT 1
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- 8. employees (20) — stage-1 recon target
-- -------------------------------------------------------
CREATE TABLE employees (
  employee_no   VARCHAR(10)  PRIMARY KEY,
  employee_name VARCHAR(50)  NOT NULL,
  department    VARCHAR(50)  NOT NULL,
  work_email    VARCHAR(100) NOT NULL UNIQUE,
  extension_no  VARCHAR(10)  NOT NULL
) ENGINE=InnoDB;

-- -------------------------------------------------------
-- FK: partners.assigned_employee_no -> employees.employee_no
-- employees 생성 뒤에 추가한다 (partners가 먼저 생성되므로 inline 불가).
-- 거래처 화면에 담당자 정보를 표시하기 위한 참조 → webapp_user의 employees SELECT 정당화.
-- -------------------------------------------------------
ALTER TABLE partners
  ADD CONSTRAINT fk_emp
  FOREIGN KEY (assigned_employee_no) REFERENCES employees(employee_no);

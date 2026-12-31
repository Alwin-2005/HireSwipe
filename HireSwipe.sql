-- =====================================================================
--  HireSwipe  -  experimental database schema (MySQL 8 / MariaDB 10.4+)
--  Import with phpMyAdmin: Import tab > choose this file > Go.
--  Contains: tables, keys, validations (CHECKs + triggers), dummy data.
--  Demo password for every dummy account: Hire@123 (stored as bcrypt).
--  Demo logins:  employee  priya.mehta@example.com / 9824010001
--                employer  hr@kirantextiles.example / 9898100001
-- =====================================================================


USE student;

-- Local access for the PHP app (run as root if your import user cannot create users):
-- CREATE USER IF NOT EXISTS 'student'@'localhost' IDENTIFIED BY 'change_me';
-- GRANT SELECT, INSERT, UPDATE, DELETE ON HireSwipe.* TO 'student'@'localhost';

SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS notifications, notification_preferences, interviews, employer_decisions,
                     job_applications, job_requests, jobs, employer_profiles, employee_profiles,
                     otp_codes, users, industries;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- Lookup: industries (the 14 values used by both registration forms)
-- ---------------------------------------------------------------------
CREATE TABLE industries (
  id   TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
  name VARCHAR(60) NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_industries_name (name)
) ENGINE=InnoDB;

INSERT INTO industries (id, name) VALUES
 (1,'Information Technology'),(2,'Finance'),(3,'Healthcare'),(4,'Education'),(5,'Manufacturing'),
 (6,'Marketing'),(7,'Sales'),(8,'Design'),(9,'Logistics'),(10,'Retail'),(11,'Hospitality'),
 (12,'Human Resources'),(13,'Real Estate'),(14,'Media & Entertainment');

-- ---------------------------------------------------------------------
-- Accounts. One row per login. Sign in with email OR phone + password.
-- The role (employee / employer) is chosen at registration.
-- ---------------------------------------------------------------------
CREATE TABLE users (
  id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
  email          VARCHAR(190) NOT NULL,
  phone          CHAR(10)     NOT NULL,                  -- 10-digit mobile number, digits only
  password_hash  VARCHAR(255) NOT NULL,                  -- password_hash() output, never plain text
  role           ENUM('employee','employer') NOT NULL,
  email_verified TINYINT(1)   NOT NULL DEFAULT 0,
  phone_verified TINYINT(1)   NOT NULL DEFAULT 0,
  is_active      TINYINT(1)   NOT NULL DEFAULT 1,
  last_login_at  DATETIME     NULL,
  created_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_users_email (email),
  UNIQUE KEY uq_users_phone (phone),
  UNIQUE KEY uq_users_id_role (id, role),                -- lets profile tables pin the role
  CONSTRAINT chk_users_email CHECK (email REGEXP '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}$'),
  CONSTRAINT chk_users_phone CHECK (phone REGEXP '^[0-9]{10}$')
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- One-time passwords (dummy OTPs for now: store any 6-digit code, e.g. 123456)
-- ---------------------------------------------------------------------
CREATE TABLE otp_codes (
  id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id     INT UNSIGNED NULL,                         -- NULL while the person is still registering
  identifier  VARCHAR(190) NOT NULL,                     -- the email or phone the code was sent to
  channel     ENUM('email','phone') NOT NULL,
  purpose     ENUM('register','login','reset') NOT NULL,
  code        VARCHAR(64)  NOT NULL,                     -- dummy code now; store a hash once real
  attempts    TINYINT UNSIGNED NOT NULL DEFAULT 0,
  expires_at  DATETIME NOT NULL,
  consumed_at DATETIME NULL,
  created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_otp_lookup (identifier, purpose, expires_at),
  CONSTRAINT fk_otp_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT chk_otp_attempts CHECK (attempts <= 5)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Employee profile (register-employee.php / profile.php)
-- ---------------------------------------------------------------------
CREATE TABLE employee_profiles (
  user_id          INT UNSIGNED NOT NULL,
  role             ENUM('employee','employer') NOT NULL DEFAULT 'employee',
  full_name        VARCHAR(100) NOT NULL,
  image_path       VARCHAR(255) NULL,                    -- NULL = app shows a generated initials avatar
  experience_years TINYINT UNSIGNED NOT NULL,            -- whole years, 0 = Fresher
  expected_salary  INT UNSIGNED NOT NULL,                -- yearly, in INR
  gender           ENUM('Female','Male','Other') NOT NULL,
  dob              DATE NOT NULL,                        -- 18+ enforced by trigger below
  industry_id      TINYINT UNSIGNED NOT NULL,
  job_type         ENUM('Full-time','Part-time','Contract','Internship','Freelance') NOT NULL,
  location         VARCHAR(80) NOT NULL,
  created_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id),
  KEY idx_emp_industry (industry_id),
  KEY idx_emp_location (location),
  CONSTRAINT fk_emp_user     FOREIGN KEY (user_id, role) REFERENCES users (id, role) ON DELETE CASCADE,
  CONSTRAINT fk_emp_industry FOREIGN KEY (industry_id) REFERENCES industries (id),
  CONSTRAINT chk_emp_role    CHECK (role = 'employee'),
  CONSTRAINT chk_emp_name    CHECK (CHAR_LENGTH(TRIM(full_name)) >= 2),
  CONSTRAINT chk_emp_exp     CHECK (experience_years BETWEEN 0 AND 50),
  CONSTRAINT chk_emp_salary  CHECK (expected_salary >= 1),
  CONSTRAINT chk_emp_loc     CHECK (CHAR_LENGTH(TRIM(location)) >= 1)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Employer profile (register-employer.php / profile.php)
-- ---------------------------------------------------------------------
CREATE TABLE employer_profiles (
  user_id      INT UNSIGNED NOT NULL,
  role         ENUM('employee','employer') NOT NULL DEFAULT 'employer',
  logo_path    VARCHAR(255) NULL,                        -- NULL = app shows a generated logo
  details      VARCHAR(150) NOT NULL,                    -- "Name, role at Company" as typed on the form
  company_name VARCHAR(100) NOT NULL,
  company_size ENUM('1-10','11-50','51-200','201-500','501-1000','1000+') NOT NULL,
  industry_id  TINYINT UNSIGNED NOT NULL,
  about        VARCHAR(500) NOT NULL,
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id),
  KEY idx_emr_industry (industry_id),
  KEY idx_emr_company (company_name),
  CONSTRAINT fk_emr_user     FOREIGN KEY (user_id, role) REFERENCES users (id, role) ON DELETE CASCADE,
  CONSTRAINT fk_emr_industry FOREIGN KEY (industry_id) REFERENCES industries (id),
  CONSTRAINT chk_emr_role    CHECK (role = 'employer'),
  CONSTRAINT chk_emr_details CHECK (CHAR_LENGTH(details) >= 5),
  CONSTRAINT chk_emr_company CHECK (CHAR_LENGTH(TRIM(company_name)) >= 2),
  CONSTRAINT chk_emr_about   CHECK (CHAR_LENGTH(about) >= 20)
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Jobs posted by employers (post-job.php)
-- ---------------------------------------------------------------------
CREATE TABLE jobs (
  id               INT UNSIGNED NOT NULL AUTO_INCREMENT,
  employer_id      INT UNSIGNED NOT NULL,
  title            VARCHAR(100) NOT NULL,
  company_name     VARCHAR(100) NOT NULL,
  employment_type  ENUM('Permanent','Contract','Temporary','Internship','Freelance') NOT NULL,
  experience_range ENUM('Fresher','1-3 years','3-5 years','5-10 years','10+ years') NOT NULL,
  salary_lpa       DECIMAL(5,1) NOT NULL,                -- lakhs per annum, e.g. 6.5
  location         VARCHAR(120) NOT NULL,
  latitude         DECIMAL(9,6) NULL,                    -- optional map pin
  longitude        DECIMAL(9,6) NULL,
  job_type         ENUM('Full-time','Part-time') NOT NULL,
  workplace        ENUM('On-site','Hybrid','Remote') NOT NULL,
  industry_id      TINYINT UNSIGNED NULL,
  status           ENUM('open','closed') NOT NULL DEFAULT 'open',
  views_count      INT UNSIGNED NOT NULL DEFAULT 0,
  created_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_jobs_employer (employer_id),
  KEY idx_jobs_search (status, location, industry_id),
  KEY idx_jobs_title (title),
  CONSTRAINT fk_jobs_employer FOREIGN KEY (employer_id) REFERENCES employer_profiles (user_id) ON DELETE CASCADE,
  CONSTRAINT fk_jobs_industry FOREIGN KEY (industry_id) REFERENCES industries (id) ON DELETE SET NULL,
  CONSTRAINT chk_jobs_title   CHECK (CHAR_LENGTH(title) >= 3),
  CONSTRAINT chk_jobs_company CHECK (CHAR_LENGTH(company_name) >= 2),
  CONSTRAINT chk_jobs_salary  CHECK (salary_lpa BETWEEN 0.1 AND 500),
  CONSTRAINT chk_jobs_loc     CHECK (CHAR_LENGTH(location) >= 2),
  CONSTRAINT chk_jobs_lat     CHECK (latitude  IS NULL OR latitude  BETWEEN -90  AND 90),
  CONSTRAINT chk_jobs_lng     CHECK (longitude IS NULL OR longitude BETWEEN -180 AND 180),
  CONSTRAINT chk_jobs_pin     CHECK ((latitude IS NULL) = (longitude IS NULL))
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Company requests: an employer sends a job to an employee. The employee
-- swipes right (accepted) or left (rejected) on employee-home.php.
-- ---------------------------------------------------------------------
CREATE TABLE job_requests (
  id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
  job_id      INT UNSIGNED NOT NULL,
  employee_id INT UNSIGNED NOT NULL,
  status      ENUM('pending','accepted','rejected') NOT NULL DEFAULT 'pending',
  sent_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  decided_at  DATETIME NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_request (job_id, employee_id),
  KEY idx_request_employee (employee_id, status),
  CONSTRAINT fk_req_job      FOREIGN KEY (job_id)      REFERENCES jobs (id) ON DELETE CASCADE,
  CONSTRAINT fk_req_employee FOREIGN KEY (employee_id) REFERENCES employee_profiles (user_id) ON DELETE CASCADE,
  CONSTRAINT chk_req_decided CHECK ((status = 'pending') = (decided_at IS NULL))
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Applications: an employee applies from Job Search (applied-jobs.php)
-- ---------------------------------------------------------------------
CREATE TABLE job_applications (
  id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
  job_id      INT UNSIGNED NOT NULL,
  employee_id INT UNSIGNED NOT NULL,
  status      ENUM('applied','accepted','rejected','withdrawn') NOT NULL DEFAULT 'applied',
  applied_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_application (job_id, employee_id),      -- cannot apply twice
  KEY idx_app_employee (employee_id, applied_at),
  CONSTRAINT fk_app_job      FOREIGN KEY (job_id)      REFERENCES jobs (id) ON DELETE CASCADE,
  CONSTRAINT fk_app_employee FOREIGN KEY (employee_id) REFERENCES employee_profiles (user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Employer swipes on employees (employer-home.php): right = accepted
-- (moves to Interview), left = rejected. One decision per pair.
-- ---------------------------------------------------------------------
CREATE TABLE employer_decisions (
  id          INT UNSIGNED NOT NULL AUTO_INCREMENT,
  employer_id INT UNSIGNED NOT NULL,
  employee_id INT UNSIGNED NOT NULL,
  decision    ENUM('accepted','rejected') NOT NULL,
  decided_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_decision (employer_id, employee_id),
  KEY idx_decision_employee (employee_id),
  CONSTRAINT fk_dec_employer FOREIGN KEY (employer_id) REFERENCES employer_profiles (user_id) ON DELETE CASCADE,
  CONSTRAINT fk_dec_employee FOREIGN KEY (employee_id) REFERENCES employee_profiles (user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Interviews (interview.php). Shared by both roles; the four tabs are
-- derived: unscheduled / scheduled today / scheduled later / done.
-- job_id is NULL when the interview came from an employer swiping on a
-- profile rather than from a specific job.
-- ---------------------------------------------------------------------
CREATE TABLE interviews (
  id             INT UNSIGNED NOT NULL AUTO_INCREMENT,
  employer_id    INT UNSIGNED NOT NULL,
  employee_id    INT UNSIGNED NOT NULL,
  job_id         INT UNSIGNED NULL,
  job_key        INT UNSIGNED AS (IFNULL(job_id, 0)) STORED,   -- makes NULL job_id usable in a unique key
  source         ENUM('request','application','employer_swipe') NOT NULL,
  status         ENUM('unscheduled','scheduled','done','cancelled') NOT NULL DEFAULT 'unscheduled',
  interview_date DATE NULL,
  interview_time TIME NULL,
  completed_at   DATETIME NULL,
  created_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_interview (employer_id, employee_id, job_key),
  KEY idx_iv_employee (employee_id, status, interview_date),
  KEY idx_iv_employer (employer_id, status, interview_date),
  CONSTRAINT fk_iv_employer FOREIGN KEY (employer_id) REFERENCES employer_profiles (user_id) ON DELETE CASCADE,
  CONSTRAINT fk_iv_employee FOREIGN KEY (employee_id) REFERENCES employee_profiles (user_id) ON DELETE CASCADE,
  CONSTRAINT fk_iv_job      FOREIGN KEY (job_id)      REFERENCES jobs (id) ON DELETE RESTRICT,   -- close a job instead of deleting it
  CONSTRAINT chk_iv_schedule CHECK (
        (status = 'unscheduled' AND interview_date IS NULL AND interview_time IS NULL)
     OR (status IN ('scheduled','done','cancelled') AND interview_date IS NOT NULL AND interview_time IS NOT NULL)),
  CONSTRAINT chk_iv_done CHECK ((status = 'done') = (completed_at IS NOT NULL))
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Notification settings (profile.php) and the bell inbox
-- ---------------------------------------------------------------------
CREATE TABLE notification_preferences (
  user_id INT UNSIGNED NOT NULL,
  type    ENUM('profiles','jobs','interviews','requests','updates') NOT NULL,
  enabled TINYINT(1) NOT NULL DEFAULT 1,
  PRIMARY KEY (user_id, type),
  CONSTRAINT fk_np_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE notifications (
  id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id    INT UNSIGNED NOT NULL,
  type       ENUM('profiles','jobs','interviews','requests','updates') NOT NULL,
  message    VARCHAR(255) NOT NULL,
  read_at    DATETIME NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_notif_user (user_id, read_at, created_at),
  CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- Triggers for rules a CHECK cannot express (they depend on today's date
-- or on another table). phpMyAdmin handles the DELIMITER lines on import.
-- ---------------------------------------------------------------------
DELIMITER $$

CREATE TRIGGER trg_emp_adult_ins BEFORE INSERT ON employee_profiles FOR EACH ROW
BEGIN
  IF NEW.dob > DATE_SUB(CURDATE(), INTERVAL 18 YEAR) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'You must be at least 18 years old.';
  END IF;
END$$

CREATE TRIGGER trg_emp_adult_upd BEFORE UPDATE ON employee_profiles FOR EACH ROW
BEGIN
  IF NEW.dob > DATE_SUB(CURDATE(), INTERVAL 18 YEAR) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'You must be at least 18 years old.';
  END IF;
END$$

-- A job must be sent to / applied for only while it is open
CREATE TRIGGER trg_req_open BEFORE INSERT ON job_requests FOR EACH ROW
BEGIN
  IF (SELECT status FROM jobs WHERE id = NEW.job_id) <> 'open' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This job is closed.';
  END IF;
END$$

CREATE TRIGGER trg_app_open BEFORE INSERT ON job_applications FOR EACH ROW
BEGIN
  IF (SELECT status FROM jobs WHERE id = NEW.job_id) <> 'open' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This job is closed.';
  END IF;
END$$

-- An interview that names a job must be with that job's employer
CREATE TRIGGER trg_iv_job_ins BEFORE INSERT ON interviews FOR EACH ROW
BEGIN
  IF NEW.job_id IS NOT NULL AND
     (SELECT employer_id FROM jobs WHERE id = NEW.job_id) <> NEW.employer_id THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Job does not belong to this employer.';
  END IF;
END$$

DELIMITER ;

-- =====================================================================
--  DUMMY DATA (mirrors includes/data.php of the prototype)
-- =====================================================================

-- Users: 1-24 employees, 25-48 employers
INSERT INTO users (id, email, phone, password_hash, role, email_verified, phone_verified) VALUES
(1, 'priya.mehta@example.com', '9824010001', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(2, 'rohan.desai@example.com', '9824010002', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(3, 'ananya.iyer@example.com', '9824010003', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(4, 'karan.patel@example.com', '9824010004', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(5, 'sneha.joshi@example.com', '9824010005', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(6, 'imran.shaikh@example.com', '9824010006', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(7, 'neha.kapoor@example.com', '9824010007', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(8, 'vikram.rao@example.com', '9824010008', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(9, 'divya.nair@example.com', '9824010009', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(10, 'arjun.singh@example.com', '9824010010', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(11, 'meera.shah@example.com', '9824010011', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(12, 'harsh.trivedi@example.com', '9824010012', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(13, 'pooja.bansal@example.com', '9824010013', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(14, 'sahil.khan@example.com', '9824010014', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(15, 'tanvi.pillai@example.com', '9824010015', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(16, 'devansh.gupta@example.com', '9824010016', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(17, 'riya.sharma@example.com', '9824010017', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(18, 'manish.chauhan@example.com', '9824010018', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(19, 'aisha.khan@example.com', '9824010019', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(20, 'yash.modi@example.com', '9824010020', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(21, 'kavya.reddy@example.com', '9824010021', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(22, 'nikhil.verma@example.com', '9824010022', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(23, 'shreya.bhatt@example.com', '9824010023', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(24, 'rahul.menon@example.com', '9824010024', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employee', 1, 1),
(25, 'hr@kirantextiles.example', '9898100001', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(26, 'careers@brightpath.example', '9898100002', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(27, 'jobs@nimbuscloud.example', '9898100003', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(28, 'hire@saffrontable.example', '9898100004', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(29, 'people@lumenhealth.example', '9898100005', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(30, 'talent@orbitfreight.example', '9898100006', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(31, 'hello@pixelhive.example', '9898100007', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(32, 'careers@ledgerline.example', '9898100008', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(33, 'hr@harvestmart.example', '9898100009', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(34, 'jobs@quickcart.example', '9898100010', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(35, 'hr@vertexauto.example', '9898100011', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(36, 'team@mosaicmarketing.example', '9898100012', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(37, 'hire@talentbridge.example', '9898100013', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(38, 'careers@greenleafpharma.example', '9898100014', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(39, 'jobs@skylinerealty.example', '9898100015', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(40, 'hello@codecraft.example', '9898100016', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(41, 'team@urbanroots.example', '9898100017', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(42, 'hr@tribefitness.example', '9898100018', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(43, 'jobs@frameworks.example', '9898100019', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(44, 'hr@bluewave.example', '9898100020', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(45, 'careers@apexbrokers.example', '9898100021', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(46, 'hr@kindredschools.example', '9898100022', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(47, 'jobs@sparksolar.example', '9898100023', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1),
(48, 'hello@dwellinteriors.example', '9898100024', '$2y$10$ocID/548kIYYOafkGlRIS.cBxzfnVMEQBDsMJWmCAAhAYc/e3vEf2', 'employer', 1, 1);

INSERT INTO employee_profiles (user_id, full_name, experience_years, expected_salary, gender, dob, industry_id, job_type, location) VALUES
(1, 'Priya Mehta', 5, 900000, 'Female', '1996-03-14', 1, 'Full-time', 'Ahmedabad'),
(2, 'Rohan Desai', 2, 450000, 'Male', '1999-07-22', 6, 'Full-time', 'Surat'),
(3, 'Ananya Iyer', 8, 1800000, 'Female', '1992-11-05', 2, 'Full-time', 'Mumbai'),
(4, 'Karan Patel', 0, 240000, 'Male', '2002-01-30', 1, 'Internship', 'Vadodara'),
(5, 'Sneha Joshi', 4, 650000, 'Female', '1997-09-18', 3, 'Full-time', 'Pune'),
(6, 'Imran Shaikh', 6, 720000, 'Male', '1994-05-09', 5, 'Contract', 'Rajkot'),
(7, 'Neha Kapoor', 3, 520000, 'Female', '1998-12-27', 4, 'Part-time', 'Delhi'),
(8, 'Vikram Rao', 10, 2400000, 'Male', '1990-02-11', 1, 'Full-time', 'Bengaluru'),
(9, 'Divya Nair', 1, 300000, 'Female', '2001-04-03', 8, 'Freelance', 'Kochi'),
(10, 'Arjun Singh', 7, 1100000, 'Male', '1993-08-21', 9, 'Full-time', 'Gurugram'),
(11, 'Meera Shah', 12, 2800000, 'Female', '1988-06-15', 10, 'Full-time', 'Ahmedabad'),
(12, 'Harsh Trivedi', 2, 380000, 'Male', '2000-10-08', 7, 'Full-time', 'Gandhinagar'),
(13, 'Pooja Bansal', 5, 840000, 'Female', '1995-01-25', 12, 'Full-time', 'Jaipur'),
(14, 'Sahil Khan', 3, 480000, 'Male', '1999-03-19', 11, 'Full-time', 'Goa'),
(15, 'Tanvi Pillai', 9, 1500000, 'Female', '1991-07-30', 3, 'Contract', 'Chennai'),
(16, 'Devansh Gupta', 0, 220000, 'Male', '2003-05-12', 6, 'Internship', 'Indore'),
(17, 'Riya Sharma', 6, 960000, 'Female', '1994-09-02', 8, 'Full-time', 'Hyderabad'),
(18, 'Manish Chauhan', 15, 3200000, 'Male', '1985-12-01', 5, 'Full-time', 'Nashik'),
(19, 'Aisha Khan', 4, 600000, 'Female', '1997-02-16', 4, 'Full-time', 'Lucknow'),
(20, 'Yash Modi', 1, 280000, 'Male', '2001-11-23', 7, 'Part-time', 'Ahmedabad'),
(21, 'Kavya Reddy', 7, 1300000, 'Female', '1993-04-28', 2, 'Full-time', 'Hyderabad'),
(22, 'Nikhil Verma', 3, 540000, 'Male', '1998-08-06', 9, 'Contract', 'Kolkata'),
(23, 'Shreya Bhatt', 2, 400000, 'Female', '2000-06-20', 11, 'Part-time', 'Udaipur'),
(24, 'Rahul Menon', 11, 2100000, 'Male', '1989-10-13', 1, 'Freelance', 'Thiruvananthapuram');

INSERT INTO employer_profiles (user_id, details, company_name, company_size, industry_id, about) VALUES
(25, 'Meera Shah, HR Head at Kiran Textiles', 'Kiran Textiles', '201-500', 5, 'Family-run textile mill supplying fabric to export houses across India and the Gulf.'),
(26, 'Anil Verma, Director at Brightpath Learning', 'Brightpath Learning', '51-200', 4, 'Tutoring and test-prep centres for classes 8 to 12, with in-person and online batches.'),
(27, 'Sara Dsouza, Talent Lead at Nimbus Cloudworks', 'Nimbus Cloudworks', '51-200', 1, 'Cloud migration and managed hosting for mid-sized businesses. Small teams, direct client work.'),
(28, 'Rajiv Malhotra, GM at Saffron Table Hotels', 'Saffron Table Hotels', '501-1000', 11, 'A chain of business hotels and banquet halls in eleven cities, known for regional menus.'),
(29, 'Dr. Farah Ansari, COO at Lumen Health Clinics', 'Lumen Health Clinics', '201-500', 3, 'Neighbourhood clinics offering consultations, diagnostics and day-care procedures.'),
(30, 'Gaurav Jain, VP People at Orbit Freight', 'Orbit Freight', '1000+', 9, 'Road and rail freight network with warehousing hubs along the western corridor.'),
(31, 'Isha Kulkarni, Founder at Pixelhive Studio', 'Pixelhive Studio', '11-50', 8, 'Brand identity, packaging and product design studio working with D2C companies.'),
(32, 'Prakash Nair, Partner at Ledgerline Advisors', 'Ledgerline Advisors', '11-50', 2, 'Tax, audit and virtual CFO services for startups and family businesses.'),
(33, 'Lata Pawar, HR Manager at Harvest Mart', 'Harvest Mart', '501-1000', 10, 'Supermarket group with 60 stores selling groceries, home essentials and fresh produce.'),
(34, 'Dev Malik, Head of Hiring at Quickcart Commerce', 'Quickcart Commerce', '201-500', 10, 'Online marketplace for home and kitchen products with next-day delivery in major cities.'),
(35, 'Suresh Iyer, Plant HR at Vertex Auto Components', 'Vertex Auto Components', '1000+', 5, 'Precision parts supplier to two-wheeler and passenger-vehicle makers.'),
(36, 'Tanya Bose, Co-founder at Mosaic Marketing', 'Mosaic Marketing', '11-50', 6, 'Performance marketing and content agency for consumer brands.'),
(37, 'Nilesh Parmar, Recruiter at Talentbridge Staffing', 'Talentbridge Staffing', '51-200', 12, 'Staffing partner placing temporary and permanent talent in factories and offices.'),
(38, 'Dr. Anjali Rao, HR Head at Greenleaf Pharma', 'Greenleaf Pharma', '501-1000', 3, 'Generic medicines maker with two manufacturing units and a growing export business.'),
(39, 'Vishal Thakkar, Sales Director at Skyline Realty', 'Skyline Realty', '51-200', 13, 'Residential and commercial developer with projects in Ahmedabad and Gandhinagar.'),
(40, 'Ritu Sen, Founder at Codecraft Labs', 'Codecraft Labs', '1-10', 1, 'Tiny product team building scheduling software for salons and clinics.'),
(41, 'Aman Sethi, Owner at Urban Roots Cafe', 'Urban Roots Cafe', '1-10', 11, 'Independent cafe and bakery with a busy weekend crowd and a small catering arm.'),
(42, 'Komal Desai, Operations Head at Tribe Fitness', 'Tribe Fitness', '51-200', 3, 'Gyms and wellness studios offering strength training, yoga and physiotherapy.'),
(43, 'Sameer Qureshi, Producer at Frameworks Media', 'Frameworks Media', '51-200', 14, 'Production house making web series, ads and corporate films.'),
(44, 'Harini Krishnan, People Partner at Bluewave Logistics', 'Bluewave Logistics', '201-500', 9, 'Last-mile delivery and cold-chain operator serving food and pharma clients.'),
(45, 'Mohit Agarwal, Branch Head at Apex Insurance Brokers', 'Apex Insurance Brokers', '51-200', 2, 'Independent insurance brokerage covering health, motor and commercial policies.'),
(46, 'Sunita Rao, Principal at Kindred Schools', 'Kindred Schools', '201-500', 4, 'Group of five CBSE schools focused on activity-based learning.'),
(47, 'Chirag Shah, Plant Manager at Spark Solar', 'Spark Solar', '51-200', 5, 'Assembles rooftop solar panels and inverters for homes and small factories.'),
(48, 'Pallavi Joshi, Design Head at Dwell Interiors', 'Dwell Interiors', '11-50', 8, 'Interior design and execution studio for apartments and boutique offices.');

INSERT INTO jobs (id, employer_id, title, company_name, employment_type, experience_range, salary_lpa, location, job_type, workplace, industry_id) VALUES
(1, 25, 'Production Supervisor', 'Kiran Textiles', 'Permanent', '5-10 years', 6, 'Surat', 'Full-time', 'On-site', 5),
(2, 26, 'Maths Teacher, Grades 8 to 10', 'Brightpath Learning', 'Permanent', '1-3 years', 4.5, 'Ahmedabad', 'Full-time', 'On-site', 4),
(3, 27, 'Cloud Support Engineer', 'Nimbus Cloudworks', 'Permanent', '1-3 years', 7, 'Pune', 'Full-time', 'Hybrid', 1),
(4, 28, 'Banquet Manager', 'Saffron Table Hotels', 'Permanent', '5-10 years', 8, 'Mumbai', 'Full-time', 'On-site', 11),
(5, 29, 'Staff Nurse', 'Lumen Health Clinics', 'Permanent', '1-3 years', 3.6, 'Vadodara', 'Full-time', 'On-site', 3),
(6, 30, 'Fleet Operations Executive', 'Orbit Freight', 'Permanent', '3-5 years', 5.5, 'Gurugram', 'Full-time', 'On-site', 9),
(7, 31, 'UI Designer', 'Pixelhive Studio', 'Contract', '1-3 years', 6, 'Bengaluru', 'Full-time', 'Remote', 8),
(8, 32, 'Tax Associate', 'Ledgerline Advisors', 'Permanent', 'Fresher', 3, 'Ahmedabad', 'Full-time', 'Hybrid', 2),
(9, 33, 'Store Manager', 'Harvest Mart', 'Permanent', '5-10 years', 7.5, 'Rajkot', 'Full-time', 'On-site', 10),
(10, 34, 'Category Analyst', 'Quickcart Commerce', 'Permanent', '3-5 years', 9, 'Bengaluru', 'Full-time', 'Hybrid', 10),
(11, 35, 'CNC Machine Operator', 'Vertex Auto Components', 'Permanent', '1-3 years', 3.2, 'Pune', 'Full-time', 'On-site', 5),
(12, 36, 'Content Writer', 'Mosaic Marketing', 'Freelance', '1-3 years', 4, 'Delhi', 'Part-time', 'Remote', 6),
(13, 37, 'Recruitment Executive', 'Talentbridge Staffing', 'Permanent', '1-3 years', 3.8, 'Jaipur', 'Full-time', 'On-site', 12),
(14, 38, 'Quality Control Analyst', 'Greenleaf Pharma', 'Permanent', '3-5 years', 5, 'Hyderabad', 'Full-time', 'On-site', 3),
(15, 39, 'Sales Executive', 'Skyline Realty', 'Permanent', '1-3 years', 4.2, 'Gandhinagar', 'Full-time', 'On-site', 13),
(16, 40, 'Frontend Developer', 'Codecraft Labs', 'Permanent', '3-5 years', 12, 'Kochi', 'Full-time', 'Remote', 1),
(17, 41, 'Barista', 'Urban Roots Cafe', 'Permanent', 'Fresher', 2.4, 'Indore', 'Part-time', 'On-site', 11),
(18, 42, 'Yoga Instructor', 'Tribe Fitness', 'Contract', '1-3 years', 3, 'Chennai', 'Part-time', 'On-site', 3),
(19, 43, 'Video Editor', 'Frameworks Media', 'Contract', '3-5 years', 6.5, 'Mumbai', 'Full-time', 'Hybrid', 14),
(20, 44, 'Delivery Hub Manager', 'Bluewave Logistics', 'Permanent', '5-10 years', 8.5, 'Hyderabad', 'Full-time', 'On-site', 9),
(21, 25, 'Loom Operator', 'Kiran Textiles', 'Permanent', '1-3 years', 2.8, 'Surat', 'Full-time', 'On-site', 5),
(22, 25, 'Textile Quality Inspector', 'Kiran Textiles', 'Permanent', '3-5 years', 4, 'Surat', 'Full-time', 'On-site', 5),
(23, 26, 'English Teacher, Grades 6 to 8', 'Brightpath Learning', 'Permanent', '1-3 years', 4.2, 'Vadodara', 'Full-time', 'On-site', 4),
(24, 26, 'Academic Counsellor', 'Brightpath Learning', 'Permanent', 'Fresher', 3, 'Ahmedabad', 'Full-time', 'Hybrid', 4),
(25, 27, 'DevOps Engineer', 'Nimbus Cloudworks', 'Permanent', '3-5 years', 11, 'Pune', 'Full-time', 'Hybrid', 1),
(26, 27, 'Backend Developer', 'Nimbus Cloudworks', 'Permanent', '3-5 years', 13, 'Bengaluru', 'Full-time', 'Remote', 1),
(27, 27, 'QA Engineer', 'Nimbus Cloudworks', 'Permanent', '1-3 years', 6, 'Pune', 'Full-time', 'Hybrid', 1),
(28, 28, 'Front Desk Executive', 'Saffron Table Hotels', 'Permanent', 'Fresher', 2.6, 'Mumbai', 'Full-time', 'On-site', 11),
(29, 28, 'Sous Chef', 'Saffron Table Hotels', 'Permanent', '5-10 years', 6.5, 'Goa', 'Full-time', 'On-site', 11),
(30, 29, 'Lab Technician', 'Lumen Health Clinics', 'Permanent', '1-3 years', 3.4, 'Ahmedabad', 'Full-time', 'On-site', 3),
(31, 29, 'Physiotherapist', 'Lumen Health Clinics', 'Permanent', '3-5 years', 5.2, 'Surat', 'Full-time', 'On-site', 3),
(32, 30, 'Warehouse Supervisor', 'Orbit Freight', 'Permanent', '3-5 years', 5, 'Gurugram', 'Full-time', 'On-site', 9),
(33, 30, 'Customer Support Executive', 'Orbit Freight', 'Permanent', 'Fresher', 2.8, 'Delhi', 'Full-time', 'Hybrid', 9),
(34, 31, 'Packaging Designer', 'Pixelhive Studio', 'Permanent', '3-5 years', 7.5, 'Bengaluru', 'Full-time', 'Hybrid', 8),
(35, 31, 'Motion Designer', 'Pixelhive Studio', 'Contract', '1-3 years', 6, 'Mumbai', 'Full-time', 'Remote', 8),
(36, 32, 'Audit Associate', 'Ledgerline Advisors', 'Permanent', '1-3 years', 5, 'Ahmedabad', 'Full-time', 'On-site', 2),
(37, 32, 'Financial Analyst', 'Ledgerline Advisors', 'Permanent', '3-5 years', 9, 'Mumbai', 'Full-time', 'Hybrid', 2),
(38, 33, 'Inventory Executive', 'Harvest Mart', 'Permanent', '1-3 years', 3.2, 'Rajkot', 'Full-time', 'On-site', 10),
(39, 33, 'Visual Merchandiser', 'Harvest Mart', 'Permanent', '3-5 years', 4.5, 'Pune', 'Full-time', 'On-site', 10),
(40, 34, 'Customer Success Executive', 'Quickcart Commerce', 'Permanent', '1-3 years', 5, 'Bengaluru', 'Full-time', 'Remote', 10),
(41, 34, 'Supply Planner', 'Quickcart Commerce', 'Permanent', '3-5 years', 8, 'Gurugram', 'Full-time', 'Hybrid', 10),
(42, 35, 'Maintenance Engineer', 'Vertex Auto Components', 'Permanent', '3-5 years', 5.8, 'Pune', 'Full-time', 'On-site', 5),
(43, 35, 'Quality Engineer', 'Vertex Auto Components', 'Permanent', '3-5 years', 6.5, 'Chennai', 'Full-time', 'On-site', 5),
(44, 36, 'SEO Specialist', 'Mosaic Marketing', 'Permanent', '1-3 years', 5, 'Delhi', 'Full-time', 'Remote', 6),
(45, 36, 'Social Media Manager', 'Mosaic Marketing', 'Permanent', '3-5 years', 7, 'Mumbai', 'Full-time', 'Hybrid', 6),
(46, 37, 'HR Generalist', 'Talentbridge Staffing', 'Permanent', '3-5 years', 5.5, 'Jaipur', 'Full-time', 'On-site', 12),
(47, 37, 'Payroll Executive', 'Talentbridge Staffing', 'Permanent', '1-3 years', 3.6, 'Indore', 'Full-time', 'On-site', 12),
(48, 38, 'Production Chemist', 'Greenleaf Pharma', 'Permanent', '1-3 years', 4.4, 'Hyderabad', 'Full-time', 'On-site', 3),
(49, 38, 'Regulatory Affairs Executive', 'Greenleaf Pharma', 'Permanent', '3-5 years', 7.2, 'Hyderabad', 'Full-time', 'Hybrid', 3),
(50, 39, 'Property Consultant', 'Skyline Realty', 'Permanent', '1-3 years', 4, 'Ahmedabad', 'Full-time', 'On-site', 13),
(51, 39, 'Site Engineer', 'Skyline Realty', 'Permanent', '3-5 years', 6, 'Gandhinagar', 'Full-time', 'On-site', 13),
(52, 40, 'Full Stack Developer', 'Codecraft Labs', 'Permanent', '3-5 years', 14, 'Kochi', 'Full-time', 'Remote', 1),
(53, 40, 'Product Manager', 'Codecraft Labs', 'Permanent', '5-10 years', 22, 'Bengaluru', 'Full-time', 'Hybrid', 1),
(54, 41, 'Pastry Cook', 'Urban Roots Cafe', 'Permanent', '1-3 years', 3, 'Indore', 'Full-time', 'On-site', 11),
(55, 42, 'Personal Trainer', 'Tribe Fitness', 'Contract', '1-3 years', 3.6, 'Ahmedabad', 'Part-time', 'On-site', 3),
(56, 42, 'Nutrition Coach', 'Tribe Fitness', 'Freelance', '3-5 years', 4.8, 'Chennai', 'Part-time', 'Remote', 3),
(57, 43, 'Assistant Director', 'Frameworks Media', 'Contract', '3-5 years', 7, 'Mumbai', 'Full-time', 'On-site', 14),
(58, 43, 'Sound Engineer', 'Frameworks Media', 'Contract', '3-5 years', 6, 'Mumbai', 'Full-time', 'On-site', 14),
(59, 44, 'Cold Chain Coordinator', 'Bluewave Logistics', 'Permanent', '3-5 years', 5.6, 'Hyderabad', 'Full-time', 'On-site', 9),
(60, 44, 'Delivery Executive', 'Bluewave Logistics', 'Permanent', 'Fresher', 2.4, 'Pune', 'Full-time', 'On-site', 9),
(61, 45, 'Insurance Advisor', 'Apex Insurance Brokers', 'Permanent', 'Fresher', 3, 'Ahmedabad', 'Full-time', 'On-site', 2),
(62, 45, 'Claims Executive', 'Apex Insurance Brokers', 'Permanent', '1-3 years', 4.2, 'Surat', 'Full-time', 'Hybrid', 2),
(63, 45, 'Relationship Manager', 'Apex Insurance Brokers', 'Permanent', '3-5 years', 7, 'Mumbai', 'Full-time', 'On-site', 2),
(64, 46, 'Primary Teacher', 'Kindred Schools', 'Permanent', '1-3 years', 3.6, 'Lucknow', 'Full-time', 'On-site', 4),
(65, 46, 'School Counsellor', 'Kindred Schools', 'Permanent', '3-5 years', 4.8, 'Lucknow', 'Full-time', 'On-site', 4),
(66, 46, 'Sports Coach', 'Kindred Schools', 'Contract', '1-3 years', 3.2, 'Kolkata', 'Part-time', 'On-site', 4),
(67, 47, 'Solar Installation Technician', 'Spark Solar', 'Permanent', 'Fresher', 2.8, 'Nashik', 'Full-time', 'On-site', 5),
(68, 47, 'Electrical Engineer', 'Spark Solar', 'Permanent', '3-5 years', 6.2, 'Pune', 'Full-time', 'On-site', 5),
(69, 47, 'Sales Engineer', 'Spark Solar', 'Permanent', '1-3 years', 5, 'Ahmedabad', 'Full-time', 'Hybrid', 5),
(70, 48, 'Interior Designer', 'Dwell Interiors', 'Permanent', '3-5 years', 7.5, 'Ahmedabad', 'Full-time', 'Hybrid', 8),
(71, 48, 'Site Supervisor', 'Dwell Interiors', 'Permanent', '3-5 years', 5, 'Vadodara', 'Full-time', 'On-site', 8),
(72, 48, '3D Visualiser', 'Dwell Interiors', 'Freelance', '1-3 years', 5.5, 'Bengaluru', 'Part-time', 'Remote', 8),
(73, 31, 'Brand Strategist', 'Pixelhive Studio', 'Permanent', '5-10 years', 12, 'Mumbai', 'Full-time', 'Hybrid', 8),
(74, 38, 'Medical Representative', 'Greenleaf Pharma', 'Permanent', '1-3 years', 4, 'Rajkot', 'Full-time', 'On-site', 3),
(75, 27, 'Technical Support Lead', 'Nimbus Cloudworks', 'Permanent', '5-10 years', 10, 'Pune', 'Full-time', 'Hybrid', 1),
(76, 37, 'Talent Acquisition Specialist', 'Talentbridge Staffing', 'Permanent', '3-5 years', 6, 'Gurugram', 'Full-time', 'Hybrid', 12);

-- Demo employee (Priya Mehta, user 1): 16 pending company requests (swipe cards)
INSERT INTO job_requests (job_id, employee_id, status, sent_at) VALUES
(3, 1, 'pending', NOW() - INTERVAL 3 HOUR),
(7, 1, 'pending', NOW() - INTERVAL 8 HOUR),
(10, 1, 'pending', NOW() - INTERVAL 13 HOUR),
(16, 1, 'pending', NOW() - INTERVAL 18 HOUR),
(25, 1, 'pending', NOW() - INTERVAL 23 HOUR),
(26, 1, 'pending', NOW() - INTERVAL 28 HOUR),
(34, 1, 'pending', NOW() - INTERVAL 33 HOUR),
(37, 1, 'pending', NOW() - INTERVAL 38 HOUR),
(41, 1, 'pending', NOW() - INTERVAL 43 HOUR),
(45, 1, 'pending', NOW() - INTERVAL 48 HOUR),
(49, 1, 'pending', NOW() - INTERVAL 53 HOUR),
(52, 1, 'pending', NOW() - INTERVAL 58 HOUR),
(53, 1, 'pending', NOW() - INTERVAL 63 HOUR),
(57, 1, 'pending', NOW() - INTERVAL 68 HOUR),
(70, 1, 'pending', NOW() - INTERVAL 73 HOUR),
(73, 1, 'pending', NOW() - INTERVAL 78 HOUR);

-- Requests she already accepted (these became interviews)
INSERT INTO job_requests (job_id, employee_id, status, sent_at, decided_at) VALUES
(6, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(11, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(27, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(15, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(19, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(23, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(29, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(43, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(58, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(17, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(21, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(35, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(46, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(24, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(28, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(32, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(39, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(47, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(50, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY),
(64, 1, 'accepted', NOW() - INTERVAL 10 DAY, NOW() - INTERVAL 9 DAY);

-- Applications from Job Search
INSERT INTO job_applications (job_id, employee_id, applied_at) VALUES
(2, 1, NOW() - INTERVAL 1 DAY),
(8, 1, NOW() - INTERVAL 2 DAY),
(12, 1, NOW() - INTERVAL 3 DAY),
(14, 1, NOW() - INTERVAL 4 DAY),
(20, 1, NOW() - INTERVAL 5 DAY),
(30, 1, NOW() - INTERVAL 6 DAY),
(36, 1, NOW() - INTERVAL 8 DAY),
(44, 1, NOW() - INTERVAL 9 DAY),
(61, 1, NOW() - INTERVAL 11 DAY),
(67, 1, NOW() - INTERVAL 12 DAY);

INSERT INTO interviews (employer_id, employee_id, job_id, source, status, interview_date, interview_time, completed_at) VALUES
(30, 1, 6, 'request', 'scheduled', CURDATE() + INTERVAL 0 DAY, '11:00:00', NULL),
(35, 1, 11, 'request', 'scheduled', CURDATE() + INTERVAL 0 DAY, '14:30:00', NULL),
(27, 1, 27, 'request', 'scheduled', CURDATE() + INTERVAL 0 DAY, '16:30:00', NULL),
(39, 1, 15, 'request', 'scheduled', CURDATE() + INTERVAL 1 DAY, '10:30:00', NULL),
(43, 1, 19, 'request', 'scheduled', CURDATE() + INTERVAL 2 DAY, '15:00:00', NULL),
(26, 1, 23, 'request', 'scheduled', CURDATE() + INTERVAL 3 DAY, '11:00:00', NULL),
(28, 1, 29, 'request', 'scheduled', CURDATE() + INTERVAL 4 DAY, '12:00:00', NULL),
(35, 1, 43, 'request', 'scheduled', CURDATE() + INTERVAL 5 DAY, '10:00:00', NULL),
(43, 1, 58, 'request', 'scheduled', CURDATE() + INTERVAL 6 DAY, '16:00:00', NULL),
(41, 1, 17, 'request', 'unscheduled', NULL, NULL, NULL),
(25, 1, 21, 'request', 'unscheduled', NULL, NULL, NULL),
(31, 1, 35, 'request', 'unscheduled', NULL, NULL, NULL),
(37, 1, 46, 'request', 'unscheduled', NULL, NULL, NULL),
(26, 1, 24, 'request', 'done', CURDATE() - INTERVAL 1 DAY, '10:00:00', CAST(CONCAT(CURDATE() - INTERVAL 1 DAY,' 10:00:00') AS DATETIME) + INTERVAL 1 HOUR),
(28, 1, 28, 'request', 'done', CURDATE() - INTERVAL 2 DAY, '11:30:00', CAST(CONCAT(CURDATE() - INTERVAL 2 DAY,' 11:30:00') AS DATETIME) + INTERVAL 1 HOUR),
(30, 1, 32, 'request', 'done', CURDATE() - INTERVAL 3 DAY, '15:00:00', CAST(CONCAT(CURDATE() - INTERVAL 3 DAY,' 15:00:00') AS DATETIME) + INTERVAL 1 HOUR),
(33, 1, 39, 'request', 'done', CURDATE() - INTERVAL 4 DAY, '12:00:00', CAST(CONCAT(CURDATE() - INTERVAL 4 DAY,' 12:00:00') AS DATETIME) + INTERVAL 1 HOUR),
(37, 1, 47, 'request', 'done', CURDATE() - INTERVAL 5 DAY, '14:00:00', CAST(CONCAT(CURDATE() - INTERVAL 5 DAY,' 14:00:00') AS DATETIME) + INTERVAL 1 HOUR),
(39, 1, 50, 'request', 'done', CURDATE() - INTERVAL 6 DAY, '10:30:00', CAST(CONCAT(CURDATE() - INTERVAL 6 DAY,' 10:30:00') AS DATETIME) + INTERVAL 1 HOUR),
(46, 1, 64, 'request', 'done', CURDATE() - INTERVAL 7 DAY, '13:00:00', CAST(CONCAT(CURDATE() - INTERVAL 7 DAY,' 13:00:00') AS DATETIME) + INTERVAL 1 HOUR);

-- Demo employer (Kiran Textiles, user 25): employees it swiped right on
INSERT INTO employer_decisions (employer_id, employee_id, decision, decided_at) VALUES
(25, 3, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 8, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 11, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 17, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 5, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 22, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 14, 'accepted', NOW() - INTERVAL 5 DAY),
(25, 19, 'accepted', NOW() - INTERVAL 5 DAY);

INSERT INTO interviews (employer_id, employee_id, job_id, source, status, interview_date, interview_time, completed_at) VALUES
(25, 3, NULL, 'employer_swipe', 'scheduled', CURDATE() + INTERVAL 0 DAY, '10:30:00', NULL),
(25, 8, NULL, 'employer_swipe', 'scheduled', CURDATE() + INTERVAL 0 DAY, '15:00:00', NULL),
(25, 11, NULL, 'employer_swipe', 'scheduled', CURDATE() + INTERVAL 1 DAY, '11:00:00', NULL),
(25, 17, NULL, 'employer_swipe', 'scheduled', CURDATE() + INTERVAL 3 DAY, '16:30:00', NULL),
(25, 5, NULL, 'employer_swipe', 'unscheduled', NULL, NULL, NULL),
(25, 22, NULL, 'employer_swipe', 'unscheduled', NULL, NULL, NULL),
(25, 14, NULL, 'employer_swipe', 'done', CURDATE() - INTERVAL 2 DAY, '11:00:00', CAST(CONCAT(CURDATE() - INTERVAL 2 DAY,' 11:00:00') AS DATETIME) + INTERVAL 1 HOUR),
(25, 19, NULL, 'employer_swipe', 'done', CURDATE() - INTERVAL 1 DAY, '14:30:00', CAST(CONCAT(CURDATE() - INTERVAL 1 DAY,' 14:30:00') AS DATETIME) + INTERVAL 1 HOUR);

INSERT INTO notifications (user_id, type, message, created_at) VALUES
(1, 'interviews', 'Your interview for Fleet Operations Executive at Orbit Freight is today at 11:00 AM.', NOW()),
(1, 'requests', 'Pixelhive Studio sent you a request for UI Designer.', NOW() - INTERVAL 3 HOUR),
(1, 'jobs', '6 new jobs were posted in Information Technology.', NOW() - INTERVAL 1 DAY),
(1, 'updates', 'Welcome to HireSwipe. Swipe right on a request to move it to Interview.', NOW() - INTERVAL 3 DAY),
(25, 'interviews', 'Interview with Ananya Iyer is today at 10:30 AM.', NOW()),
(25, 'profiles', '3 new employee profiles were added in Information Technology.', NOW() - INTERVAL 2 HOUR),
(25, 'jobs', 'Your job post for Production Supervisor was viewed 48 times.', NOW() - INTERVAL 1 DAY),
(25, 'updates', 'Welcome to HireSwipe. Swipe right on an employee to move them to Interview.', NOW() - INTERVAL 3 DAY);

-- Notification settings: everything on by default (employee and employer types differ)
INSERT INTO notification_preferences (user_id, type)
SELECT u.id, t.type FROM users u
JOIN (SELECT 'employee' AS role, 'requests' AS type UNION ALL SELECT 'employee','jobs' UNION ALL SELECT 'employee','interviews' UNION ALL SELECT 'employee','updates'
      UNION ALL SELECT 'employer','profiles' UNION ALL SELECT 'employer','jobs' UNION ALL SELECT 'employer','interviews' UNION ALL SELECT 'employer','updates') t
  ON t.role = u.role;

-- Job views shown in the employer notifications
UPDATE jobs SET views_count = 48 WHERE id = 1;
UPDATE jobs SET views_count = 31 WHERE id = 20;

-- retail_dw.sql (FIXED V3: แก้ไขโครงสร้าง fact_sales และ View สำหรับ Dashboard)

DROP DATABASE IF EXISTS retail_dw;
CREATE DATABASE retail_dw CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
USE retail_dw;

-- =========================
-- ตารางมิติ (Dimensions)
-- =========================

CREATE TABLE dim_date (
  date_key DATE PRIMARY KEY,
  y INT NOT NULL,
  m INT NOT NULL,
  d INT NOT NULL,
  month_name VARCHAR(12) NOTF NULL,
  weekday INT NOT NULL,       -- 1=Mon ... 7=Sun (ตามภาษา SQL)
  weekday_name VARCHAR(12) NOT NULL,
  week_of_year INT NOT NULL
);

CREATE TABLE dim_product (
  product_id INT PRIMARY KEY AUTO_INCREMENT,
  product_name VARCHAR(100) NOT NULL,
  category VARCHAR(50) NOT NULL,
  brand VARCHAR(50) NOT NULL,
  unit_price DECIMAL(10,2) NOT NULL
);

CREATE TABLE dim_store (
  store_id INT PRIMARY KEY AUTO_INCREMENT,
  store_name VARCHAR(100) NOT NULL,
  region VARCHAR(50) NOT NULL,
  city VARCHAR(60) NOT NULL
);

CREATE TABLE dim_customer (
  customer_id INT PRIMARY KEY AUTO_INCREMENT,
  customer_name VARCHAR(100) NOT NULL,
  gender ENUM('M','F') NOT NULL,
  sign_up_date DATE NOT NULL
);

-- =========================
-- ตารางแฟกต์ (Fact)
-- แก้ไข: เพิ่ม transaction_id BIGINT และ is_new_customer TINYINT
-- =========================

CREATE TABLE fact_sales (
  sales_id BIGINT PRIMARY KEY AUTO_INCREMENT,
  date_key DATE NOT NULL,
  product_id INT NOT NULL,
  store_id INT NOT NULL,
  customer_id INT NOT NULL,
  transaction_id BIGINT NOT NULL, -- เพิ่มกลับเข้ามา
  is_new_customer TINYINT(1) NOT NULL, -- เพิ่มกลับเข้ามา
  quantity INT NOT NULL,
  gross_amount DECIMAL(12,2) NOT NULL,
  discount_amount DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  net_amount DECIMAL(12,2) NOT NULL,
  payment_method ENUM('Cash','Credit Card','Mobile Pay','QR PromptPay') NOT NULL,
  hour_of_day INT NOT NULL,  -- 0..23
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (date_key) REFERENCES dim_date(date_key),
  FOREIGN KEY (product_id) REFERENCES dim_product(product_id),
  FOREIGN KEY (store_id) REFERENCES dim_store(store_id),
  FOREIGN KEY (customer_id) REFERENCES dim_customer(customer_id)
);

-- =========================
-- (FIX) สร้าง Tally Table และเติม Dim Date
-- =========================
CREATE TEMPORARY TABLE tmp_tally (n INT);
INSERT INTO tmp_tally (n) VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9);

INSERT INTO dim_date (date_key, y, m, d, month_name, weekday, weekday_name, week_of_year)
SELECT
  dt.date_key,
  YEAR(dt.date_key),
  MONTH(dt.date_key),
  DAY(dt.date_key),
  DATE_FORMAT(dt.date_key, '%b'),
  WEEKDAY(dt.date_key)+1,
  DATE_FORMAT(dt.date_key, '%a'),
  WEEK(dt.date_key, 3)
FROM (
  -- สร้างวันที่ 730 วันล่าสุด
  SELECT DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 729 DAY), INTERVAL (t1.n + (t2.n * 10) + (t3.n * 100)) DAY) AS date_key
  FROM tmp_tally t1
  CROSS JOIN tmp_tally t2
  CROSS JOIN tmp_tally t3
  HAVING date_key <= CURDATE()
) dt;

-- =========================
-- เติมมิติสินค้า/ร้านค้า/ลูกค้า (เหมือนเดิม)
-- =========================
INSERT INTO dim_product (product_name, category, brand, unit_price) VALUES
  ('Iced Coffee 16oz','Beverage','CafeJoy', 45.00),
  ('Hot Americano','Beverage','CafeJoy', 40.00),
  ('Thai Milk Tea','Beverage','ChaThai', 35.00),
  ('Matcha Latte','Beverage','UjiLeaf', 55.00),
  ('Lemon Soda','Beverage','FizzUp', 30.00),
  ('Croissant','Bakery','Butter&Co', 42.00),
  ('Chocolate Donut','Bakery','SweetBite', 28.00),
  ('Ham Cheese Sandwich','Bakery','SnackBox', 55.00),
  ('Tuna Sandwich','Bakery','SnackBox', 58.00),
  ('Cheesecake','Dessert','CreamyHill', 85.00),
  ('Brownie','Dessert','CacaoFarm', 50.00),
  ('Pudding','Dessert','CreamyHill', 35.00),
  ('Granola Cup','Snack','FitLife', 49.00),
  ('Potato Chips','Snack','CrispyDay', 25.00),
  ('Mixed Nuts','Snack','Nutty', 60.00);

INSERT INTO dim_store (store_id, store_name, region, city) VALUES
  (1,'Bangsaen Beach Branch','East','Chburi'),
  (2,'BUU Campus Branch','East','Chonburi'),
  (3,'CentralWorld Kiosk','Central','Bangkok'),
  (4,'Silom Office Tower','Central','Bangkok'),
  (5,'Chiang Mai Nimman','North','Chiang Mai'),
  (6,'Hatyai Central','South','Songkhla');

CREATE TEMPORARY TABLE tmp_chars (c CHAR(1));
INSERT INTO tmp_chars VALUES ('A'),('B'),('C'),('D'),('E'),('F'),('G'),('H'),('I'),('J'),
('K'),('L'),('M'),('N'),('O'),('P'),('Q'),('R'),('S'),('T'),('U'),('V'),('W'),('X'),('Y'),('Z');

INSERT INTO dim_customer (customer_name, gender, sign_up_date)
SELECT
  CONCAT('Cust-', seq.n, '-', (SELECT c FROM tmp_chars ORDER BY RAND() LIMIT 1)) AS customer_name,
  IF(RAND() < 0.48, 'F', 'M') AS gender,
  DATE_SUB(CURDATE(), INTERVAL FLOOR(RAND()*720) DAY) AS sign_up_date
FROM (
  SELECT (t1.n + (t2.n * 10) + (t3.n * 100) + (t4.n * 1000)) + 1 AS n -- Need 1 to 2000
  FROM tmp_tally t1
  CROSS JOIN tmp_tally t2
  CROSS JOIN tmp_tally t3
  CROSS JOIN tmp_tally t4
) seq
WHERE seq.n <= 2000; -- We only need 2000

DROP TEMPORARY TABLE IF EXISTS tmp_chars;

-- =========================
-- เติมแฟกต์ยอดขาย (ประมาณ 60,000 แถว)
-- =========================
-- สร้างตารางชั่วคราวช่วยในการสร้างบิล
CREATE TEMPORARY TABLE tmp_date_store AS
SELECT d.date_key, s.store_id
FROM dim_date d
CROSS JOIN dim_store s;

CREATE TEMPORARY TABLE tmp_receipts AS
SELECT
  t.date_key,
  t.store_id,
  LEAST(80, GREATEST(10,
    FLOOR(30 + 30*RAND() + IF(WEEKDAY(t.date_key) IN (5,6), 15, 0))
  )) AS bills,
  -- สุ่ม Transaction ID สำหรับทุกบิล
  FLOOR(RAND() * 100000000000) AS transaction_id_base 
FROM tmp_date_store t;

CREATE TEMPORARY TABLE seq (n INT);
INSERT INTO seq (n)
SELECT (t1.n + (t2.n * 10)) + 1 AS n -- Need 1 to 100
FROM tmp_tally t1
CROSS JOIN tmp_tally t2;

CREATE TEMPORARY TABLE tmp_bills AS
SELECT r.date_key, r.store_id, r.transaction_id_base + s.n AS transaction_id
FROM tmp_receipts r
JOIN seq s ON s.n <= r.bills;

CREATE TEMPORARY TABLE seq4 (n INT);
INSERT INTO seq4 (n) VALUES (1),(2),(3),(4);

-- เติมข้อมูลลง fact_sales
INSERT INTO fact_sales
(date_key, product_id, store_id, customer_id, transaction_id, is_new_customer, quantity, gross_amount, discount_amount, net_amount, payment_method, hour_of_day)
SELECT
  b.date_key,
  p.product_id,
  b.store_id,
  c.customer_id,
  b.transaction_id, -- ใช้ Transaction ID ที่สร้างไว้
  -- Logic is_new_customer: ถ้าวันลงทะเบียน (sign_up_date) ตรงกับวันที่ทำรายการ (date_key) ถือเป็นลูกค้าใหม่
  CASE WHEN c.sign_up_date = b.date_key THEN 1 ELSE 0 END AS is_new_customer,
  qty.quantity,
  ROUND(p.unit_price * qty.quantity, 2) AS gross_amount,
  disc.discount_amount,
  ROUND(p.unit_price * qty.quantity - disc.discount_amount, 2) AS net_amount,
  pm.method,
  hr.h
FROM tmp_bills b
JOIN seq4 q ON q.n <= 1 + FLOOR(RAND()*3)   -- ต่อบิลสุ่ม 1..4 รายการ
JOIN dim_product p ON p.product_id >= 1 AND p.product_id <= (SELECT MAX(product_id) FROM dim_product)
JOIN dim_customer c ON c.customer_id >= 1 AND c.customer_id <= (SELECT MAX(customer_id) FROM dim_customer)
JOIN (
  SELECT 1 AS quantity UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
) qty ON RAND() < 0.8 OR qty.quantity IN (1,2) -- โอกาสสูงที่ 1-2 ชิ้น
JOIN (
  SELECT 0 AS h UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL
  SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9 UNION ALL SELECT 10 UNION ALL SELECT 11 UNION ALL
  SELECT 12 UNION ALL SELECT 13 UNION ALL SELECT 14 UNION ALL SELECT 15 UNION ALL SELECT 16 UNION ALL SELECT 17 UNION ALL
  SELECT 18 UNION ALL SELECT 19 UNION ALL SELECT 20 UNION ALL SELECT 21 UNION ALL SELECT 22 UNION ALL SELECT 23
) hr ON TRUE
JOIN (
  SELECT 'Cash' AS method UNION ALL SELECT 'Credit Card' UNION ALL SELECT 'Mobile Pay' UNION ALL SELECT 'QR PromptPay'
) pm ON TRUE
JOIN (
  SELECT 0 AS discount_amount UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 5 UNION ALL SELECT 8 UNION ALL SELECT 10
) disc ON RAND() < 0.3   -- 30% โอกาสมีส่วนลด
WHERE RAND() < CASE
  WHEN hr.h BETWEEN 7 AND 10 THEN 0.25   -- เช้า
  WHEN hr.h BETWEEN 11 AND 13 THEN 0.45  -- เที่ยง
  WHEN hr.h BETWEEN 14 AND 17 THEN 0.30  -- บ่าย
  WHEN hr.h BETWEEN 18 AND 21 THEN 0.25  -- เย็น
  ELSE 0.05 END
AND p.category IN ('Beverage','Bakery','Dessert','Snack');

-- ทำความสะอาดตารางชั่วคราว
DROP TEMPORARY TABLE IF EXISTS tmp_tally;
DROP TEMPORARY TABLE IF EXISTS tmp_bills;
DROP TEMPORARY TABLE IF EXISTS tmp_receipts;
DROP TEMPORARY TABLE IF EXISTS tmp_date_store;
DROP TEMPORARY TABLE IF EXISTS seq;
DROP TEMPORARY TABLE IF EXISTS seq4;

-- ดัชนีเพื่อความเร็ว (เหมือนเดิม)
CREATE INDEX idx_fs_date ON fact_sales(date_key);
CREATE INDEX idx_fs_store ON fact_sales(store_id);
CREATE INDEX idx_fs_product ON fact_sales(product_id);
CREATE INDEX idx_fs_customer ON fact_sales(customer_id);
CREATE INDEX idx_fs_hour ON fact_sales(hour_of_day);

-- =========================
-- วิว/ควิกเมตริกสำหรับ Dashboard
-- =========================
CREATE OR REPLACE VIEW v_daily_sales AS
SELECT date_key, SUM(net_amount) AS net_sales, SUM(quantity) AS qty
FROM fact_sales
GROUP BY date_key;

CREATE OR REPLACE VIEW v_monthly_sales AS
SELECT CONCAT(y,'-',LPAD(m,2,'0')) AS ym, SUM(net_amount) AS net_sales
FROM dim_date d
JOIN fact_sales f ON f.date_key = d.date_key
GROUP BY y,m
ORDER BY y,m;

CREATE OR REPLACE VIEW v_sales_by_category AS
SELECT p.category, SUM(f.net_amount) AS net_sales
FROM fact_sales f
JOIN dim_product p ON p.product_id = f.product_id
GROUP BY p.category;

CREATE OR REPLACE VIEW v_sales_by_region AS
SELECT s.region, SUM(f.net_amount) AS net_sales
FROM fact_sales f
JOIN dim_store s ON s.store_id = f.store_id
GROUP BY s.region;

CREATE OR REPLACE VIEW v_top_products AS
SELECT p.product_name, SUM(f.quantity) AS qty_sold, SUM(f.net_amount) AS net_sales
FROM fact_sales f
JOIN dim_product p ON p.product_id = f.product_id
GROUP BY p.product_name
ORDER BY net_sales DESC
LIMIT 10;

CREATE OR REPLACE VIEW v_payment_share AS
SELECT payment_method, SUM(net_amount) AS net_sales
FROM fact_sales
GROUP BY payment_method;

CREATE OR REPLACE VIEW v_hourly_sales AS
SELECT hour_of_day, SUM(net_amount) AS net_sales
FROM fact_sales
GROUP BY hour_of_day
ORDER BY hour_of_day;

-- View ที่แก้ไขแล้ว: ใช้ is_new_customer ใน fact_sales
CREATE OR REPLACE VIEW v_new_vs_returning AS
SELECT
  date_key,
  SUM(CASE WHEN is_new_customer = 1 THEN net_amount ELSE 0 END) AS new_customer_sales,
  SUM(CASE WHEN is_new_customer = 0 THEN net_amount ELSE 0 END) AS returning_sales
FROM fact_sales
GROUP BY date_key;
DROP VIEW IF EXISTS
    v_inventory,
    v_expiring_batches,
    v_daily_revenue,
    v_pharmacist_stats,
    v_category_hierarchy,
    v_active_prescriptions,
    v_price_list,
    v_supplier_purchases,
    v_sale_details,
    v_prescription_details;

-- 1. Остатки по лекарственным средствам
CREATE VIEW v_inventory AS
SELECT
    m.medicine_id,
    m.name AS medicine_name,
    m.is_prescription,
    m.price AS retail_price,
    COALESCE(SUM(b.quantity), 0)::BIGINT AS stock_quantity,
    COALESCE(
        SUM(b.quantity * m.price),
        0
    )::NUMERIC(14, 2) AS stock_retail_value
FROM medicines m
LEFT JOIN supply_item si
    ON si.medicine_id = m.medicine_id
LEFT JOIN batches b
    ON b.supply_item_id = si.supply_item_id
GROUP BY
    m.medicine_id,
    m.name,
    m.is_prescription,
    m.price;

-- 2. Партии с ближайшим сроком годности
CREATE VIEW v_expiring_batches AS
SELECT
    b.batch_id,
    b.batch_number,
    m.medicine_id,
    m.name AS medicine_name,
    b.quantity,
    b.expiry_date,
    b.expiry_date - CURRENT_DATE AS days_to_expiry
FROM batches b
JOIN supply_item si
    ON si.supply_item_id = b.supply_item_id
JOIN medicines m
    ON m.medicine_id = si.medicine_id
WHERE b.quantity > 0
  AND b.expiry_date >= CURRENT_DATE
  AND b.expiry_date <= CURRENT_DATE + 30;

-- 3. Продажи по дням
CREATE VIEW v_daily_revenue AS
SELECT
    sale_date::DATE AS sale_day,
    COUNT(*) AS sales_count,
    SUM(total_amount)::NUMERIC(14, 2) AS revenue,
    ROUND(AVG(total_amount), 2) AS average_receipt
FROM sales
GROUP BY sale_date::DATE;

-- 4. Статистика провизоров
CREATE VIEW v_pharmacist_stats AS
SELECT
    u.user_id,
    u.full_name,
    COUNT(s.sale_id) AS sales_count,
    COALESCE(SUM(s.total_amount), 0)::NUMERIC(14, 2) AS total_revenue,
    ROUND(AVG(s.total_amount), 2) AS average_receipt
FROM users u
LEFT JOIN sales s
    ON s.user_id = u.user_id
GROUP BY
    u.user_id,
    u.full_name;

-- 5. Иерархия категорий
CREATE VIEW v_category_hierarchy AS
WITH RECURSIVE category_tree AS (
    SELECT
        category_id,
        parent_id,
        category_name,
        1 AS level,
        category_name::TEXT AS full_path
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    SELECT
        c.category_id,
        c.parent_id,
        c.category_name,
        ct.level + 1,
        ct.full_path || ' → ' || c.category_name
    FROM categories c
    JOIN category_tree ct
        ON c.parent_id = ct.category_id
)
SELECT *
FROM category_tree;

-- 6. Активные рецепты
CREATE VIEW v_active_prescriptions AS
SELECT
    p.prescription_id,
    p.prescription_number,
    p.issue_date,
    p.expiry_date,
    p.doctor_name,
    COUNT(pi.prescription_item_id) AS medicine_count
FROM prescriptions p
LEFT JOIN prescription_items pi
    ON pi.prescription_id = p.prescription_id
WHERE p.status = 'active'
GROUP BY
    p.prescription_id,
    p.prescription_number,
    p.issue_date,
    p.expiry_date,
    p.doctor_name;

-- 7. Прайс-лист
CREATE VIEW v_price_list AS
SELECT
    m.medicine_id,
    c.category_name,
    m.name,
    m.is_prescription,
    m.price
FROM medicines m
LEFT JOIN categories c
    ON c.category_id = m.category_id;

-- 8. Закупки по поставщикам
CREATE VIEW v_supplier_purchases AS
SELECT
    sp.supplier_id,
    sp.supplier_name,
    COUNT(DISTINCT s.supply_id) AS supply_count,
    COALESCE(SUM(si.quantity), 0) AS package_count,
    COALESCE(
        SUM(si.quantity * si.purchase_price),
        0
    )::NUMERIC(14, 2) AS total_purchase_amount
FROM supplier sp
LEFT JOIN supply s
    ON s.supplier_id = sp.supplier_id
LEFT JOIN supply_item si
    ON si.supply_id = s.supply_id
GROUP BY
    sp.supplier_id,
    sp.supplier_name;

-- 9. Детализация продаж
CREATE VIEW v_sale_details AS
SELECT
    s.sale_id,
    s.sale_date,
    u.full_name AS pharmacist,
    p.prescription_number,
    p.doctor_name,
    m.medicine_id,
    m.name AS medicine_name,
    b.batch_number,
    b.expiry_date,
    si.quantity,
    si.price,
    si.quantity * si.price AS line_amount,
    s.total_amount
FROM sales s
JOIN users u
    ON u.user_id = s.user_id
LEFT JOIN prescriptions p
    ON p.prescription_id = s.prescription_id
JOIN sale_items si
    ON si.sale_id = s.sale_id
JOIN batches b
    ON b.batch_id = si.batch_id
JOIN supply_item supply_line
    ON supply_line.supply_item_id = b.supply_item_id
JOIN medicines m
    ON m.medicine_id = supply_line.medicine_id;

-- 10. Детализация рецептов
CREATE VIEW v_prescription_details AS
SELECT
    p.prescription_id,
    p.prescription_number,
    p.issue_date,
    p.expiry_date,
    p.doctor_name,
    p.status,
    m.medicine_id,
    m.name AS medicine_name,
    pi.quantity
FROM prescriptions p
JOIN prescription_items pi
    ON pi.prescription_id = p.prescription_id
JOIN medicines m
    ON m.medicine_id = pi.medicine_id;
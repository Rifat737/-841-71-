-- 1. Топ препаратов по количеству продаж
SELECT
    medicine_name,
    SUM(quantity) AS sold_quantity
FROM v_sale_details
GROUP BY medicine_id, medicine_name
ORDER BY sold_quantity DESC
LIMIT 10;

-- 2. Топ препаратов по выручке
SELECT
    medicine_name,
    SUM(line_amount)::NUMERIC(14, 2) AS revenue
FROM v_sale_details
GROUP BY medicine_id, medicine_name
ORDER BY revenue DESC
LIMIT 10;

-- 3. Продажи по дням
SELECT *
FROM v_daily_revenue
ORDER BY sale_day DESC;

-- 4. Продажи по рецептам и без рецептов
SELECT
    CASE
        WHEN prescription_number IS NULL THEN 'Без рецепта'
        ELSE 'По рецепту'
    END AS sale_type,
    COUNT(DISTINCT sale_id) AS sales_count,
    SUM(total_amount)::NUMERIC(14, 2) AS revenue
FROM v_sale_details
GROUP BY sale_type;

-- 5. Остатки лекарств
SELECT *
FROM v_inventory
WHERE stock_quantity > 0
ORDER BY stock_quantity DESC;

-- 6. Товары с малым остатком
SELECT *
FROM v_inventory
WHERE stock_quantity BETWEEN 1 AND 10
ORDER BY stock_quantity;

-- 7. Партии с истекающим сроком
SELECT *
FROM v_expiring_batches
ORDER BY expiry_date;

-- 8. Стоимость закупок по поставщикам
SELECT *
FROM v_supplier_purchases
ORDER BY total_purchase_amount DESC;

-- 9. Средний чек по провизорам
SELECT
    full_name,
    sales_count,
    total_revenue,
    average_receipt
FROM v_pharmacist_stats
ORDER BY total_revenue DESC;

-- 10. Рецепты конкретного врача
SELECT *
FROM prescriptions
WHERE doctor_name ILIKE '%Иванов%';

-- 11. Активные рецепты
SELECT *
FROM v_active_prescriptions
ORDER BY expiry_date;

-- 12. Лекарства без остатка
SELECT
    medicine_id,
    name
FROM medicines m
WHERE NOT EXISTS (
    SELECT 1
    FROM v_inventory i
    WHERE i.medicine_id = m.medicine_id
      AND i.stock_quantity > 0
);

-- 13. Сумма конкретной поставки
SELECT
    supply_id,
    get_supply_total(supply_id) AS supply_total
FROM supply
ORDER BY supply_id
LIMIT 20;

-- 14. Средняя маржа препаратов
SELECT
    m.medicine_id,
    m.name,
    get_medicine_margin(m.medicine_id) AS average_margin
FROM medicines m
ORDER BY average_margin DESC
LIMIT 20;

-- 15. Проверка отрицательных остатков
SELECT *
FROM batches
WHERE quantity < 0;

-- 16. Проверка баланса поставки и партий
SELECT
    si.supply_item_id,
    si.quantity AS received_quantity,
    COALESCE(SUM(b.quantity), 0) AS current_quantity
FROM supply_item si
LEFT JOIN batches b
    ON b.supply_item_id = si.supply_item_id
GROUP BY
    si.supply_item_id,
    si.quantity
ORDER BY si.supply_item_id;

-- 17. История аудита
SELECT
    log_id,
    table_name,
    operation,
    old_data,
    new_data,
    changed_at
FROM audit_log
ORDER BY changed_at DESC
LIMIT 100;

-- 18. Накопительная выручка
SELECT
    sale_day,
    revenue,
    SUM(revenue) OVER (
        ORDER BY sale_day
    ) AS cumulative_revenue
FROM v_daily_revenue
ORDER BY sale_day;
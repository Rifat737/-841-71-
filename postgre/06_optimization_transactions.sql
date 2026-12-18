CREATE INDEX IF NOT EXISTS idx_users_role_id
    ON users(role_id);

CREATE INDEX IF NOT EXISTS idx_medicines_category_id
    ON medicines(category_id);

CREATE INDEX IF NOT EXISTS idx_medicines_name
    ON medicines(name);

CREATE INDEX IF NOT EXISTS idx_supply_supplier_id
    ON supply(supplier_id);

CREATE INDEX IF NOT EXISTS idx_supply_user_id
    ON supply(user_id);

CREATE INDEX IF NOT EXISTS idx_supply_date_status
    ON supply(supply_date, status);

CREATE INDEX IF NOT EXISTS idx_supply_item_supply_id
    ON supply_item(supply_id);

CREATE INDEX IF NOT EXISTS idx_supply_item_medicine_id
    ON supply_item(medicine_id);

CREATE INDEX IF NOT EXISTS idx_batches_fefo
    ON batches(
        expiry_date,
        supply_item_id,
        batch_id
    )
    WHERE quantity > 0;

CREATE INDEX IF NOT EXISTS idx_prescriptions_status_expiry
    ON prescriptions(status, expiry_date);

CREATE INDEX IF NOT EXISTS idx_prescription_items_prescription
    ON prescription_items(prescription_id);

CREATE INDEX IF NOT EXISTS idx_prescription_items_medicine
    ON prescription_items(medicine_id);

CREATE INDEX IF NOT EXISTS idx_sales_date
    ON sales(sale_date);

CREATE INDEX IF NOT EXISTS idx_sales_prescription
    ON sales(prescription_id);

CREATE INDEX IF NOT EXISTS idx_sales_user
    ON sales(user_id);

CREATE INDEX IF NOT EXISTS idx_sale_items_sale
    ON sale_items(sale_id);

CREATE INDEX IF NOT EXISTS idx_sale_items_batch
    ON sale_items(batch_id);

ANALYZE;

-- ОПТИМИЗАЦИЯ 1: Индекс на срок годности (для FEFO)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    b.batch_id,
    b.batch_number,
    b.quantity,
    b.expiry_date
FROM batches b
JOIN supply_item si
    ON si.supply_item_id = b.supply_item_id
WHERE si.medicine_id = 25
  AND b.quantity > 0
ORDER BY b.expiry_date
LIMIT 10;

-- ОПТИМИЗАЦИЯ 2: Индекс на дату продажи (для отчетов)
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    sale_date::DATE,
    COUNT(*),
    SUM(total_amount)
FROM sales
WHERE sale_date >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY sale_date::DATE
ORDER BY sale_date::DATE;

-- ОПТИМИЗАЦИЯ 3: 
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM medicines
WHERE name ILIKE 'Амоксициллин%';


-- ============================================================
-- ТРАНЗАКЦИЯ 1: Конкурентный доступ (Проблема "Двух кассиров")
-- ============================================================
-- Сценарий: Два кассира одновременно пытаются продать последнюю упаковку лекарства.
-- Блокировка FOR UPDATE заставляет второго кассира ждать, пока первый не завершит транзакцию.

BEGIN;

-- Кассир 1 блокирует конкретную партию для продажи
-- (Используем подзапрос, чтобы взять реально существующий batch_id)
SELECT
    quantity
FROM batches
WHERE batch_id = (SELECT MIN(batch_id) FROM batches WHERE quantity > 0)
FOR UPDATE;

-- Кассир 1 списывает 1 упаковку
UPDATE batches
SET quantity = quantity - 1
WHERE batch_id = (SELECT MIN(batch_id) FROM batches WHERE quantity > 0)
  AND quantity >= 1;

-- Если Кассир 2 в этот момент попытается сделать то же самое,
-- его запрос повиснет, пока Кассир 1 не сделает COMMIT.
COMMIT;


-- ============================================================
-- ТРАНЗАКЦИЯ 2: Откат при ошибке (Rollback)
-- ============================================================
-- Сценарий: Попытка списать товара больше, чем есть на складе.
-- База данных должна заблокировать операцию и откатить изменения,
-- чтобы не уйти в минус.

BEGIN;

-- Пытаемся списать 999 999 упаковок
UPDATE batches
SET quantity = quantity - 999999
WHERE batch_id = (SELECT MIN(batch_id) FROM batches WHERE quantity > 0);

-- Так как стоит ограничение CHECK (quantity >= 0),
-- СУБД выдаст ошибку. Мы откатываем транзакцию.
ROLLBACK;

-- Проверка, что остатки не изменились
SELECT
    batch_id,
    quantity
FROM batches
WHERE batch_id = (SELECT MIN(batch_id) FROM batches);
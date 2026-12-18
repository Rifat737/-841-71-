BEGIN;


DO $$
DECLARE
    v_triggers TEXT;
BEGIN
    SELECT string_agg(
        format('%I.%I: %I', n.nspname, c.relname, t.tgname),
        ', '
    )
    INTO v_triggers
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE NOT t.tgisinternal
      AND t.tgenabled <> 'D'
      AND c.oid IN (
          'roles'::regclass,
          'users'::regclass,
          'categories'::regclass,
          'medicines'::regclass,
          'supplier'::regclass,
          'supply'::regclass,
          'supply_item'::regclass,
          'batches'::regclass,
          'prescriptions'::regclass,
          'prescription_items'::regclass,
          'sales'::regclass,
          'sale_items'::regclass,
          'audit_log'::regclass
      );

    IF v_triggers IS NOT NULL THEN
        RAISE EXCEPTION
            'Обнаружены пользовательские триггеры: %. '
            'Генератор рассчитан на исходный DDL без триггеров. '
            'Выполните ROLLBACK и сначала согласуйте их логику.',
            v_triggers;
    END IF;
END;
$$;



TRUNCATE TABLE
    audit_log,
    sale_items,
    sales,
    prescription_items,
    prescriptions,
    batches,
    supply_item,
    supply,
    supplier,
    medicines,
    categories,
    users,
    roles
RESTART IDENTITY;

-- ============================================================
-- 2. РОЛИ
-- ============================================================

INSERT INTO roles (role_name)
VALUES
    ('Администратор'),
    ('Провизор'),
    ('Менеджер склада');

-- ============================================================
-- 3. СОТРУДНИКИ — 12 ЧЕЛОВЕК
-- ============================================================


INSERT INTO users (
    role_id,
    username,
    password_hash,
    full_name
)
VALUES
(1, 'admin',   'DEMO_ONLY_NO_LOGIN', 'Иванов Иван Иванович'),
(1, 'admin_2', 'DEMO_ONLY_NO_LOGIN', 'Федорова Мария Ильинична'),

(2, 'pharm_1', 'DEMO_ONLY_NO_LOGIN', 'Смирнова Анна Сергеевна'),
(2, 'pharm_2', 'DEMO_ONLY_NO_LOGIN', 'Кузнецов Дмитрий Алексеевич'),
(2, 'pharm_3', 'DEMO_ONLY_NO_LOGIN', 'Попова Елена Викторовна'),
(2, 'pharm_4', 'DEMO_ONLY_NO_LOGIN', 'Соколов Михаил Юрьевич'),
(2, 'pharm_5', 'DEMO_ONLY_NO_LOGIN', 'Лебедева Ольга Игоревна'),
(2, 'pharm_6', 'DEMO_ONLY_NO_LOGIN', 'Новиков Артем Павлович'),
(2, 'pharm_7', 'DEMO_ONLY_NO_LOGIN', 'Морозова Виктория Андреевна'),

(3, 'store_1', 'DEMO_ONLY_NO_LOGIN', 'Волков Алексей Петрович'),
(3, 'store_2', 'DEMO_ONLY_NO_LOGIN', 'Зайцев Никита Олегович'),
(3, 'store_3', 'DEMO_ONLY_NO_LOGIN', 'Павлов Сергей Дмитриевич');

-- ============================================================
-- 4. ИЕРАРХИЯ КАТЕГОРИЙ
-- ============================================================

INSERT INTO categories (
    category_id,
    parent_id,
    category_name
)
VALUES
(1, NULL, 'Лекарственные препараты'),
(2, NULL, 'Витамины и добавки'),
(3, NULL, 'Медицинские изделия');

INSERT INTO categories (
    category_id,
    parent_id,
    category_name
)
VALUES
(4,  1, 'Антибактериальные препараты'),
(5,  1, 'Обезболивающие и противовоспалительные'),
(6,  1, 'Противовирусные препараты'),
(7,  1, 'Сердечно-сосудистые препараты'),
(8,  1, 'Препараты для пищеварительной системы'),
(9,  2, 'Витамины'),
(10, 2, 'Минеральные добавки'),
(11, 3, 'Расходные медицинские изделия'),
(12, 1, 'Противоаллергические препараты');

INSERT INTO categories (
    category_id,
    parent_id,
    category_name
)
VALUES
(13, 4, 'Пенициллины'),
(14, 4, 'Прочие антибиотики'),
(15, 5, 'Нестероидные противовоспалительные'),
(16, 5, 'Анальгетики и жаропонижающие'),
(17, 7, 'Гипотензивные препараты'),
(18, 7, 'Гиполипидемические препараты'),
(19, 8, 'Кислотоснижающие препараты'),
(20, 8, 'Прочие гастроэнтерологические препараты');

SELECT setval(
    pg_get_serial_sequence('categories', 'category_id'),
    (SELECT MAX(category_id) FROM categories),
    TRUE
);

-- ============================================================
-- 5. КАТАЛОГ — РОВНО 10 000 ПОЗИЦИЙ
-- ============================================================

WITH base_drugs (
    base_id,
    category_id,
    base_name,
    is_prescription,
    base_price
) AS (
    VALUES
    (1,  13, 'Амоксициллин 500 мг капс.',      TRUE,  180.00::NUMERIC),
    (2,  13, 'Ампициллин 250 мг таб.',        TRUE,  110.00),
    (3,  14, 'Азитромицин 250 мг капс.',      TRUE,  290.00),
    (4,  14, 'Кларитромицин 250 мг таб.',     TRUE,  360.00),
    (5,  14, 'Доксициклин 100 мг капс.',      TRUE,  170.00),
    (6,  14, 'Левофлоксацин 500 мг таб.',     TRUE,  410.00),
    (7,  14, 'Цефиксим 200 мг капс.',         TRUE,  520.00),
    (8,  14, 'Ципрофлоксацин 250 мг таб.',    TRUE,  150.00),

    (9,  15, 'Ибупрофен 200 мг таб.',        FALSE, 100.00),
    (10, 15, 'Ибупрофен 400 мг таб.',        FALSE, 160.00),
    (11, 15, 'Диклофенак 50 мг таб.',        TRUE,  130.00),
    (12, 15, 'Нимесулид 100 мг таб.',        TRUE,  220.00),
    (13, 15, 'Кеторолак 10 мг таб.',         TRUE,  150.00),
    (14, 15, 'Мелоксикам 7,5 мг таб.',       TRUE,  190.00),
    (15, 16, 'Парацетамол 500 мг таб.',      FALSE,  70.00),
    (16, 16, 'Метамизол натрия 500 мг таб.', FALSE, 100.00),

    (17, 6, 'Ацикловир 200 мг таб.',         TRUE,  160.00),
    (18, 6, 'Осельтамивир 75 мг капс.',      TRUE,  780.00),
    (19, 6, 'Умифеновир 100 мг капс.',       FALSE, 420.00),

    (20, 17, 'Бисопролол 5 мг таб.',         TRUE,  210.00),
    (21, 17, 'Лозартан 50 мг таб.',          TRUE,  250.00),
    (22, 17, 'Эналаприл 10 мг таб.',         TRUE,  120.00),
    (23, 17, 'Амлодипин 5 мг таб.',          TRUE,  150.00),
    (24, 17, 'Периндоприл 4 мг таб.',        TRUE,  340.00),
    (25, 17, 'Индапамид 2,5 мг таб.',        TRUE,  160.00),

    (26, 18, 'Аторвастатин 20 мг таб.',      TRUE,  330.00),
    (27, 18, 'Розувастатин 10 мг таб.',      TRUE,  410.00),

    (28, 19, 'Омепразол 20 мг капс.',        TRUE,  130.00),
    (29, 19, 'Пантопразол 20 мг таб.',       TRUE,  290.00),
    (30, 19, 'Рабепразол 20 мг таб.',        TRUE,  370.00),

    (31, 20, 'Дротаверин 40 мг таб.',        FALSE, 140.00),
    (32, 20, 'Лоперамид 2 мг капс.',         FALSE, 100.00),
    (33, 20, 'Панкреатин таб.',              FALSE, 170.00),

    (34, 12, 'Лоратадин 10 мг таб.',         FALSE, 130.00),
    (35, 12, 'Цетиризин 10 мг таб.',         FALSE, 190.00),
    (36, 12, 'Левоцетиризин 5 мг таб.',      FALSE, 280.00),

    (37, 9, 'Аскорбиновая кислота 50 мг драже', FALSE,  80.00),
    (38, 9, 'Тиамин 10 мг таб.',                FALSE, 110.00),
    (39, 9, 'Пиридоксин 10 мг таб.',            FALSE, 120.00),
    (40, 9, 'Фолиевая кислота 1 мг таб.',       FALSE, 100.00)
),
pack_sizes (pack_size, price_factor) AS (
    VALUES
    (10, 1.00::NUMERIC),
    (20, 1.75::NUMERIC),
    (30, 2.40::NUMERIC),
    (50, 3.70::NUMERIC),
    (60, 4.30::NUMERIC)
)
INSERT INTO medicines (
    category_id,
    name,
    is_prescription,
    price
)
SELECT
    b.category_id,
    b.base_name
        || ' №' || p.pack_size
        || ', УчебФарм-'
        || LPAD(g.manufacturer_no::TEXT, 2, '0'),
    b.is_prescription,
    ROUND(
        b.base_price
        * p.price_factor
        * (0.85 + g.manufacturer_no * 0.006),
        2
    )
FROM base_drugs b
CROSS JOIN generate_series(1, 50) AS g(manufacturer_no)
CROSS JOIN pack_sizes p
ORDER BY
    b.base_id,
    g.manufacturer_no,
    p.pack_size;

-- ============================================================
-- 6. ПОСТАВЩИКИ
-- ============================================================

INSERT INTO supplier (
    supplier_name,
    contact_info
)
VALUES
(
    'ООО «ВолгаФарм-Снаб» — учебный поставщик',
    'Казань; supply1@example.org'
),
(
    'ООО «МедЛогистика» — учебный поставщик',
    'Москва; supply2@example.org'
),
(
    'АО «РегионФармОпт» — учебный поставщик',
    'Самара; supply3@example.org'
),
(
    'ООО «Здоровье-Опт» — учебный поставщик',
    'Нижний Новгород; supply4@example.org'
),
(
    'ООО «ФармРезерв» — учебный поставщик',
    'Екатеринбург; supply5@example.org'
);

-- ============================================================
-- 7. ПОСТАВКИ — 1000 ЗАВЕРШЕННЫХ НАКЛАДНЫХ
-- ============================================================

INSERT INTO supply (
    supplier_id,
    user_id,
    supply_date,
    status
)
SELECT
    1 + ((g.i - 1) % 5),
    10 + ((g.i - 1) % 3),

    CASE
        WHEN g.i <= 500 THEN
            (CURRENT_DATE - 120)::TIMESTAMP
                + INTERVAL '8 hours'
                + (g.i % 60) * INTERVAL '1 minute'
        ELSE
            (
                CURRENT_DATE - 89
                + FLOOR(
                    (g.i - 501) * 88.0 / 499
                  )::INT
            )::TIMESTAMP
                + INTERVAL '8 hours'
    END,

    'completed'
FROM generate_series(1, 1000) AS g(i)
ORDER BY g.i;

-- ============================================================
-- 8. СОСТАВ ПОСТАВОК — 20 000 СТРОК
-- ============================================================

INSERT INTO supply_item (
    supply_id,
    medicine_id,
    quantity,
    purchase_price
)
SELECT
    s.supply_id,
    m.medicine_id,

    (4 + ((m.medicine_id + s.supply_id) % 5)) * 10,

    ROUND(
        m.price
        * (0.66 + ((m.medicine_id + s.supply_id) % 9) * 0.01),
        2
    )
FROM supply s
CROSS JOIN generate_series(1, 20) AS p(position_no)
JOIN medicines m
    ON m.medicine_id =
        (
            (
                (s.supply_id - 1) * 20
                + p.position_no - 1
            ) % 10000
        ) + 1
ORDER BY
    s.supply_id,
    p.position_no;

-- ============================================================
-- 9. ПАРТИИ — 40 000 СТРОК
-- ============================================================

INSERT INTO batches (
    supply_item_id,
    batch_number,
    quantity,
    expiry_date
)
SELECT
    si.supply_item_id,

    'SER-'
        || LPAD(si.supply_item_id::TEXT, 6, '0')
        || '-'
        || part.part_no,

    CASE
        WHEN part.part_no = 1 THEN si.quantity / 2
        ELSE si.quantity - si.quantity / 2
    END,

    s.supply_date::DATE
        + CASE
            WHEN part.part_no = 1
                THEN 100 + (si.supply_item_id % 101)
            ELSE 365 + (si.supply_item_id % 366)
          END

FROM supply_item si
JOIN supply s
    ON s.supply_id = si.supply_id
CROSS JOIN generate_series(1, 2) AS part(part_no)
ORDER BY
    si.supply_item_id,
    part.part_no;

-- ============================================================
-- 10. ИНДЕКСЫ ДЛЯ ГЕНЕРАТОРА И ПОСЛЕДУЮЩЕЙ РАБОТЫ
-- ============================================================

CREATE INDEX IF NOT EXISTS seed_supply_item_medicine_idx
    ON supply_item (medicine_id, supply_item_id);

CREATE INDEX IF NOT EXISTS seed_batches_supply_item_idx
    ON batches (supply_item_id, expiry_date, batch_id);

CREATE INDEX IF NOT EXISTS seed_sale_items_sale_idx
    ON sale_items (sale_id);

CREATE INDEX IF NOT EXISTS seed_sale_items_batch_idx
    ON sale_items (batch_id);

CREATE INDEX IF NOT EXISTS seed_prescription_items_prescription_idx
    ON prescription_items (prescription_id);

ANALYZE medicines;
ANALYZE supply;
ANALYZE supply_item;
ANALYZE batches;

-- ============================================================
-- 11. ПРОДАЖИ, РЕЦЕПТЫ И АУДИТ
-- ============================================================

DO $$
DECLARE
    v_rx_ids INT[];
    v_otc_ids INT[];
    v_pool INT[];
    v_chosen INT[];

    v_doctors TEXT[] := ARRAY[
        'Андреев Павел Сергеевич',
        'Беляева Наталья Викторовна',
        'Васильев Дмитрий Олегович',
        'Громова Елена Александровна',
        'Данилов Алексей Михайлович',
        'Егорова Марина Петровна',
        'Жуков Сергей Владимирович',
        'Захарова Ольга Николаевна',
        'Киселев Андрей Игоревич',
        'Лазарева Ирина Сергеевна',
        'Макаров Николай Павлович',
        'Орлова Татьяна Алексеевна',
        'Петров Роман Валерьевич',
        'Романова Светлана Андреевна',
        'Семенов Виктор Юрьевич',
        'Тихонова Людмила Борисовна',
        'Фролов Евгений Анатольевич',
        'Чернова Екатерина Ильинична',
        'Шестаков Михаил Аркадьевич',
        'Яковлева Вера Константиновна'
    ];

    v_i INT;
    v_j INT;
    v_lines INT;

    v_medicine_id INT;
    v_sale_id INT;
    v_prescription_id INT;
    v_user_id INT;

    v_requested INT;
    v_remaining INT;
    v_take INT;

    v_sale_date TIMESTAMP;
    v_issue_date DATE;
    v_expiry_date DATE;

    v_doctor TEXT;
    v_status TEXT;

    v_price NUMERIC(10, 2);
    v_total NUMERIC(10, 2);

    v_batch RECORD;
BEGIN
    SELECT array_agg(medicine_id ORDER BY medicine_id)
    INTO v_rx_ids
    FROM medicines
    WHERE is_prescription = TRUE;

    SELECT array_agg(medicine_id ORDER BY medicine_id)
    INTO v_otc_ids
    FROM medicines
    WHERE is_prescription = FALSE;

    IF COALESCE(cardinality(v_rx_ids), 0) = 0
       OR COALESCE(cardinality(v_otc_ids), 0) = 0 THEN
        RAISE EXCEPTION
            'Каталог должен содержать рецептурные и безрецептурные позиции';
    END IF;

    -- --------------------------------------------------------
    -- 11.1. Исторические продажи
    -- --------------------------------------------------------

    FOR v_i IN 1..15000 LOOP
        v_total := 0;
        v_prescription_id := NULL;
        v_chosen := ARRAY[]::INT[];

        v_user_id := 3 + ((v_i - 1) % 7);

        v_sale_date :=
            (CURRENT_DATE - 90 + ((v_i - 1) / 167))::TIMESTAMP
            + INTERVAL '9 hours'
            + ((v_i - 1) % 167) * INTERVAL '210 seconds';

        IF v_i % 3 = 0 THEN
            v_pool := v_rx_ids;
            v_lines := 1 + FLOOR(random() * 3)::INT;

            -- Дата выписки всегда не позже даты продажи.
            v_issue_date :=
                v_sale_date::DATE - FLOOR(random() * 8)::INT;

            -- expiry_date вычисляется из ОДНОЙ issue_date.
            v_expiry_date := v_issue_date + 30;

            v_doctor := v_doctors[
                1 + FLOOR(random() * cardinality(v_doctors))::INT
            ];

            INSERT INTO prescriptions (
                prescription_number,
                issue_date,
                expiry_date,
                doctor_name,
                status
            )
            VALUES (
                'RX-S-' || LPAD((v_i / 3)::TEXT, 6, '0'),
                v_issue_date,
                v_expiry_date,
                v_doctor,
                'active'
            )
            RETURNING prescription_id
            INTO v_prescription_id;
        ELSE
            v_pool := v_otc_ids;
            v_lines := 1 + FLOOR(random() * 4)::INT;
        END IF;

        INSERT INTO sales (
            user_id,
            prescription_id,
            sale_date,
            total_amount
        )
        VALUES (
            v_user_id,
            v_prescription_id,
            v_sale_date,
            0
        )
        RETURNING sale_id INTO v_sale_id;

        FOR v_j IN 1..v_lines LOOP
            -- Не допускаем повторения лекарства внутри чека.
            LOOP
                v_medicine_id := v_pool[
                    1 + FLOOR(random() * cardinality(v_pool))::INT
                ];

                EXIT WHEN NOT (v_medicine_id = ANY(v_chosen));
            END LOOP;

            v_chosen := array_append(v_chosen, v_medicine_id);

            v_requested := 1 + FLOOR(random() * 2)::INT;
            v_remaining := v_requested;

            SELECT price
            INTO STRICT v_price
            FROM medicines
            WHERE medicine_id = v_medicine_id;

            IF v_prescription_id IS NOT NULL THEN
                INSERT INTO prescription_items (
                    prescription_id,
                    medicine_id,
                    quantity
                )
                VALUES (
                    v_prescription_id,
                    v_medicine_id,
                    v_requested
                );
            END IF;

            FOR v_batch IN
                SELECT
                    b.batch_id,
                    b.quantity,
                    b.supply_item_id,
                    b.batch_number,
                    b.expiry_date
                FROM batches b
                JOIN supply_item si
                    ON si.supply_item_id = b.supply_item_id
                JOIN supply s
                    ON s.supply_id = si.supply_id
                WHERE si.medicine_id = v_medicine_id
                  AND s.status = 'completed'
                  AND s.supply_date <= v_sale_date
                  AND b.expiry_date >= v_sale_date::DATE
                  AND b.quantity > 0
                ORDER BY
                    b.expiry_date,
                    s.supply_date,
                    b.batch_id
                FOR UPDATE OF b
            LOOP
                v_take := LEAST(v_remaining, v_batch.quantity);

                UPDATE batches
                SET quantity = quantity - v_take
                WHERE batch_id = v_batch.batch_id;

                INSERT INTO sale_items (
                    sale_id,
                    batch_id,
                    quantity,
                    price
                )
                VALUES (
                    v_sale_id,
                    v_batch.batch_id,
                    v_take,
                    v_price
                );

                INSERT INTO audit_log (
                    table_name,
                    operation,
                    old_data,
                    new_data,
                    changed_by,
                    changed_at
                )
                VALUES (
                    'batches',
                    'UPDATE',

                    jsonb_build_object(
                        'batch_id', v_batch.batch_id,
                        'quantity', v_batch.quantity
                    ),

                    jsonb_build_object(
                        'batch_id', v_batch.batch_id,
                        'quantity', v_batch.quantity - v_take,
                        'sale_id', v_sale_id,
                        'reason', 'sale'
                    ),

                    v_user_id,
                    v_sale_date
                );

                v_total := v_total + v_take * v_price;
                v_remaining := v_remaining - v_take;

                EXIT WHEN v_remaining = 0;
            END LOOP;

            IF v_remaining > 0 THEN
                RAISE EXCEPTION
                    'Недостаточно товара: medicine_id=%, '
                    'sale_id=%, не хватает % упаковок',
                    v_medicine_id,
                    v_sale_id,
                    v_remaining;
            END IF;
        END LOOP;

        UPDATE sales
        SET total_amount = v_total
        WHERE sale_id = v_sale_id;

        IF v_prescription_id IS NOT NULL THEN
            UPDATE prescriptions
            SET status = 'dispensed'
            WHERE prescription_id = v_prescription_id;

            INSERT INTO audit_log (
                table_name,
                operation,
                old_data,
                new_data,
                changed_by,
                changed_at
            )
            VALUES (
                'prescriptions',
                'UPDATE',

                jsonb_build_object(
                    'prescription_id', v_prescription_id,
                    'status', 'active'
                ),

                jsonb_build_object(
                    'prescription_id', v_prescription_id,
                    'status', 'dispensed',
                    'sale_id', v_sale_id
                ),

                v_user_id,
                v_sale_date
            );
        END IF;

        IF v_i % 3000 = 0 THEN
            RAISE NOTICE 'Создано % из 15000 чеков', v_i;
        END IF;
    END LOOP;

    -- --------------------------------------------------------
    -- 11.2. Неиспользованные рецепты
    -- --------------------------------------------------------

    FOR v_i IN 1..5000 LOOP
        v_issue_date :=
            CURRENT_DATE - FLOOR(random() * 90)::INT;

        v_expiry_date := v_issue_date + 30;

        v_status := CASE
            WHEN v_expiry_date < CURRENT_DATE THEN 'expired'
            ELSE 'active'
        END;

        v_doctor := v_doctors[
            1 + FLOOR(random() * cardinality(v_doctors))::INT
        ];

        INSERT INTO prescriptions (
            prescription_number,
            issue_date,
            expiry_date,
            doctor_name,
            status
        )
        VALUES (
            'RX-U-' || LPAD(v_i::TEXT, 6, '0'),
            v_issue_date,
            v_expiry_date,
            v_doctor,
            v_status
        )
        RETURNING prescription_id INTO v_prescription_id;

        v_chosen := ARRAY[]::INT[];
        v_lines := 1 + FLOOR(random() * 3)::INT;

        FOR v_j IN 1..v_lines LOOP
            LOOP
                v_medicine_id := v_rx_ids[
                    1 + FLOOR(random() * cardinality(v_rx_ids))::INT
                ];

                EXIT WHEN NOT (v_medicine_id = ANY(v_chosen));
            END LOOP;

            v_chosen := array_append(v_chosen, v_medicine_id);

            INSERT INTO prescription_items (
                prescription_id,
                medicine_id,
                quantity
            )
            VALUES (
                v_prescription_id,
                v_medicine_id,
                1 + FLOOR(random() * 2)::INT
            );
        END LOOP;
    END LOOP;
END;
$$;

-- ============================================================
-- 12. АВТОМАТИЧЕСКИЕ ПРОВЕРКИ ПЕРЕД COMMIT
-- ============================================================

DO $$
BEGIN
    -- 12.1. Объём.
    IF (SELECT COUNT(*) FROM medicines) <> 10000 THEN
        RAISE EXCEPTION 'Ожидалось ровно 10000 лекарств';
    END IF;

    IF (SELECT COUNT(*) FROM sales) <> 15000 THEN
        RAISE EXCEPTION 'Ожидалось ровно 15000 чеков';
    END IF;

    IF (SELECT COUNT(*) FROM prescriptions) <> 10000 THEN
        RAISE EXCEPTION 'Ожидалось ровно 10000 рецептов';
    END IF;

    IF (SELECT COUNT(*) FROM supply_item) <> 20000 THEN
        RAISE EXCEPTION 'Ожидалось ровно 20000 строк поставок';
    END IF;

    IF (SELECT COUNT(*) FROM batches) <> 40000 THEN
        RAISE EXCEPTION 'Ожидалось ровно 40000 партий';
    END IF;

    -- 12.2. У каждого лекарства есть приход.
    IF EXISTS (
        SELECT 1
        FROM medicines m
        WHERE NOT EXISTS (
            SELECT 1
            FROM supply_item si
            WHERE si.medicine_id = m.medicine_id
        )
    ) THEN
        RAISE EXCEPTION 'Есть лекарство без поставок';
    END IF;

    -- 12.3. Нет пустых или неверно рассчитанных чеков.
    IF EXISTS (
        SELECT 1
        FROM sales s
        LEFT JOIN (
            SELECT
                sale_id,
                SUM(quantity * price) AS calculated_total
            FROM sale_items
            GROUP BY sale_id
        ) x ON x.sale_id = s.sale_id
        WHERE x.sale_id IS NULL
           OR s.total_amount IS DISTINCT FROM x.calculated_total
           OR s.total_amount <= 0
    ) THEN
        RAISE EXCEPTION 'Пустой чек или неверная сумма';
    END IF;

    -- 12.4. Баланс каждой строки поставки:
    -- приход = текущий остаток + все продажи.
    IF EXISTS (
        WITH sold_by_batch AS (
            SELECT
                batch_id,
                SUM(quantity) AS sold_quantity
            FROM sale_items
            GROUP BY batch_id
        )
        SELECT 1
        FROM supply_item si
        JOIN batches b
            ON b.supply_item_id = si.supply_item_id
        LEFT JOIN sold_by_batch sold
            ON sold.batch_id = b.batch_id
        GROUP BY si.supply_item_id, si.quantity
        HAVING SUM(
            b.quantity::BIGINT
            + COALESCE(sold.sold_quantity, 0)
        ) <> si.quantity
    ) THEN
        RAISE EXCEPTION 'Нарушен складской баланс';
    END IF;

    -- 12.5. Не продавали до поступления или после срока.
    IF EXISTS (
        SELECT 1
        FROM sale_items line
        JOIN sales sale
            ON sale.sale_id = line.sale_id
        JOIN batches b
            ON b.batch_id = line.batch_id
        JOIN supply_item si
            ON si.supply_item_id = b.supply_item_id
        JOIN supply incoming
            ON incoming.supply_id = si.supply_id
        WHERE incoming.status <> 'completed'
           OR incoming.supply_date > sale.sale_date
           OR b.expiry_date < sale.sale_date::DATE
    ) THEN
        RAISE EXCEPTION 'Нарушена хронология поступления/отпуска';
    END IF;

    -- 12.6. Корректные даты рецептов.
    IF EXISTS (
        SELECT 1
        FROM prescriptions
        WHERE expiry_date <> issue_date + 30
           OR issue_date > CURRENT_DATE
    ) THEN
        RAISE EXCEPTION 'Некорректные даты рецепта';
    END IF;

    -- 12.7. Использованный рецепт действовал при продаже.
    IF EXISTS (
        SELECT 1
        FROM sales s
        JOIN prescriptions p
            ON p.prescription_id = s.prescription_id
        WHERE s.sale_date::DATE < p.issue_date
           OR s.sale_date::DATE > p.expiry_date
           OR p.status <> 'dispensed'
    ) THEN
        RAISE EXCEPTION 'Нарушен срок или статус использованного рецепта';
    END IF;

    -- 12.8. Каждый рецепт используется не более одного раза.
    IF EXISTS (
        SELECT prescription_id
        FROM sales
        WHERE prescription_id IS NOT NULL
        GROUP BY prescription_id
        HAVING COUNT(*) > 1
    ) THEN
        RAISE EXCEPTION 'Один рецепт использован несколько раз';
    END IF;

    -- 12.9. Статусы неиспользованных рецептов.
    IF EXISTS (
        SELECT 1
        FROM prescriptions p
        WHERE NOT EXISTS (
            SELECT 1
            FROM sales s
            WHERE s.prescription_id = p.prescription_id
        )
        AND (
            p.status IS DISTINCT FROM
                CASE
                    WHEN p.expiry_date < CURRENT_DATE
                        THEN 'expired'
                    ELSE 'active'
                END
        )
    ) THEN
        RAISE EXCEPTION 'Неверный статус неиспользованного рецепта';
    END IF;

    -- 12.10. Нет рецептурных продаж без рецепта.
    IF EXISTS (
        SELECT 1
        FROM sale_items line
        JOIN sales s
            ON s.sale_id = line.sale_id
        JOIN batches b
            ON b.batch_id = line.batch_id
        JOIN supply_item si
            ON si.supply_item_id = b.supply_item_id
        JOIN medicines m
            ON m.medicine_id = si.medicine_id
        WHERE m.is_prescription = TRUE
          AND s.prescription_id IS NULL
    ) THEN
        RAISE EXCEPTION 'Рецептурный препарат продан без рецепта';
    END IF;

    -- 12.11. Состав использованного рецепта точно совпадает

    IF EXISTS (
        WITH expected AS (
            SELECT
                s.sale_id,
                pi.medicine_id,
                SUM(pi.quantity) AS qty
            FROM sales s
            JOIN prescription_items pi
                ON pi.prescription_id = s.prescription_id
            GROUP BY s.sale_id, pi.medicine_id
        ),
        actual AS (
            SELECT
                s.sale_id,
                incoming.medicine_id,
                SUM(line.quantity) AS qty
            FROM sales s
            JOIN sale_items line
                ON line.sale_id = s.sale_id
            JOIN batches b
                ON b.batch_id = line.batch_id
            JOIN supply_item incoming
                ON incoming.supply_item_id = b.supply_item_id
            WHERE s.prescription_id IS NOT NULL
            GROUP BY s.sale_id, incoming.medicine_id
        )
        SELECT 1
        FROM expected e
        FULL JOIN actual a
            ON a.sale_id = e.sale_id
           AND a.medicine_id = e.medicine_id
        WHERE e.qty IS DISTINCT FROM a.qty
    ) THEN
        RAISE EXCEPTION 'Состав продажи не совпадает с рецептом';
    END IF;

    -- 12.12. Отрицательных остатков быть не должно.
    IF EXISTS (
        SELECT 1
        FROM batches
        WHERE quantity < 0
    ) THEN
        RAISE EXCEPTION 'Обнаружен отрицательный остаток';
    END IF;

    RAISE NOTICE 'Все встроенные проверки успешно пройдены';
END;
$$;

COMMIT;

-- Обновляем статистику планировщика после загрузки.
ANALYZE roles;
ANALYZE users;
ANALYZE categories;
ANALYZE medicines;
ANALYZE supplier;
ANALYZE supply;
ANALYZE supply_item;
ANALYZE batches;
ANALYZE prescriptions;
ANALYZE prescription_items;
ANALYZE sales;
ANALYZE sale_items;
ANALYZE audit_log;
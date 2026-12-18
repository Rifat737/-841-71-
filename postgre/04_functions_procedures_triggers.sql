--Функция 1. Функция FEFO-продажи

CREATE OR REPLACE FUNCTION sell_medicine_fefo(
    p_sale_id INT,
    p_medicine_id INT,
    p_quantity INT
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_remaining INT := p_quantity;
    v_take INT;
    v_price NUMERIC(10, 2);
    v_sale_date TIMESTAMP;
    v_prescription_id INT;
    v_batch RECORD;
BEGIN
    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'Количество товара должно быть положительным';
    END IF;

    SELECT
        s.sale_date,
        s.prescription_id
    INTO
        v_sale_date,
        v_prescription_id
    FROM sales s
    WHERE s.sale_id = p_sale_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Продажа % не найдена', p_sale_id;
    END IF;

    SELECT price
    INTO STRICT v_price
    FROM medicines
    WHERE medicine_id = p_medicine_id;

    FOR v_batch IN
        SELECT
            b.batch_id,
            b.quantity,
            b.expiry_date
        FROM batches b
        JOIN supply_item si
            ON si.supply_item_id = b.supply_item_id
        JOIN supply s
            ON s.supply_id = si.supply_id
        WHERE si.medicine_id = p_medicine_id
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
        EXIT WHEN v_remaining = 0;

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
            p_sale_id,
            v_batch.batch_id,
            v_take,
            v_price
        );

        v_remaining := v_remaining - v_take;
    END LOOP;

    IF v_remaining > 0 THEN
        RAISE EXCEPTION
            'Недостаточный остаток препарата %. Не хватает % упаковок',
            p_medicine_id,
            v_remaining;
    END IF;

    UPDATE sales
    SET total_amount = (
        SELECT COALESCE(SUM(quantity * price), 0)
        FROM sale_items
        WHERE sale_id = p_sale_id
    )
    WHERE sale_id = p_sale_id;
END;
$$;

--Функция 2. Функция получения остатка

CREATE OR REPLACE FUNCTION get_medicine_stock(
    p_medicine_id INT
)
RETURNS BIGINT
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(SUM(b.quantity), 0)::BIGINT
    FROM batches b
    JOIN supply_item si
        ON si.supply_item_id = b.supply_item_id
    JOIN supply s
        ON s.supply_id = si.supply_id
    WHERE si.medicine_id = p_medicine_id
      AND s.status = 'completed'
      AND b.expiry_date >= CURRENT_DATE;
$$;

--Функция 3. Расчет маржи

CREATE OR REPLACE FUNCTION get_medicine_margin(
    p_medicine_id INT
)
RETURNS NUMERIC(12, 2)
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(
        AVG(m.price - si.purchase_price),
        0
    )::NUMERIC(12, 2)
    FROM medicines m
    JOIN supply_item si
        ON si.medicine_id = m.medicine_id
    WHERE m.medicine_id = p_medicine_id;
$$;

--Функция 4. Получение суммы поставки

CREATE OR REPLACE FUNCTION get_supply_total(
    p_supply_id INT
)
RETURNS NUMERIC(14, 2)
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(
        SUM(quantity * purchase_price),
        0
    )::NUMERIC(14, 2)
    FROM supply_item
    WHERE supply_id = p_supply_id;
$$;

--Процедура 1. Закрытие просроченных рецептов

CREATE OR REPLACE PROCEDURE close_expired_prescriptions()
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE prescriptions
    SET status = 'expired'
    WHERE status = 'active'
      AND expiry_date < CURRENT_DATE;
END;
$$;

--Процедура 2. Списание просроченных партий

CREATE OR REPLACE PROCEDURE write_off_expired_batches()
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO audit_log (
        table_name,
        operation,
        old_data,
        new_data,
        changed_by
    )
    SELECT
        'batches',
        'WRITE_OFF',
        jsonb_build_object(
            'batch_id', b.batch_id,
            'batch_number', b.batch_number,
            'quantity', b.quantity,
            'expiry_date', b.expiry_date
        ),
        jsonb_build_object(
            'batch_id', b.batch_id,
            'quantity', 0,
            'reason', 'expired'
        ),
        NULL
    FROM batches b
    WHERE b.expiry_date < CURRENT_DATE
      AND b.quantity > 0;

    UPDATE batches
    SET quantity = 0
    WHERE expiry_date < CURRENT_DATE
      AND quantity > 0;
END;
$$;

--Процедура 3. Возврат продажи

CREATE OR REPLACE PROCEDURE refund_sale(
    p_sale_id INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_item RECORD;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM sales
        WHERE sale_id = p_sale_id
    ) THEN
        RAISE EXCEPTION 'Продажа % не найдена', p_sale_id;
    END IF;

    FOR v_item IN
        SELECT batch_id, quantity
        FROM sale_items
        WHERE sale_id = p_sale_id
    LOOP
        UPDATE batches
        SET quantity = quantity + v_item.quantity
        WHERE batch_id = v_item.batch_id;
    END LOOP;

    INSERT INTO audit_log (
        table_name,
        operation,
        old_data,
        new_data
    )
    SELECT
        'sales',
        'REFUND',
        jsonb_build_object(
            'sale_id', sale_id,
            'total_amount', total_amount
        ),
        jsonb_build_object(
            'sale_id', sale_id,
            'status', 'refunded'
        )
    FROM sales
    WHERE sale_id = p_sale_id;

    DELETE FROM sales
    WHERE sale_id = p_sale_id;
END;
$$;



--Триггер 1. Проверка корректности строки продажи

CREATE OR REPLACE FUNCTION trg_validate_sale_item()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_expiry_date DATE;
    v_sale_date TIMESTAMP;
    v_medicine_id INT;
    v_is_prescription BOOLEAN;
    v_prescription_id INT;
    v_prescription_status VARCHAR(20);
    v_prescription_expiry DATE;
    v_prescription_issue DATE;
BEGIN
    SELECT
        b.expiry_date,
        m.medicine_id,
        m.is_prescription
    INTO
        v_expiry_date,
        v_medicine_id,
        v_is_prescription
    FROM batches b
    JOIN supply_item si
        ON si.supply_item_id = b.supply_item_id
    JOIN medicines m
        ON m.medicine_id = si.medicine_id
    WHERE b.batch_id = NEW.batch_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Партия с идентификатором % не найдена',
            NEW.batch_id;
    END IF;

    SELECT
        s.sale_date,
        s.prescription_id
    INTO
        v_sale_date,
        v_prescription_id
    FROM sales s
    WHERE s.sale_id = NEW.sale_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Продажа с идентификатором % не найдена',
            NEW.sale_id;
    END IF;

    IF v_expiry_date < v_sale_date::DATE THEN
        RAISE EXCEPTION
            'Запрещена продажа просроченной партии %',
            NEW.batch_id;
    END IF;

    IF v_is_prescription THEN
        IF v_prescription_id IS NULL THEN
            RAISE EXCEPTION
                'Рецептурный препарат нельзя продать без рецепта';
        END IF;

        SELECT
            p.status,
            p.issue_date,
            p.expiry_date
        INTO
            v_prescription_status,
            v_prescription_issue,
            v_prescription_expiry
        FROM prescriptions p
        WHERE p.prescription_id = v_prescription_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'Рецепт с идентификатором % не найден',
                v_prescription_id;
        END IF;

        IF v_prescription_status <> 'active' THEN
            RAISE EXCEPTION
                'Рецепт % не имеет статуса active',
                v_prescription_id;
        END IF;

        IF v_sale_date::DATE NOT BETWEEN
           v_prescription_issue AND v_prescription_expiry THEN
            RAISE EXCEPTION
                'Продажа выполнена за пределами срока действия рецепта';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM prescription_items pi
            WHERE pi.prescription_id = v_prescription_id
              AND pi.medicine_id = v_medicine_id
        ) THEN
            RAISE EXCEPTION
                'Препарат % отсутствует в составе рецепта %',
                v_medicine_id,
                v_prescription_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS validate_sale_item ON sale_items;

CREATE TRIGGER validate_sale_item
BEFORE INSERT ON sale_items
FOR EACH ROW
EXECUTE FUNCTION trg_validate_sale_item();


--Триггер 2. Аудит изменения ценаы
CREATE OR REPLACE FUNCTION trg_audit_medicine_price()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.price IS DISTINCT FROM NEW.price THEN
        INSERT INTO audit_log (
            table_name,
            operation,
            old_data,
            new_data,
            changed_by
        )
        VALUES (
            'medicines',
            'UPDATE',
            jsonb_build_object(
                'medicine_id', OLD.medicine_id,
                'price', OLD.price,
                'name', OLD.name
            ),
            jsonb_build_object(
                'medicine_id', NEW.medicine_id,
                'price', NEW.price,
                'name', NEW.name
            ),
            NULL
        );
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS audit_medicine_price ON medicines;

CREATE TRIGGER audit_medicine_price
AFTER UPDATE ON medicines
FOR EACH ROW
EXECUTE FUNCTION trg_audit_medicine_price();

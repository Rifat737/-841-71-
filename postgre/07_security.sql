CREATE ROLE role_admin LOGIN PASSWORD 'admin123';
CREATE ROLE role_pharmacist LOGIN PASSWORD 'pharm123';
CREATE ROLE role_warehouse LOGIN PASSWORD 'wh123';

-- Админ может всё
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO role_admin;

-- Провизор может только читать и продавать
GRANT SELECT, INSERT ON sales, sale_items TO role_pharmacist;
GRANT SELECT ON medicines, batches TO role_pharmacist;

-- Менеджер склада может только принимать товар
GRANT SELECT, INSERT, UPDATE ON supply, supply_item, batches TO role_warehouse;

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pharmacy_admin') THEN
        CREATE ROLE pharmacy_admin NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pharmacy_pharmacist') THEN
        CREATE ROLE pharmacy_pharmacist NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'pharmacy_warehouse') THEN
        CREATE ROLE pharmacy_warehouse NOLOGIN;
    END IF;
END $$;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC;

GRANT USAGE ON SCHEMA public
TO pharmacy_admin, pharmacy_pharmacist, pharmacy_warehouse;

GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO pharmacy_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO pharmacy_admin;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO pharmacy_admin;
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA public TO pharmacy_admin;

GRANT SELECT ON
    medicines, categories, batches, prescriptions, prescription_items,
    v_inventory, v_expiring_batches, v_price_list, v_active_prescriptions
TO pharmacy_pharmacist;
GRANT SELECT, INSERT, UPDATE ON sales TO pharmacy_pharmacist;
GRANT USAGE, SELECT ON SEQUENCE sales_sale_id_seq TO pharmacy_pharmacist;
GRANT EXECUTE ON FUNCTION sell_medicine_fefo(INT, INT, INT)
TO pharmacy_pharmacist;

GRANT SELECT ON medicines, categories, supplier, supply, supply_item, batches
TO pharmacy_warehouse;
GRANT INSERT, UPDATE ON supplier, supply, supply_item, batches
TO pharmacy_warehouse;
GRANT USAGE, SELECT ON SEQUENCE
    supplier_supplier_id_seq, supply_supply_id_seq,
    supply_item_supply_item_id_seq, batches_batch_id_seq
TO pharmacy_warehouse;
GRANT EXECUTE ON PROCEDURE write_off_expired_batches()
TO pharmacy_warehouse;

-- Пример демонстрационных учетных записей:
-- CREATE ROLE demo_admin LOGIN PASSWORD 'replace_before_use';
-- GRANT pharmacy_admin TO demo_admin;
-- CREATE ROLE demo_pharmacist LOGIN PASSWORD 'replace_before_use';
-- GRANT pharmacy_pharmacist TO demo_pharmacist;
-- CREATE ROLE demo_warehouse LOGIN PASSWORD 'replace_before_use';
-- GRANT pharmacy_warehouse TO demo_warehouse;
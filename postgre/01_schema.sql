-- 1. Роли
CREATE TABLE roles (
    role_id SERIAL PRIMARY KEY,
    role_name VARCHAR(50) UNIQUE NOT NULL
);

-- 2. Пользователи
CREATE TABLE users (
    user_id SERIAL PRIMARY KEY,
    role_id INT REFERENCES roles(role_id),
    username VARCHAR(50) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    full_name VARCHAR(100) NOT NULL
);

-- 3. Иерархия категорий (1+ иерархия)
CREATE TABLE categories (
    category_id SERIAL PRIMARY KEY,
    parent_id INT REFERENCES categories(category_id),
    category_name VARCHAR(100) NOT NULL
);

-- 4. Лекарства
CREATE TABLE medicines (
    medicine_id SERIAL PRIMARY KEY,
    category_id INT REFERENCES categories(category_id),
    name VARCHAR(100) NOT NULL,
    is_prescription BOOLEAN DEFAULT FALSE,
    price NUMERIC(10, 2) NOT NULL CHECK (price >= 0)
);

-- 5. Поставщики
CREATE TABLE supplier (
    supplier_id SERIAL PRIMARY KEY,
    supplier_name VARCHAR(100) NOT NULL,
    contact_info TEXT
);

-- 6. Поставки (статусы)
CREATE TABLE supply (
    supply_id SERIAL PRIMARY KEY,
    supplier_id INT REFERENCES supplier(supplier_id),
    user_id INT REFERENCES users(user_id),
    supply_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'cancelled'))
);

-- 7. Состав поставки (M:N №1: Поставка - Лекарство)
CREATE TABLE supply_item (
    supply_item_id SERIAL PRIMARY KEY,
    supply_id INT REFERENCES supply(supply_id) ON DELETE CASCADE,
    medicine_id INT REFERENCES medicines(medicine_id),
    quantity INT NOT NULL CHECK (quantity > 0),
    purchase_price NUMERIC(10, 2) NOT NULL
);

-- 8. Серии/Партии (для FEFO)
CREATE TABLE batches (
    batch_id SERIAL PRIMARY KEY,
    supply_item_id INT REFERENCES supply_item(supply_item_id),
    batch_number VARCHAR(50) NOT NULL,
    quantity INT NOT NULL CHECK (quantity >= 0),
    expiry_date DATE NOT NULL -- Срок годности
);

-- 9. Рецепты (статусы)
CREATE TABLE prescriptions (
    prescription_id SERIAL PRIMARY KEY,
    prescription_number VARCHAR(50) UNIQUE NOT NULL,
    issue_date DATE NOT NULL,
    expiry_date DATE NOT NULL,
    doctor_name VARCHAR(100),
    status VARCHAR(20) DEFAULT 'active' CHECK (status IN ('active', 'dispensed', 'expired'))
);

-- 10. Состав рецепта (M:N №2: Рецепт - Лекарство)
CREATE TABLE prescription_items (
    prescription_item_id SERIAL PRIMARY KEY,
    prescription_id INT REFERENCES prescriptions(prescription_id) ON DELETE CASCADE,
    medicine_id INT REFERENCES medicines(medicine_id),
    quantity INT NOT NULL
);

-- 11. Продажи
CREATE TABLE sales (
    sale_id SERIAL PRIMARY KEY,
    user_id INT REFERENCES users(user_id),
    prescription_id INT REFERENCES prescriptions(prescription_id),
    sale_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    total_amount NUMERIC(10, 2) DEFAULT 0 CHECK (total_amount >= 0)
);

-- 12. Состав продажи (M:N №3: Продажа - Партия)
CREATE TABLE sale_items (
    sale_item_id SERIAL PRIMARY KEY,
    sale_id INT REFERENCES sales(sale_id) ON DELETE CASCADE,
    batch_id INT REFERENCES batches(batch_id),
    quantity INT NOT NULL CHECK (quantity > 0),
    price NUMERIC(10, 2) NOT NULL
);

-- 13. Аудит (История изменений)
CREATE TABLE audit_log (
    log_id SERIAL PRIMARY KEY,
    table_name VARCHAR(50),
    operation VARCHAR(10),
    old_data JSONB,
    new_data JSONB,
    changed_by INT REFERENCES users(user_id),
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
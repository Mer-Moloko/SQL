/* ============================================================================
   ПРОЕКТ: База данных кофейни «Бодрое утро»
   СУБД: PostgreSQL
   ФАЙЛ: build.sql (Сборка схемы, ограничений и наполнение тестовыми данными)
   
   ОГЛАВЛЕНИЕ:
   1. Очистка старых объектов (DROP в обратном порядке зависимостей)
   2. Создание таблиц и ограничений (Схема)
   3. Наполнение таблиц реалистичными данными (INSERT)
   4. Резервное копирование таблицы через INSERT ... SELECT
   5. Проверка объёмов данных (SELECT COUNT)
   6. Проверка щита ограничений (тестовые выстрелы в комментариях)
============================================================================ */

-- ============================================================================
-- 1. ОЧИСТКА СТАРЫХ ОБЪЕКТОВ
-- Удаляем строго в обратном порядке: сначала дочерние (где есть внешние ключи),
-- затем родительские, иначе PostgreSQL выдаст ошибку зависимостей.
-- ============================================================================
DROP VIEW IF EXISTS v_safe_customers CASCADE;
DROP VIEW IF EXISTS v_order_receipts CASCADE;
DROP VIEW IF EXISTS v_popular_drinks CASCADE;
DROP VIEW IF EXISTS v_barista_stats CASCADE;

DROP TABLE IF EXISTS menu_items_backup;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS menu_items;
DROP TABLE IF EXISTS baristas;
DROP TABLE IF EXISTS customers;


-- ============================================================================
-- 2. СОЗДАНИЕ ТАБЛИЦ И ОГРАНИЧЕНИЙ
-- ============================================================================

-- Таблица 1: Клиенты кофейни
CREATE TABLE customers (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    phone       VARCHAR(20)  NOT NULL UNIQUE, -- Уникальный телефон: один аккаунт на номер
    bonus_points INT         NOT NULL DEFAULT 0 CHECK (bonus_points >= 0) -- Бонусы не могут уйти в минус
);

-- Таблица 2: Бариста (сотрудники)
CREATE TABLE baristas (
    barista_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    shift_type  VARCHAR(20)  NOT NULL CHECK (shift_type IN ('Утренняя', 'Вечерняя', 'Полный день')),
    hourly_rate NUMERIC(10, 2) NOT NULL DEFAULT 300.00 CHECK (hourly_rate > 0)
);

-- Таблица 3: Меню (напитки и десерты)
CREATE TABLE menu_items (
    item_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title       VARCHAR(100) NOT NULL UNIQUE, -- Нельзя завести две позиции с одинаковым названием
    category    VARCHAR(50)  NOT NULL CHECK (category IN ('Кофе', 'Чай', 'Выпечка', 'Десерты')),
    price       NUMERIC(10, 2) NOT NULL CHECK (price > 0) -- Цена строго больше нуля
);

-- Таблица 4: Заказы (главная таблица транзакций)
CREATE TABLE orders (
    order_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- ON DELETE SET NULL: если клиент удалит аккаунт, чек в бухгалтерии останется анонимным
    customer_id  BIGINT REFERENCES customers(customer_id) ON DELETE SET NULL,
    -- ON DELETE RESTRICT: нельзя удалить бариста из базы, если на нём числятся закрытые заказы
    barista_id   BIGINT NOT NULL REFERENCES baristas(barista_id) ON DELETE RESTRICT,
    created_at   TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    -- Осмысленный NULL: пока заказ готовится на баре, время выдачи неизвестно (NULL)
    completed_at TIMESTAMP NULL CHECK (completed_at IS NULL OR completed_at >= created_at),
    promo_code   VARCHAR(30) NULL -- Осмысленный NULL: промокод применён не к каждому заказу
);

-- Таблица 5: Состав заказа (связывает заказы и меню, формирует цепочку из 3+ таблиц)
CREATE TABLE order_items (
    order_item_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- ON DELETE CASCADE: если удаляется сам заказ, его строки удаляются автоматически
    order_id      BIGINT NOT NULL REFERENCES orders(order_id) ON DELETE CASCADE,
    -- ON DELETE RESTRICT: нельзя удалить позицию из меню, если она уже пробита в чеках
    item_id       BIGINT NOT NULL REFERENCES menu_items(item_id) ON DELETE RESTRICT,
    quantity      INT    NOT NULL DEFAULT 1 CHECK (quantity > 0)
);


-- ============================================================================
-- 3. НАПОЛНЕНИЕ ДАННЫМИ
-- ============================================================================

-- Клиенты (6 строк)
INSERT INTO customers (full_name, phone, bonus_points) VALUES
('Алексей Смирнов',   '+79181112233', 150),
('Мария Иванова',     '+79182223344', 320),
('Дмитрий Козлов',    '+79183334455', 0),
('Елена Соколова',    '+79184445566', 540),
('Артём Новиков',     '+79185556677', 80),
('Ольга Морозова',    '+79186667788', 210);

-- Бариста (5 строк)
INSERT INTO baristas (full_name, shift_type, hourly_rate) VALUES
('Анна Волкова',      'Утренняя',    350.00),
('Игорь Лебедев',     'Вечерняя',    350.00),
('София Ротару',      'Полный день', 400.00),
('Максим Зайцев',     'Утренняя',    320.00),
('Виктория Павлова',  'Вечерняя',    330.00);

-- Меню (7 строк)
INSERT INTO menu_items (title, category, price) VALUES
('Капучино 300 мл',       'Кофе',    220.00),
('Латте Карамельный',     'Кофе',    260.00),
('Раф Ванильный',         'Кофе',    290.00),
('Эспрессо двойной',      'Кофе',    160.00),
('Чай Облепиховый',       'Чай',     240.00),
('Круассан с миндалём',   'Выпечка', 190.00),
('Чизкейк Нью-Йорк',      'Десерты', 280.00);

-- Заказы (15 строк — требование для главной таблицы)
-- В заказах 14 и 15 поле completed_at = NULL (заказы прямо сейчас готовятся)
INSERT INTO orders (customer_id, barista_id, created_at, completed_at, promo_code) VALUES
(1,    1, '2026-12-01 08:15:00', '2026-12-01 08:20:00', NULL),
(2,    1, '2026-12-01 09:05:00', '2026-12-01 09:11:00', 'MORNING10'),
(NULL, 1, '2026-12-01 10:30:00', '2026-12-01 10:34:00', NULL), -- Гость без карты лояльности
(3,    2, '2026-12-01 17:10:00', '2026-12-01 17:16:00', NULL),
(4,    2, '2026-12-01 18:45:00', '2026-12-01 18:52:00', 'SWEET20'),
(1,    3, '2026-12-02 11:00:00', '2026-12-02 11:05:00', NULL),
(5,    3, '2026-12-02 13:20:00', '2026-12-02 13:27:00', NULL),
(6,    4, '2026-12-03 08:40:00', '2026-12-03 08:44:00', 'MORNING10'),
(2,    4, '2026-12-03 09:50:00', '2026-12-03 09:55:00', NULL),
(NULL, 5, '2026-12-03 19:15:00', '2026-12-03 19:20:00', NULL),
(4,    5, '2026-12-04 20:00:00', '2026-12-04 20:07:00', 'WINTER'),
(3,    1, '2026-12-05 08:55:00', '2026-12-05 09:01:00', NULL),
(6,    3, '2026-12-05 14:10:00', '2026-12-05 14:15:00', NULL),
(1,    2, '2026-12-06 16:00:00', NULL,                  NULL), -- В процессе приготовления
(5,    2, '2026-12-06 16:02:00', NULL,                  'WELCOME'); -- В процессе приготовления

-- Состав заказов (18 строк)
INSERT INTO order_items (order_id, item_id, quantity) VALUES
(1,  1, 1), (1,  6, 1),
(2,  2, 2),
(3,  4, 1),
(4,  3, 1), (4,  7, 1),
(5,  5, 1), (5,  7, 2),
(6,  1, 2),
(7,  2, 1), (7,  6, 1),
(8,  1, 1),
(9,  3, 1),
(10, 4, 2),
(11, 5, 1), (11, 6, 1),
(12, 1, 1),
(13, 2, 1),
(14, 3, 2),
(15, 1, 1);


-- ============================================================================
-- 4. РЕЗЕРВНОЕ КОПИРОВАНИЕ ТАБЛИЦЫ (Требование Чекпоинта 2)
-- ============================================================================
CREATE TABLE menu_items_backup (
    item_id  BIGINT PRIMARY KEY,
    title    VARCHAR(100) NOT NULL,
    category VARCHAR(50)  NOT NULL,
    price    NUMERIC(10, 2) NOT NULL
);

INSERT INTO menu_items_backup (item_id, title, category, price)
SELECT item_id, title, category, price FROM menu_items;


-- ============================================================================
-- 5. ПРОВЕРКА ОБЪЁМОВ ДАННЫХ
-- ============================================================================
SELECT 'customers'         AS table_name, COUNT(*) AS rows_count FROM customers
UNION ALL
SELECT 'baristas',          COUNT(*) FROM baristas
UNION ALL
SELECT 'menu_items',        COUNT(*) FROM menu_items
UNION ALL
SELECT 'menu_items_backup', COUNT(*) FROM menu_items_backup
UNION ALL
SELECT 'orders',            COUNT(*) FROM orders
UNION ALL
SELECT 'order_items',       COUNT(*) FROM order_items;

/* РЕАЛЬНЫЙ ВЫВОД СУБД (вставьте свой после запуска):
   customers: 6
   baristas: 5
   menu_items: 7
   menu_items_backup: 7
   orders: 15
   order_items: 18
*/


-- ============================================================================
-- 6. ПРОВЕРКА ЩИТА ОГРАНИЧЕНИЙ (Выстрелы для Чекпоинта 1)
-- Раскомментируйте по одной строке, запустите и вставьте текст ошибки ниже.
-- ============================================================================

-- Тест 1: Нарушение UNIQUE (дубль телефона клиента)
-- INSERT INTO customers (full_name, phone) VALUES ('Тест Дубль', '+79181112233');
-- ОЖИДАЕМЫЙ ОТКАЗ: ERROR: duplicate key value violates unique constraint "customers_phone_key"

-- Тест 2: Нарушение CHECK (отрицательная цена в меню)
-- INSERT INTO menu_items (title, category, price) VALUES ('Бесплатный кофе', 'Кофе', -50.00);
-- ОЖИДАЕМЫЙ ОТКАЗ: ERROR: new row for relation "menu_items" violates check constraint "menu_items_price_check"

-- Тест 3: Нарушение NOT NULL (заказ без бариста)
-- INSERT INTO orders (customer_id, barista_id) VALUES (1, NULL);
-- ОЖИДАЕМЫЙ ОТКАЗ: ERROR: null value in column "barista_id" of relation "orders" violates not-null constraint

-- Тест 4: Нарушение внешнего ключа ON DELETE RESTRICT (попытка удалить бариста с заказами)
-- DELETE FROM baristas WHERE barista_id = 1;
-- ОЖИДАЕМЫЙ ОТКАЗ: ERROR: update or delete on table "baristas" violates foreign key constraint "orders_barista_id_fkey" on table "orders"

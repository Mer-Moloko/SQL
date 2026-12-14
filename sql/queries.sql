/* ============================================================================
   ПРОЕКТ: База данных кофейни «Бодрое утро»
   ФАЙЛ: queries.sql (Запросы, представления, индексы и правки по правилу двух шагов)
   
   ОГЛАВЛЕНИЕ:
   1. Аналитические запросы (8 вопросов предметной области)
   2. Вид-меню (3 представления) и Вид-форма (красивые даты и суммы)
   3. Индекс и сравнение плана запроса (EXPLAIN ANALYZE)
   4. Массовые правки по правилу двух шагов (SELECT -> UPDATE / DELETE)
============================================================================ */

-- ============================================================================
-- 1. ЗАПРОСЫ-ОТВЕТЫ НА ВОПРОСЫ КОФЕЙНИ (минимум 8 штук)
-- ============================================================================

-- Вопрос 1 (JOIN из 3 таблиц): Какие позиции заказал каждый клиент и сколько штук?
 

-- Вопрос 2 (JOIN из 4 таблиц + агрегат): Полный чек по каждому заказу с именем бариста
SELECT 
    o.order_id,
    b.full_name AS barista,
    COALESCE(c.full_name, 'Гость') AS client,
    SUM(m.price * oi.quantity) AS total_check
FROM orders o
JOIN baristas b ON o.barista_id = b.barista_id
LEFT JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN menu_items m ON oi.item_id = m.item_id
GROUP BY o.order_id, b.full_name, c.full_name
ORDER BY total_check DESC;

-- Вопрос 3 (GROUP BY + агрегат): Сколько заказов принял каждый бариста?
SELECT 
    b.full_name AS barista_name,
    b.shift_type,
    COUNT(o.order_id) AS orders_count
FROM baristas b
LEFT JOIN orders o ON b.barista_id = o.barista_id
GROUP BY b.barista_id, b.full_name, b.shift_type
ORDER BY orders_count DESC;

-- Вопрос 4 (GROUP BY + HAVING): Какие позиции меню заказали больше 2 раз за всё время?
-- Разница WHERE и HAVING: WHERE фильтрует строки ДО группировки, HAVING — уже сгруппированные итоги.
SELECT 
    m.title,
    m.category,
    SUM(oi.quantity) AS total_sold
FROM menu_items m
JOIN order_items oi ON m.item_id = oi.item_id
GROUP BY m.item_id, m.title, m.category
HAVING SUM(oi.quantity) > 2
ORDER BY total_sold DESC;

-- Вопрос 5 (Сортировка по двум колонкам): Каталог меню по категориям и убыванию цены
SELECT title, category, price
FROM menu_items
ORDER BY category ASC, price DESC;

-- Вопрос 6 (Поиск по части текста LIKE / ILIKE): Найти все кофейные напитки и десерты со словом «Карамель» или «Ваниль»
SELECT title, category, price
FROM menu_items
WHERE title ILIKE '%карамель%' OR title ILIKE '%ваниль%';

-- Вопрос 7 (Осмысленный NULL): Какие заказы прямо сейчас готовятся на баре (ещё не выданы)?
SELECT 
    o.order_id,
    b.full_name AS barista,
    o.created_at
FROM orders o
JOIN baristas b ON o.barista_id = b.barista_id
WHERE o.completed_at IS NULL;

-- Вопрос 8 (CTE / Подзапрос): Клиенты, у которых бонусов больше среднего по кофейне
WITH avg_bonus AS (
    SELECT AVG(bonus_points) AS mean_points FROM customers
)
SELECT 
    full_name,
    bonus_points,
    ROUND((SELECT mean_points FROM avg_bonus), 1) AS average_in_shop
FROM customers
WHERE bonus_points > (SELECT mean_points FROM avg_bonus)
ORDER BY bonus_points DESC;


-- ============================================================================
-- 2. ПРЕДСТАВЛЕНИЯ: ВИД-МЕНЮ (3 ШТУКИ) И ВИД-ФОРМА
-- ============================================================================

-- Вид-меню 1: Топ популярных позиций
CREATE OR REPLACE VIEW v_popular_drinks AS
SELECT 
    m.title,
    m.category,
    COALESCE(SUM(oi.quantity), 0) AS total_portions
FROM menu_items m
LEFT JOIN order_items oi ON m.item_id = oi.item_id
GROUP BY m.item_id, m.title, m.category
ORDER BY total_portions DESC;

-- Вид-меню 2: Сводка по сменам бариста
CREATE OR REPLACE VIEW v_barista_stats AS
SELECT 
    b.full_name,
    b.shift_type,
    COUNT(o.order_id) AS total_orders
FROM baristas b
LEFT JOIN orders o ON b.barista_id = o.barista_id
GROUP BY b.barista_id, b.full_name, b.shift_type;

-- Вид-меню 3: Активные заказы на кухне/баре
CREATE OR REPLACE VIEW v_active_orders AS
SELECT order_id, barista_id, created_at, promo_code
FROM orders
WHERE completed_at IS NULL;

-- Вид-форма: Чеки с человекочитаемой датой (TO_CHAR) и округлением суммы (ROUND)
CREATE OR REPLACE VIEW v_order_receipts AS
SELECT 
    o.order_id AS "Номер чека",
    TO_CHAR(o.created_at, 'DD.MM.YYYY в HH24:MI') AS "Время заказа",
    COALESCE(TO_CHAR(o.completed_at, 'HH24:MI'), 'Готовится...') AS "Выдан",
    COALESCE(c.full_name, 'Гость') AS "Клиент",
    ROUND(SUM(m.price * oi.quantity), 2) || ' руб.' AS "Итого к оплате"
FROM orders o
LEFT JOIN customers c ON o.customer_id = c.customer_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN menu_items m ON oi.item_id = m.item_id
GROUP BY o.order_id, o.created_at, o.completed_at, c.full_name
ORDER BY o.order_id;

-- Проверка работы представлений:
SELECT * FROM v_order_receipts LIMIT 5;


-- ============================================================================
-- 3. ИНДЕКС И ПЛАН ЗАПРОСА (EXPLAIN ANALYZE)
-- ============================================================================

-- Шаг А: План запроса ДО создания индекса (выделите и запустите отдельно)
EXPLAIN ANALYZE
SELECT * FROM orders WHERE created_at >= '2026-12-05 00:00:00';

-- Создаём индекс для ускорения фильтрации заказов по дате и времени
CREATE INDEX IF NOT EXISTS idx_orders_created_at ON orders(created_at);

-- Шаг Б: План запроса ПОСЛЕ создания индекса (выделите и запустите отдельно)
-- Примечание: на 15 строках планировщик Postgres может выбрать Seq Scan, так как таблица крошечная,
-- но сам индекс создан и готов к росту базы (можно принудительно проверить через SET enable_seqscan = off).
EXPLAIN ANALYZE
SELECT * FROM orders WHERE created_at >= '2026-12-05 00:00:00';


-- ============================================================================
-- 4. МАССОВЫЕ ПРАВКИ ПО ПРАВИЛУ ДВУХ ШАГОВ
-- Сначала проверяем SELECT с тем же WHERE, затем делаем UPDATE / DELETE
-- ============================================================================

-- Пример 1: Повышение цены на 10% на всю категорию 'Кофе'
-- Шаг 1 (проверка):
SELECT item_id, title, price, ROUND(price * 1.10, 2) AS new_price
FROM menu_items
WHERE category = 'Кофе';

-- Шаг 2 (изменение):
UPDATE menu_items
SET price = ROUND(price * 1.10, 2)
WHERE category = 'Кофе';

-- Пример 2: Удаление старых записей из резервной копии (дешевле 200 руб.)
-- Шаг 1 (проверка):
SELECT * FROM menu_items_backup WHERE price < 200.00;

-- Шаг 2 (удаление):
DELETE FROM menu_items_backup WHERE price < 200.00;


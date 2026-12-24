-- Таблица категорий инвентаря
CREATE TABLE categories (
    category_id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE,
    description TEXT
);

-- Таблица клиентов
CREATE TABLE clients (
    client_id SERIAL PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) NOT NULL UNIQUE,
    email VARCHAR(100),
    created_at TIMESTAMP DEFAULT NOW()
);

-- Таблица сотрудников
CREATE TABLE employees (
    employee_id SERIAL PRIMARY KEY,
    full_name VARCHAR(100) NOT NULL,
    position VARCHAR(50) NOT NULL
);

-- Таблица экземпляров инвентаря
CREATE TABLE inventory (
    item_id SERIAL PRIMARY KEY,
    category_id INT REFERENCES categories(category_id) ON DELETE RESTRICT,
    brand VARCHAR(50),
    size VARCHAR(20),
    serial_number VARCHAR(50) UNIQUE,
    purchase_year INT CHECK (purchase_year > 1990 AND purchase_year <= EXTRACT(YEAR FROM NOW())),
    is_available BOOLEAN DEFAULT TRUE
);

-- Таблица выдач (броней)
CREATE TABLE rentals (
    rental_id SERIAL PRIMARY KEY,
    client_id INT REFERENCES clients(client_id) ON DELETE SET NULL,
    employee_id INT REFERENCES employees(employee_id) ON DELETE SET NULL,
    rental_date DATE NOT NULL,
    planned_return_date DATE NOT NULL,
    actual_return_date DATE, -- NULL пока не вернули
    total_price NUMERIC(10, 2) DEFAULT 0 CHECK (total_price >= 0),
    status VARCHAR(20) DEFAULT 'Active' CHECK (status IN ('Active', 'Returned', 'Overdue'))
);

-- Связующая таблица M:N: Позиции выдачи
CREATE TABLE rental_items (
    rental_item_id SERIAL PRIMARY KEY,
    rental_id INT REFERENCES rentals(rental_id) ON DELETE CASCADE,
    item_id INT REFERENCES inventory(item_id) ON DELETE RESTRICT,
    daily_rate NUMERIC(8, 2) NOT NULL CHECK (daily_rate > 0),
    days_count INT NOT NULL CHECK (days_count > 0),
    CONSTRAINT unique_item_per_rental UNIQUE (rental_id, item_id)
);-- Справочники
INSERT INTO categories (name, description) VALUES
('Лыжи беговые', 'Классические и коньковые'),
('Сноуборды', 'Для фрирайда и парка'),
('Ботинки лыжные', 'Размеры EU');

INSERT INTO employees (full_name, position) VALUES
('Иванов Иван Иванович', 'Менеджер проката'),
('Петров Петр Петрович', 'Администратор');

INSERT INTO clients (full_name, phone, email) VALUES
('Сидоров Сидор', '+79001112233', 'sidor@test.ru'),
('Кузнецова Анна', '+79004445566', 'anna@test.ru'),
('Волков Олег', '+79007778899', NULL);

-- Инвентарь
INSERT INTO inventory (category_id, brand, size, serial_number, purchase_year) VALUES
(1, 'Fischer', '185', 'FISCH-001', 2022),
(1, 'Salomon', '175', 'SAL-002', 2021),
(2, 'Burton', '158', 'BUR-101', 2023),
(3, 'Lange', '42', 'LAN-500', 2020);

-- Выдачи (включая открытую выдачу без возврата и выдачу на границе периода)
INSERT INTO rentals (client_id, employee_id, rental_date, planned_return_date, actual_return_date, total_price) VALUES
(1, 1, '2023-12-01', '2023-12-03', '2023-12-03', 600), -- Возврат вовремя
(2, 1, '2023-11-20', '2023-11-22', NULL, 400), -- Открытая выдача (NULL возврат)
(3, 2, '2023-12-01', '2023-12-05', '2023-12-05', 1000); -- Возврат на границе месяца

-- Позиции выдач
INSERT INTO rental_items (rental_id, item_id, daily_rate, days_count) VALUES
(1, 1, 200, 3),
(2, 3, 200, 2),
(3, 2, 300, 5),
(3, 4, 50, 5);
-- Запрос 1: Список активных выдач с данными клиента и инвентаря
-- Показывает менеджеру первые 10 открытых выдач для контроля сроков возврата.
-- Сортируем по дате выдачи и ID экземпляра для однозначности.
SELECT 
    r.rental_id,
    c.full_name AS client_name,
    i.serial_number,
    r.rental_date,
    r.planned_return_date
FROM rentals r
JOIN clients c ON r.client_id = c.client_id
JOIN rental_items ri ON r.rental_id = ri.rental_id
JOIN inventory i ON ri.item_id = i.item_id
WHERE r.actual_return_date IS NULL -- только открытые выдачи
ORDER BY r.rental_date DESC, i.serial_number
LIMIT 10;-- Запрос 2: Поиск доступного инвентаря по фрагменту названия категории
-- Используем ILIKE для поиска без учета регистра.
-- Дополнительное условие: оставляем только те экземпляры, которые свободны (is_available = true).
SELECT item_id, brand, size, serial_number
FROM inventory
JOIN categories cat ON inventory.category_id = cat.category_id
WHERE cat.name ILIKE '%лыж%' 
  AND is_available = TRUE;-- Запрос 3: Детали выдачи с вычислением статуса и фактической длительности
-- Для открытой выдачи считаем дни от даты выдачи до СЕГОДНЯ.
-- Для закрытой — от даты выдачи до даты возврата.
SELECT 
    r.rental_id,
    c.full_name,
    r.rental_date,
    r.planned_return_date,
    CASE 
        WHEN r.actual_return_date IS NULL THEN 'На руках'
        ELSE 'Возвращён'
    END AS status,
    COALESCE(
        r.actual_return_date::DATE - r.rental_date::DATE,
        CURRENT_DATE - r.rental_date::DATE
    ) AS duration_days
FROM rentals r
JOIN clients c ON r.client_id = c.client_id
WHERE r.rental_id = 1; -- подставь нужный ID для проверки-- Добавим тестового клиента и инвентарь, чтобы не мешать старым данным
INSERT INTO clients (full_name, phone) VALUES ('Тестовый Клиент', '+79000000000') RETURNING client_id; -- Запомни этот ID, подставь вместо 100 ниже

INSERT INTO inventory (category_id, brand, size, serial_number, is_available) 
VALUES (1, 'TestBrand', 'L', 'TEST-001', TRUE), (2, 'TestBrand', '158', 'TEST-SB-001', TRUE)
RETURNING item_id; -- Запомни эти ID, подставь вместо 101 и 102 ниже-- =============================================
-- Сценарий А: Все шаги успешны (COMMIT)
-- =============================================

-- 1. Проверка исходного состояния (запиши результат)
SELECT * FROM rentals WHERE client_id = 100 ORDER BY rental_id DESC LIMIT 1;
SELECT * FROM rental_items WHERE rental_id IN (
    SELECT rental_id FROM rentals WHERE client_id = 100 ORDER BY rental_id DESC LIMIT 1
);

-- 2. Выполнение операции в транзакции
BEGIN;

-- Создаем бронь
INSERT INTO rentals (client_id, employee_id, rental_date, planned_return_date) 
VALUES (100, 1, CURRENT_DATE, CURRENT_DATE + INTERVAL '3 days')
RETURNING rental_id; -- Запомни выданный ID аренды, например он равен 500

-- Добавляем позиции к этой аренде (предположим, ID аренды получился 500)
INSERT INTO rental_items (rental_id, item_id, daily_rate, days_count) 
VALUES (500, 101, 200, 3), (500, 102, 300, 3);

-- Фиксируем изменения
COMMIT;

-- 3. Проверка результата после COMMIT
SELECT * FROM rentals WHERE rental_id = 500;
SELECT * FROM rental_items WHERE rental_id = 500;


-- =============================================
-- Сценарий Б: Ошибка после первого шага (ROLLBACK)
-- =============================================

-- 1. Проверка исходного состояния (должно быть пусто для новой тестовой аренды)
SELECT * FROM rentals WHERE client_id = 100 AND rental_date = CURRENT_DATE;

-- 2. Начало транзакции и первое изменение
BEGIN;

-- Создаем бронь (успешно)
INSERT INTO rentals (client_id, employee_id, rental_date, planned_return_date) 
VALUES (100, 1, CURRENT_DATE, CURRENT_DATE + INTERVAL '3 days')
RETURNING rental_id; -- Допустим, выдался ID 600

-- Второе изменение с ошибкой: пытаемся добавить позицию с несуществующим товаром (ID 9999)
INSERT INTO rental_items (rental_id, item_id, daily_rate, days_count) 
VALUES (600, 9999, 200, 3);
-- Ожидаем ошибку: ERROR: insert or update on table "rental_items" violates foreign key constraint...

-- 3. Откат изменений
ROLLBACK;

-- 4. Проверка после ROLLBACK (записей быть не должно)
SELECT * FROM rentals WHERE rental_id = 600;
SELECT * FROM rental_items WHERE rental_id = 600;category_id,brand,size,serial_number,purchase_year,is_available
1,"Fischer","190","FISCH-2024-01",2024,true
2,"Burton","155","BUR-2024-02",2024,true-- До загрузки
SELECT COUNT(*) FROM inventory; -- Допустим, результат: 4

-- Импорт через COPY (выполняется в psql)
COPY inventory(category_id, brand, size, serial_number, purchase_year, is_available) 
FROM '/path/to/new_inventory.csv' DELIMITER ',' CSV HEADER;

-- После загрузки
SELECT COUNT(*) FROM inventory; -- Результат должен быть: 6
-- Разница: 6 - 4 = 2 добавленные строки.COPY inventory(...) FROM ...;
-- Ожидаем ошибку:
-- ERROR: insert or update on table "inventory" violates foreign key constraint "inventory_category_id_fkey"
-- DETAIL: Key (category_id)=(999) is not present in table "categories".
-- Количество строк не изменилось.SELECT r.rental_id, c.full_name, i.serial_number, r.rental_date
FROM rentals r
JOIN clients c ON r.client_id = c.client_id
JOIN rental_items ri ON r.rental_id = ri.rental_id
JOIN inventory i ON ri.item_id = i.item_id
WHERE r.actual_return_date IS NULL
EXPLAIN ANALYZE SELECT * FROM rentals WHERE rental_date >= '2023-12-01' AND rental_date < '2024-01-01';
CREATE INDEX idx_rentals_date ON rentals(rental_date);
ANALYZE rentals;
EXPLAIN ANALYZE SELECT * FROM rentals WHERE rental_date >= '2023-12-01' AND rental_date < '2024-01-01';
<!DOCTYPE html>
<html lang="ru">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>SportRent — Рабочее место менеджера</title>
    <link rel="stylesheet" href="styles.css">
</head>
<body>
    <!-- Шапка и навигация -->
    <header class="header">
        <div class="container header__inner">
            <h1 class="logo">SportRent</h1>
            <nav class="nav">
                <a href="#catalog" class="nav__link">Каталог экземпляров</a>
                <a href="#form" class="nav__link">Новая бронь</a>
                <a href="#report" class="nav__link">Отчёт за ноябрь</a>
            </nav>
        </div>
    </header>

    <main class="container main-content">
        
        <!-- Блок 1: Каталог экземпляров (ДЗ 3) -->
        <section id="catalog" class="section">
            <h2>Каталог экземпляров</h2>
            <div class="search-bar">
                <input type="text" id="searchInput" placeholder="Поиск по названию или бренду...">
            </div>
            
            <table class="data-table">
                <thead>
                    <tr>
                        <th>Выбрать</th>
                        <th>№ Экз.</th>
                        <th>Название / Бренд</th>
                        <th>Статус</th>
                    </tr>
                </thead>
                <tbody>
                    <!-- Данные перенесены из результата SQL-запроса -->
                    <tr>
                        <td><input type="checkbox"></td>
                        <td>№ 17</td>
                        <td>Лыжи Fischer<br><small>Беговые, размер 185</small></td>
                        <td><span class="status status-free">Свободен</span></td>
                    </tr>
                    <tr>
                        <td><input type="checkbox"></td>
                        <td>№ 22</td>
                        <td>Сноуборд Burton<br><small>Размер 158</small></td>
                        <td><span class="status status-free">Свободен</span></td>
                    </tr>
                    <tr>
                        <td><input type="checkbox"></td>
                        <td>№ 31</td>
                        <td>Лыжи Salomon<br><small>Коньковые, размер 190</small></td>
                        <td><span class="status status-free">Свободен</span></td>
                    </tr>
                    <tr>
                        <td><input type="checkbox" disabled></td>
                        <td>№ 48</td>
                        <td>Ботинки Lange<br><small>Размер 43</small></td>
                        <td><span class="status status-busy">На руках</span></td>
                    </tr>
                </tbody>
            </table>
        </section>

        <!-- Блок 2: Форма операции (ДЗ 5) -->
        <section id="form" class="section">
            <h2>Оформить новую бронь</h2>
            <form class="operation-form">
                <div class="form-row">
                    <label for="clientSelect">Клиент:</label>
                    <select id="clientSelect">
                        <option value="">Выберите клиента...</option>
                        <option>Анна Белова</option>
                        <option>Иван Петров</option>
                    </select>
                </div>
                
                <div class="form-row">
                    <label>Выбранные экземпляры:</label>
                    <div id="selectedItems" class="selected-list">
                        <span class="tag">№ 17</span> <span class="tag">№ 22</span>
                    </div>
                </div>

                <div class="form-row">
                    <label for="rentalDate">Дата выдачи:</label>
                    <input type="date" id="rentalDate" required>
                </div>

                <button type="submit" class="btn btn-primary" disabled>Оформить бронь</button>
            </form>
        </section>

        <!-- Блок 3: Отчёт (ДЗ 4) -->
        <section id="report" class="section">
            <h2>Отчёт: Активные брони за ноябрь 2023</h2>
            <p>Период: с 01.11.2023 по 30.11.2023</p>
            <table class="data-table report-table">
                <thead>
                    <tr>
                        <th>Менеджер</th>
                        <th>Кол-во броней</td>
                    </tr>
                </thead>
                <tbody>
                    <tr>
                        <td>М. Орлова</td>
                        <td>8</td>
                    </tr>
                    <tr>
                        <td>И. Левин</td>
                        <td>6</td>
                    </tr>
                </tbody>
            </table>
        </section>

    </main>
</body>
</html>
/* Базовые настройки */
* { box-sizing: border-box; margin: 0; padding: 0; }
body { font-family: Arial, sans-serif; background-color: #f4f6f8; color: #333; line-height: 1.6; }
.container { max-width: 1200px; margin: 0 auto; padding: 20px; }

/* Шапка */
.header { background: linear-gradient(135deg, #0f2027, #203a43, #2c5364); color: white; padding: 1rem 0; }
.header__inner { display: flex; justify-content: space-between; align-items: center; }
.logo { font-size: 1.5rem; font-weight: bold; }
.nav__link { color: white; text-decoration: none; margin-left: 20px; transition: opacity .3s; }
.nav__link:hover { opacity: 0.8; }

/* Секции */
.section { background: white; padding: 20px; margin-bottom: 30px; border-radius: 8px; box-shadow: 0 2px 5px rgba(0,0,0,0.1); }
h2 { margin-bottom: 15px; color: #0
// 1. Подготовка данных (из ДЗ 2)
const clients = [
    { id: 1, name: 'Анна Белова' },
    { id: 2, name: 'Иван Петров' }
];

const inventory = [
    { id: 17, name: 'Северный ветер', status: 'free' },
    { id: 22, name: 'Город на воде', status: 'free' },
    { id: 31, name: 'Тихая бухта', status: 'free' },
    { id: 48, name: 'Ночной рейс', status: 'busy' } // Занят изначально
];

let bookings = []; // Массив броней из localStorage или пустой

// Загрузка сохраненных данных
function loadData() {
    const saved = JSON.parse(localStorage.getItem('bookings'));
    if (saved) bookings = saved;
    renderCatalog();
    renderBookings();
}

// Рендер каталога экземпляров
function renderCatalog() {
    const tbody = document.querySelector('#catalog tbody');
    tbody.innerHTML = '';
    
    const searchText = document.getElementById('searchInput').value.toLowerCase();

    inventory.forEach(item => {
        // Проверка занятости диска любой активной бронью
        const isBooked = bookings.some(b => 
            b.positions.some(p => p.itemId === item.id)
        );
        
        // Фильтр по поиску
        const matchesSearch = item.name.toLowerCase().includes(searchText);
        
        if (!matchesSearch) return;

        const tr = document.createElement('tr');
        tr.innerHTML = `
            <td><input type="checkbox" data-id="${item.id}" ${isBooked ? 'disabled' : ''}></td>
            <td>№ ${item.id}</td>
            <td>${item.name}</td>
            <td><span class="status status-${item.status}">${isBooked ? 'В брони' : item.status === 'free' ? 'Свободен' : 'На руках'}</span></td>
        `;
        tbody.appendChild(tr);
    });
}

// Рендер списка броней (Отчёт)
function renderBookings() {
    const reportBody = document.querySelector('#report tbody');
    reportBody.innerHTML = '';
    
    bookings.forEach(b => {
        const tr = document.createElement('tr');
        let disksList = '';
        b.positions.forEach(p => {
            const disk = inventory.find(i => i.id === p.itemId);
            disksList += `<span style="display:inline-block; margin-right:5px;">№${p.itemId}</span>`;
        });
        tr.innerHTML = `<td>${b.clientName}</td><td>${disksList}</td><td>${b.date}</td>`;
        reportBody.appendChild(tr);
    });
}

// Поиск (Задание 02)
document.getElementById('searchInput').addEventListener('input', renderCatalog);

// Обработка формы (Задание 03)
document.querySelector('.operation-form').addEventListener('submit', function(e) {
    e.preventDefault();
    
    // Сброс ошибок
    document.querySelectorAll('.error-msg').forEach(el => el.remove());
    
    const clientSelect = document.getElementById('clientSelect');
    const selectedCheckboxes = document.querySelectorAll('#catalog input[type="checkbox"]:checked');
    
    // Валидация
    if (!clientSelect.value) {
        showError(clientSelect, 'Выберите клиента');
        return;
    }
    if (selectedCheckboxes.length === 0) {
        alert('Выберите хотя бы один экземпляр');
        return;
    }

    // Проверка доступности дисков
    const selectedIds = Array.from(selectedCheckboxes).map(cb => parseInt(cb.dataset.id));
    let errorMsg = null;
    
    bookings.forEach(b => {
        b.positions.forEach(p => {
            if (selectedIds.includes(p.itemId)) {
                errorMsg = `Диск №${p.itemId} уже забронирован. Уберите его из списка.`;
            }
        });
    });

    if (errorMsg) {
        alert(errorMsg);
        return;
    }

    // Успех: создание брони
    const newBooking = {
        id: Date.now(),
        clientId: parseInt(clientSelect.value),
        clientName: clients.find(c => c.id === parseInt(clientSelect.value)).name,
        date: new Date().toLocaleDateString(),
        positions: selectedIds.map(id => ({ itemId: id }))
    };

    bookings.push(newBooking);
    localStorage.setItem('bookings', JSON.stringify(bookings));
    
    // Обновляем статус дисков в каталоге
    inventory.forEach(item => {
        if (newBooking.positions.some(p => p.itemId === item.id)) {
            item.status = 'busy';
        }
    });

    alert(`Бронь №${newBooking.id} оформлена!`);
    renderCatalog();
    renderBookings();
    this.reset(); // Очистка формы
});

function showError(input, message) {
    const div = document.createElement('div');
    div.className = 'error-msg';
    div.style.color = 'red';
    div.textContent = message;
    input.parentNode.appendChild(div);
}

// Инициализация
loadData();

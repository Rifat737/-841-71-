import psycopg2
import os

# Настройки подключения (ВСТАВЬ СВОЙ ПАРОЛЬ, если менял)
DB_CONFIG = {
    "dbname": "pharmacy_db",
    "user": "pharmacy_pharmacist", 
    "password": "pharm123",
    "host": "localhost",
    "port": "5432"
}

def clear_screen():
    os.system('cls' if os.name == 'nt' else 'clear')

def print_menu():
    print("=" * 60)
    print("     ИНФОРМАЦИОННАЯ СИСТЕМА АПТЕКИ (CLI - Интерфейс)")
    print("=" * 60)
    print("1. Топ-10 провизоров по выручке (Отчет для администратора)")
    print("2. Лекарства с истекающим сроком годности (FEFO - Отчет для склада)")
    print("3. Общие остатки лекарств на складе (Инвентаризация)")
    print("4. Последние 10 продаж (Мониторинг кассы)")
    print("0. Выход")
    print("=" * 60)

def get_top_pharmacists(cur):
    print("\n--- ТОП-10 ПРОВИЗОРОВ ПО ВЫРУЧКЕ ---")
    # Убираем LIMIT 3, ставим 10
    cur.execute("""
        SELECT full_name, sales_count, total_revenue, average_receipt 
        FROM v_pharmacist_stats 
        ORDER BY total_revenue DESC 
        LIMIT 10;
    """)
    print(f"{'ФИО Сотрудника':<30} | {'Чеков':<6} | {'Выручка (руб)':<12} | {'Ср. чек':<10}")
    print("-" * 65)
    for row in cur.fetchall():
        print(f"{row[0]:<30} | {row[1]:<6} | {row[2]:<12} | {row[3]:<10}")

def get_expiring_batches(cur):
    print("\n--- ПАРТИИ, ИСТЕКАЮЩИЕ В БЛИЖАЙШИЕ 30 ДНЕЙ ---")
    cur.execute("""
        SELECT batch_number, medicine_name, quantity, expiry_date, days_to_expiry 
        FROM v_expiring_batches 
        ORDER BY expiry_date ASC 
        LIMIT 15;
    """)
    print(f"{'Номер серии':<15} | {'Лекарство':<30} | {'Кол-во':<8} | {'Годен до':<12} | {'Осталось дней'}")
    print("-" * 85)
    for row in cur.fetchall():
        print(f"{row[0]:<15} | {row[1]:<30} | {row[2]:<8} | {row[3]} | {row[4]}")

def get_inventory(cur):
    print("\n--- ОБЩИЕ ОСТАТКИ НА СКЛАДЕ ---")
    cur.execute("""
        SELECT medicine_name, is_prescription, retail_price, stock_quantity 
        FROM v_inventory 
        WHERE stock_quantity > 0
        ORDER BY stock_quantity DESC 
        LIMIT 15;
    """)
    print(f"{'Название препарата':<40} | {'Рецепт?':<8} | {'Цена (руб)':<10} | {'Остаток'}")
    print("-" * 75)
    for row in cur.fetchall():
        is_presc = "Да" if row[1] else "Нет"
        print(f"{row[0]:<40} | {is_presc:<8} | {row[2]:<10} | {row[3]}")

def get_recent_sales(cur):
    print("\n--- ПОСЛЕДНИЕ 10 ПРОДАЖ ---")
    cur.execute("""
        SELECT sale_id, sale_date, pharmacist, medicine_name, quantity, line_amount
        FROM v_sale_details
        ORDER BY sale_date DESC 
        LIMIT 10;
    """)
    print(f"{'ID Чека':<8} | {'Дата и время':<20} | {'Провизор':<25} | {'Лекарство':<25} | {'Кол-во':<6} | {'Сумма'}")
    print("-" * 105)
    for row in cur.fetchall():
        date_str = row[1].strftime('%Y-%m-%d %H:%M')
        print(f"{row[0]:<8} | {date_str:<20} | {row[2]:<25} | {row[3]:<25} | {row[4]:<6} | {row[5]}")

def main():
    try:
        conn = psycopg2.connect(**DB_CONFIG)
        conn.autocommit = True
        cur = conn.cursor()
        
        while True:
            clear_screen()
            print_menu()
            choice = input("Выберите пункт меню (0-4): ")
            
            if choice == '1':
                get_top_pharmacists(cur)
            elif choice == '2':
                get_expiring_batches(cur)
            elif choice == '3':
                get_inventory(cur)
            elif choice == '4':
                get_recent_sales(cur)
            elif choice == '0':
                print("Выход из программы...")
                break
            else:
                print("Неверный ввод. Попробуйте снова.")
                
            input("\nНажмите Enter, чтобы вернуться в меню...")
            
    except psycopg2.Error as e:
        print(f"\n[ОШИБКА ПОДКЛЮЧЕНИЯ К БД] {e}")
        print("Проверьте, что PostgreSQL запущен, а роль pharmacy_pharmacist имеет право входа.")
    finally:
        if 'cur' in locals():
            cur.close()
        if 'conn' in locals():
            conn.close()

if __name__ == "__main__":
    main()
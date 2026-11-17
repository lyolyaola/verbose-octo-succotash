-- Пример данных (выдуманные цифры) для проверки
insert into customers (name) values ('Адонай');
insert into products (name, kind, unit, price) values
  ('Печенье овсяное', 'печенье', 'кг', 250),
  ('Квас 1,5 л',      'квас',    'шт', 60);

insert into shipments (ship_date, customer_id, doc_number) values
  ('2026-11-01', 1, 'Н-1'), ('2026-11-05', 1, 'Н-2');
insert into shipment_items (shipment_id, product_id, qty, price) values
  (1, 1, 100, 250), (1, 2, 200, 60),
  (2, 1, 50, 250);
insert into payments (pay_date, customer_id, amount, doc_number) values
  ('2026-11-03', 1, 30000, 'ПП-1');

insert into cash_issues (issue_date, recipient, amount, purpose) values
  ('2026-11-02', 'Директор', 20000, 'Закупка сырья');
insert into memos (memo_number, memo_date, cash_issue_id) values ('СЗ-1', '2026-11-04', 1);
insert into memo_items (memo_id, description, category, amount) values
  (1, 'Мука 50 кг', 'сырьё', 4500),
  (1, 'Бутылки ПЭТ', 'тара', 6000);

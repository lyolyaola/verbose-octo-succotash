-- База предприятия ГП: продажи Адонаю, выданные деньги, служебные записки.

-- ============ 1. Продажи ============

-- Продукция: печенье и квас
create table products (
  id         bigint generated always as identity primary key,
  name       text not null unique,
  kind       text not null check (kind in ('печенье', 'квас')),
  unit       text not null default 'шт',
  price      numeric(12,2) not null default 0 check (price >= 0),
  active     boolean not null default true
);

-- Покупатели (пока один — Адонай)
create table customers (
  id    bigint generated always as identity primary key,
  name  text not null unique,
  note  text
);

-- Отгрузки (накладные)
create table shipments (
  id           bigint generated always as identity primary key,
  ship_date    date not null default current_date,
  customer_id  bigint not null references customers(id),
  doc_number   text,
  note         text
);

-- Строки отгрузки: что и сколько
create table shipment_items (
  id           bigint generated always as identity primary key,
  shipment_id  bigint not null references shipments(id) on delete cascade,
  product_id   bigint not null references products(id),
  qty          numeric(12,3) not null check (qty > 0),
  price        numeric(12,2) not null check (price >= 0),
  amount       numeric(14,2) generated always as (round(qty * price, 2)) stored
);

-- Оплаты от покупателя
create table payments (
  id           bigint generated always as identity primary key,
  pay_date     date not null default current_date,
  customer_id  bigint not null references customers(id),
  amount       numeric(14,2) not null check (amount > 0),
  doc_number   text,
  note         text
);

-- Сверка: все отгрузки и оплаты по порядку с нарастающим долгом
create view reconciliation as
with ops as (
  select s.customer_id, s.ship_date as op_date, 'Отгрузка'::text as op_type,
         s.doc_number, sum(i.amount) as debit, 0::numeric as credit, s.id as sort_id
  from shipments s join shipment_items i on i.shipment_id = s.id
  group by s.id
  union all
  select p.customer_id, p.pay_date, 'Оплата', p.doc_number, 0, p.amount, p.id
  from payments p
)
select c.name as customer, o.op_date, o.op_type, o.doc_number,
       o.debit  as shipped,
       o.credit as paid,
       sum(o.debit - o.credit) over (
         partition by o.customer_id order by o.op_date, o.op_type desc, o.sort_id
       ) as debt
from ops o join customers c on c.id = o.customer_id;

-- Итог: сколько покупатель должен сейчас
create view customer_debt as
select c.name as customer,
       coalesce((select sum(i.amount) from shipments s join shipment_items i on i.shipment_id = s.id
                 where s.customer_id = c.id), 0) as shipped_total,
       coalesce((select sum(p.amount) from payments p where p.customer_id = c.id), 0) as paid_total,
       coalesce((select sum(i.amount) from shipments s join shipment_items i on i.shipment_id = s.id
                 where s.customer_id = c.id), 0)
     - coalesce((select sum(p.amount) from payments p where p.customer_id = c.id), 0) as debt
from customers c;

-- ============ 2. Выданные деньги ============

create table cash_issues (
  id          bigint generated always as identity primary key,
  issue_date  date not null default current_date,
  recipient   text not null default 'Директор',
  amount      numeric(14,2) not null check (amount > 0),
  purpose     text,
  note        text
);

-- ============ 3. Служебные записки ============

create table memos (
  id             bigint generated always as identity primary key,
  memo_number    text,
  memo_date      date not null default current_date,
  author         text not null default 'Директор',
  cash_issue_id  bigint references cash_issues(id),  -- из каких выданных денег
  note           text
);

-- Строки записки: на что потрачено
create table memo_items (
  id           bigint generated always as identity primary key,
  memo_id      bigint not null references memos(id) on delete cascade,
  description  text not null,
  category     text,   -- например: сырьё, тара, транспорт, ремонт
  amount       numeric(14,2) not null check (amount > 0)
);

-- Остаток по каждой выдаче: выдано, потрачено, не отчитано
create view cash_balance as
select ci.id, ci.issue_date, ci.recipient, ci.purpose,
       ci.amount as issued,
       coalesce(sum(mi.amount), 0) as spent,
       ci.amount - coalesce(sum(mi.amount), 0) as remaining
from cash_issues ci
left join memos m on m.cash_issue_id = ci.id
left join memo_items mi on mi.memo_id = m.id
group by ci.id;

-- Расходы по статьям
create view expenses_by_category as
select coalesce(mi.category, 'без статьи') as category,
       date_trunc('month', m.memo_date)::date as month,
       sum(mi.amount) as total
from memo_items mi join memos m on m.id = mi.memo_id
group by 1, 2;

-- Индексы для частых выборок
create index on shipments (customer_id, ship_date);
create index on shipment_items (shipment_id);
create index on payments (customer_id, pay_date);
create index on memos (cash_issue_id);
create index on memo_items (memo_id);

-- Защита: в Supabase без входа данные не видны никому
alter table products       enable row level security;
alter table customers      enable row level security;
alter table shipments      enable row level security;
alter table shipment_items enable row level security;
alter table payments       enable row level security;
alter table cash_issues    enable row level security;
alter table memos          enable row level security;
alter table memo_items     enable row level security;

-- Отчёты работают с правами того, кто смотрит
alter view reconciliation       set (security_invoker = true);
alter view customer_debt        set (security_invoker = true);
alter view cash_balance         set (security_invoker = true);
alter view expenses_by_category set (security_invoker = true);

-- Сотрудники, роли и права доступа.
-- Роли: admin (всё + сотрудники), director и accountant (всё),
-- storekeeper (продукция и отгрузки), owner (только смотрит всё).
-- Новый сотрудник регистрируется сам и ждёт, пока администратор выдаст роль.

create table profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  email       text,
  full_name   text,
  role        text check (role in ('admin','director','accountant','storekeeper','owner')),
  created_at  timestamptz not null default now()
);
alter table profiles enable row level security;

-- Роль текущего пользователя
create function public.my_role() returns text
language sql stable security definer set search_path = public
as $$ select role from profiles where id = auth.uid() $$;

-- При регистрации создаём профиль. Самый первый пользователь — администратор.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into profiles (id, email, full_name, role)
  values (new.id, new.email, new.raw_user_meta_data->>'full_name',
          case when exists (select 1 from profiles where role = 'admin') then null else 'admin' end);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create policy "profiles: свой или админ" on profiles for select to authenticated
  using (id = auth.uid() or my_role() in ('admin','director'));
create policy "profiles: админ меняет" on profiles for update to authenticated
  using (my_role() = 'admin') with check (my_role() = 'admin');
create policy "profiles: админ удаляет" on profiles for delete to authenticated
  using (my_role() = 'admin' and id <> auth.uid());

-- Кто и когда внёс запись
alter table shipments   add column created_by uuid default auth.uid() references auth.users(id) on delete set null,
                        add column created_at timestamptz not null default now();
alter table payments    add column created_by uuid default auth.uid() references auth.users(id) on delete set null,
                        add column created_at timestamptz not null default now();
alter table cash_issues add column created_by uuid default auth.uid() references auth.users(id) on delete set null,
                        add column created_at timestamptz not null default now();
alter table memos       add column created_by uuid default auth.uid() references auth.users(id) on delete set null,
                        add column created_at timestamptz not null default now();
alter table products    add column created_by uuid default auth.uid() references auth.users(id) on delete set null;

-- Права по таблицам
-- Продукция и покупатели: видят все сотрудники, меняют admin/director/accountant
create policy "read" on products  for select to authenticated using (my_role() is not null);
create policy "write" on products for all to authenticated
  using (my_role() in ('admin','director','accountant')) with check (my_role() in ('admin','director','accountant'));
create policy "read" on customers  for select to authenticated using (my_role() is not null);
create policy "write" on customers for all to authenticated
  using (my_role() in ('admin','director','accountant')) with check (my_role() in ('admin','director','accountant'));

-- Отгрузки: видят все, вносят admin/director/accountant/storekeeper
create policy "read" on shipments  for select to authenticated using (my_role() is not null);
create policy "write" on shipments for all to authenticated
  using (my_role() in ('admin','director','accountant','storekeeper'))
  with check (my_role() in ('admin','director','accountant','storekeeper'));
create policy "read" on shipment_items  for select to authenticated using (my_role() is not null);
create policy "write" on shipment_items for all to authenticated
  using (my_role() in ('admin','director','accountant','storekeeper'))
  with check (my_role() in ('admin','director','accountant','storekeeper'));

-- Деньги: видят admin/director/accountant/owner, вносят admin/director/accountant
do $$
declare t text;
begin
  foreach t in array array['payments','cash_issues','memos','memo_items'] loop
    execute format('create policy "read" on %I for select to authenticated using (my_role() in (''admin'',''director'',''accountant'',''owner''))', t);
    execute format('create policy "write" on %I for all to authenticated using (my_role() in (''admin'',''director'',''accountant'')) with check (my_role() in (''admin'',''director'',''accountant''))', t);
  end loop;
end $$;

-- Без входа ничего не видно
revoke all on all tables in schema public from anon;
revoke execute on function public.my_role() from anon;

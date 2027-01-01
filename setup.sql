-- Methmi Mobile - Customer Passbook
-- Supabase > SQL Editor > New query: paste this whole file and press Run.
-- Use a NEW Supabase project. If the project already has tables with these
-- names from another app, the script stops and changes nothing.
-- Running it again later is safe: it never deletes data.

begin;

do $$
declare t text;
begin
  foreach t in array array['customers','payments','profiles'] loop
    if to_regclass('public.' || t) is not null
       and coalesce(obj_description(to_regclass('public.' || t), 'pg_class'), '') <> 'methmi-passbook' then
      raise exception 'STOP: table "%" already exists and belongs to another app. Nothing was changed. Use a new Supabase project.', t;
    end if;
  end loop;
end $$;

-- ---------- Tables ----------

create table if not exists public.profiles (
  id              uuid primary key references auth.users(id) on delete cascade,
  email           text,
  full_name       text not null default '',
  role            text not null default 'staff' check (role in ('admin','staff')),
  assigned_branch text not null default '',
  active          boolean not null default false,
  created_at      timestamptz not null default now()
);
comment on table public.profiles is 'methmi-passbook';

create table if not exists public.customers (
  id               uuid primary key default gen_random_uuid(),
  qr_token         text not null unique default replace(gen_random_uuid()::text, '-', ''),
  name             text not null check (btrim(name) <> ''),
  nic              text not null check (nic ~ '^([0-9]{9}[VX]|[0-9]{12})$'),
  phone            text not null check (phone ~ '^0[0-9]{9}$'),
  finance_company  text not null check (finance_company in ('Fintrex','LesiPay')),
  account_number   text not null check (btrim(account_number) <> ''),
  monthly_amount   numeric(12,2) not null check (monthly_amount > 0),
  require_nic      boolean not null default true, -- no longer used: the NIC is always asked
  nic_fails        int not null default 0,
  nic_locked_until timestamptz,
  created_by       uuid default auth.uid(),
  created_at       timestamptz not null default now(),
  unique (finance_company, account_number)
);
comment on table public.customers is 'methmi-passbook';

create table if not exists public.payments (
  id           uuid primary key default gen_random_uuid(),
  customer_id  uuid not null references public.customers(id) on delete restrict,
  amount       numeric(12,2) not null check (amount > 0),
  branch_name  text not null,
  reference_no text,
  staff_id     uuid,
  staff_email  text,
  status       text not null check (status in ('Paid','Pending','Void')),
  paid_at      timestamptz not null default now(),
  created_at   timestamptz not null default now(),
  completed_by text,
  void_by      text,
  void_reason  text,
  check (status <> 'Paid' or btrim(coalesce(reference_no, '')) <> '')
);
comment on table public.payments is 'methmi-passbook';

create index if not exists payments_customer_idx on public.payments (customer_id, paid_at desc);
create index if not exists payments_paid_at_idx  on public.payments (paid_at desc);
-- the same reference cannot be entered twice for one customer
create unique index if not exists payments_ref_once
  on public.payments (customer_id, upper(btrim(reference_no)))
  where status <> 'Void' and reference_no is not null;

-- ---------- Who is staff / admin ----------

create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and active);
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = auth.uid() and active and role = 'admin');
$$;

-- Every new login starts switched OFF until an admin turns it on.
create or replace function public.passbook_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, email) values (new.id, new.email)
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists passbook_new_user on auth.users;
create trigger passbook_new_user after insert on auth.users
  for each row execute function public.passbook_new_user();

insert into public.profiles (id, email)
  select id, email from auth.users on conflict (id) do nothing;

-- ---------- Actions ----------

create or replace function public.complete_payment(p_id uuid, p_reference text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  if btrim(coalesce(p_reference, '')) = '' then raise exception 'reference_required'; end if;
  update public.payments
     set status = 'Paid', reference_no = btrim(p_reference), paid_at = now(),
         completed_by = (select email from public.profiles where id = auth.uid())
   where id = p_id and status = 'Pending';
  if not found then raise exception 'not_pending'; end if;
end $$;

create or replace function public.void_payment(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  if btrim(coalesce(p_reason, '')) = '' then raise exception 'reason_required'; end if;
  update public.payments
     set status = 'Void', void_reason = btrim(p_reason),
         void_by = (select email from public.profiles where id = auth.uid())
   where id = p_id and status <> 'Void';
  if not found then raise exception 'already_void'; end if;
end $$;

-- ---------- Loan length, finishing and early settlement ----------

alter table public.customers
  add column if not exists term_months int not null check (term_months in (3,6,9,12,15,18,24)),
  add column if not exists paid_before int not null default 0,
  add column if not exists loan_status text not null default 'Active' check (loan_status in ('Active','Completed','Settled')),
  add column if not exists auto_close  boolean not null default true,
  add column if not exists closed_at   timestamptz,
  add column if not exists closed_by   text;
alter table public.customers drop constraint if exists customers_paid_before_ok;
alter table public.customers add constraint customers_paid_before_ok check (paid_before >= 0 and paid_before < term_months);
alter table public.payments add column if not exists is_settlement boolean not null default false;

-- ---------- Branches (the admin adds more from the Staff screen) ----------

create table if not exists public.branches (
  name       text primary key check (btrim(name) <> '' and name = btrim(name)),
  active     boolean not null default true,
  created_at timestamptz not null default now()
);
insert into public.branches (name) values ('Mutur'), ('Periyapalam'), ('Serunuwara') on conflict do nothing;
insert into public.branches (name)
  select distinct btrim(assigned_branch) from public.profiles where btrim(assigned_branch) <> '' on conflict do nothing;
alter table public.customers add column if not exists branch_name text references public.branches(name);
-- One or two phone numbers, shown on bills and on the customer page.
alter table public.branches add column if not exists phone text check (phone ~ '^0[0-9]{9}( / 0[0-9]{9})?$');
alter table public.branches add column if not exists address text check (btrim(address) <> '' and length(address) <= 80);

-- ---------- Due dates, finance details and late charges ----------

alter table public.customers
  add column if not exists first_due      date,
  add column if not exists device_model   text,
  add column if not exists finance_amount numeric(12,2) check (finance_amount > 0),
  add column if not exists down_payment   numeric(12,2) check (down_payment >= 0),
  add column if not exists service_charge numeric(12,2) check (service_charge >= 0);
-- A late charge is kept apart from the instalment, so it never pays off the loan.
alter table public.payments add column if not exists late_fee numeric(12,2) not null default 0 check (late_fee >= 0);

-- ---------- Opening balances, penalties and settlement quotes ----------

alter table public.customers
  add column if not exists imei              text,
  add column if not exists opening_balance   numeric(12,2), -- instalment balance when an existing loan was entered
  add column if not exists settlement_amount numeric(12,2) check (settlement_amount > 0),
  add column if not exists settlement_on     date;
alter table public.customers drop constraint if exists customers_opening_ok;
alter table public.customers add constraint customers_opening_ok check (opening_balance >= 0);
alter table public.customers add column if not exists balance_on date; -- last matched with the finance company
-- a payment may be for a penalty only
alter table public.payments drop constraint if exists payments_amount_check;
alter table public.payments add constraint payments_amount_check check (amount >= 0 and amount + late_fee > 0);

-- Names of the people who take payments. One login can be shared; the name is chosen in the app.
create table if not exists public.staff_names (
  name       text primary key check (btrim(name) <> '' and name = btrim(name) and length(name) <= 40),
  active     boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists staff_names_once on public.staff_names (lower(name));
alter table public.payments add column if not exists staff_name text references public.staff_names(name);

-- What was read from the bank receipt. "receipt" is the name of its small picture in Storage.
alter table public.payments
  add column if not exists bank    text check (length(bank) <= 40),
  add column if not exists bank_at timestamptz,
  add column if not exists receipt uuid;

-- Money taken earlier (Pending) and now sent to the finance company, proved by its receipt.
create or replace function public.complete_with_receipt(p_id uuid, p_reference text, p_bank text, p_bank_at timestamptz, p_receipt uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.complete_payment(p_id, p_reference);
  update public.payments set bank = left(nullif(btrim(p_bank), ''), 40), bank_at = p_bank_at, receipt = coalesce(p_receipt, receipt) where id = p_id;
end $$;

create table if not exists public.charges (
  id          uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete restrict,
  amount      numeric(12,2) not null check (amount > 0),
  note        text,
  charged_on  date not null default (now() at time zone 'Asia/Colombo')::date,
  payment_id  uuid references public.payments(id),
  staff_email text,
  voided      boolean not null default false,
  void_by     text,
  created_at  timestamptz not null default now()
);
create index if not exists charges_customer_idx on public.charges (customer_id);

-- every time a balance is matched with the finance company, the old and new figures are kept
create table if not exists public.balance_log (
  id          bigint generated always as identity primary key,
  customer_id uuid not null references public.customers(id) on delete restrict,
  old_balance numeric(12,2) not null,
  new_balance numeric(12,2) not null,
  staff_email text,
  created_at  timestamptz not null default now()
);

create or replace function public.set_balance(p_customer uuid, p_balance numeric) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.customers; paid numeric;
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  if p_balance is null or p_balance < 0 then raise exception 'bad_balance'; end if;
  select * into c from public.customers where id = p_customer for update;
  if not found or c.loan_status <> 'Active' then raise exception 'loan_closed'; end if;
  paid := coalesce((select sum(amount) from public.payments where customer_id = c.id and status = 'Paid'), 0);
  insert into public.balance_log (customer_id, old_balance, new_balance, staff_email)
  values (c.id, coalesce(c.opening_balance, (c.term_months - c.paid_before) * c.monthly_amount) - paid, p_balance,
          (select email from public.profiles where id = auth.uid()));
  update public.customers set opening_balance = p_balance + paid,
         balance_on = (now() at time zone 'Asia/Colombo')::date where id = c.id;
end $$;

create or replace function public.passbook_penalty(p_customer uuid) returns numeric
language sql stable security definer set search_path = '' as $$
  select coalesce((select sum(amount) from public.charges where customer_id = p_customer and not voided), 0)
       - coalesce((select sum(late_fee) from public.payments where customer_id = p_customer and status = 'Paid'), 0);
$$;

create or replace function public.add_charge(p_id uuid, p_customer uuid, p_amount numeric, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare st text;
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  select loan_status into st from public.customers where id = p_customer for update;
  if st is distinct from 'Active' then raise exception 'loan_closed'; end if;
  insert into public.charges (id, customer_id, amount, note, staff_email)
  values (p_id, p_customer, p_amount, nullif(btrim(p_note), ''), (select email from public.profiles where id = auth.uid()))
  on conflict (id) do nothing;
end $$;

create or replace function public.void_charge(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare cid uuid;
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  update public.charges set voided = true, void_by = (select email from public.profiles where id = auth.uid())
   where id = p_id and not voided and payment_id is null returning customer_id into cid;
  if cid is not null then perform public.passbook_check_loan(cid); end if;
end $$;

create or replace function public.set_settlement(p_customer uuid, p_amount numeric) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  update public.customers set settlement_amount = p_amount,
         settlement_on = case when p_amount is not null then (now() at time zone 'Asia/Colombo')::date end
   where id = p_customer and loan_status = 'Active';
  if not found then raise exception 'loan_closed'; end if;
end $$;

-- ---------- Loans brought in from WorkHub24, waiting for their details ----------

-- The finance number arrives weeks after the phone is given, so it may be empty at first.
alter table public.customers alter column account_number drop not null;

create table if not exists public.waiting_loans (
  id              uuid primary key default gen_random_uuid(),
  finance_company text not null default 'Fintrex' check (finance_company in ('Fintrex','LesiPay')),
  ref_no          text unique,
  name            text not null,
  nic             text not null,
  phone           text,
  device_model    text,
  imei            text,
  finance_amount  numeric(12,2),
  down_payment    numeric(12,2),
  app_status      text,
  applied_on      date,
  removed         boolean not null default false,
  created_at      timestamptz not null default now()
);
alter table public.customers add column if not exists waiting_id uuid unique references public.waiting_loans(id);

-- A QR for every imported loan, before its details are added
alter table public.waiting_loans add column if not exists qr_token text not null default replace(gen_random_uuid()::text, '-', '');
alter table public.waiting_loans add column if not exists qr_printed_on date;
alter table public.waiting_loans add column if not exists nic_fails int not null default 0;
alter table public.waiting_loans add column if not exists nic_locked_until timestamptz;
create unique index if not exists waiting_loans_qr_key on public.waiting_loans (qr_token);

create or replace view public.waiting_list with (security_invoker = true) as
select w.* from public.waiting_loans w
 where not w.removed and not exists (select 1 from public.customers c where c.waiting_id = w.id or c.imei = w.imei);

-- The customer keeps the QR that the imported loan already had, so a printed sticker goes on working.
create or replace function public.passbook_keep_qr() returns trigger
language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  if new.waiting_id is null and new.imei is not null and new.finance_company = 'Fintrex' then
    select w.id into new.waiting_id from public.waiting_loans w
     where w.imei = new.imei and not w.removed and not exists (select 1 from public.customers c where c.waiting_id = w.id or c.imei = w.imei)
     order by w.applied_on desc nulls last limit 1;
  end if;
  if new.waiting_id is not null then
    select w.qr_token into k from public.waiting_loans w where w.id = new.waiting_id;
    if k is not null and not exists (select 1 from public.customers c where c.qr_token = k) then new.qr_token := k; end if;
  end if;
  return new;
end $$;
create or replace trigger passbook_keep_qr before insert on public.customers for each row execute function public.passbook_keep_qr();

create or replace function public.qr_printed(p_ids uuid[]) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  update public.waiting_loans set qr_printed_on = (now() at time zone 'Asia/Colombo')::date where id = any(p_ids);
end $$;

-- Takes the rows of a WorkHub24 export. Doing it again only refreshes the status and missing details.
create or replace function public.import_waiting(p_rows jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare a int; b int;
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  if jsonb_array_length(p_rows) > 5000 then raise exception 'too_many'; end if;
  with x as (
    insert into public.waiting_loans as w (finance_company, ref_no, name, nic, phone, device_model, imei, finance_amount, down_payment, app_status, applied_on)
    select 'Fintrex', r.ref_no, r.name, r.nic, r.phone, r.device_model, r.imei, r.finance_amount, r.down_payment, r.app_status, r.applied_on
      from jsonb_to_recordset(p_rows) as r(ref_no text, name text, nic text, phone text, device_model text, imei text,
                                           finance_amount numeric, down_payment numeric, app_status text, applied_on date)
     where coalesce(r.ref_no, '') <> '' and coalesce(r.name, '') <> '' and r.nic ~ '^([0-9]{9}[VX]|[0-9]{12})$'
    on conflict (ref_no) do update set app_status = excluded.app_status,
       phone = coalesce(excluded.phone, w.phone), finance_amount = coalesce(excluded.finance_amount, w.finance_amount),
       down_payment = coalesce(excluded.down_payment, w.down_payment), device_model = coalesce(excluded.device_model, w.device_model)
     where not w.removed
    returning (xmax = 0) as fresh)
  select count(*) filter (where fresh), count(*) filter (where not fresh) into a, b from x;
  return jsonb_build_object('added', a, 'updated', b);
end $$;

create or replace function public.set_account(p_customer uuid, p_account text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  if btrim(coalesce(p_account, '')) = '' then raise exception 'account_required'; end if;
  update public.customers set account_number = btrim(p_account) where id = p_customer and account_number is null;
  if not found then raise exception 'account_exists'; end if;
end $$;

-- Staff email and date are set here, not trusted from the phone. Staff choose the
-- branch; if none is chosen their own branch is used.
create or replace function public.passbook_stamp_payment() returns trigger
language plpgsql security definer set search_path = '' as $$
declare p public.profiles; st text;
begin
  if auth.uid() is null then return new; end if;
  select * into p from public.profiles where id = auth.uid() and active;
  if not found then raise exception 'not_staff'; end if;
  if new.status not in ('Paid','Pending') then raise exception 'bad_status'; end if;
  select loan_status into st from public.customers where id = new.customer_id for update;
  if st <> 'Active' and not exists (select 1 from public.payments where id = new.id) then
    raise exception 'loan_closed';
  end if;
  new.branch_name  := coalesce(nullif(btrim(new.branch_name), ''), btrim(p.assigned_branch));
  if new.branch_name = '' then raise exception 'no_branch'; end if;
  if not exists (select 1 from public.branches where name = new.branch_name and active) then raise exception 'bad_branch'; end if;
  new.staff_name   := nullif(btrim(coalesce(new.staff_name, current_setting('passbook.staff', true))), '');
  if new.staff_name is not null and not exists (select 1 from public.staff_names where name = new.staff_name and active) then raise exception 'bad_staff'; end if;
  new.staff_id     := p.id;
  new.staff_email  := p.email;
  new.reference_no := nullif(btrim(new.reference_no), '');
  new.created_at   := now();
  new.completed_by := null; new.void_by := null; new.void_reason := null;
  if p.role <> 'admin' or new.paid_at is null or new.paid_at > now() then
    new.paid_at := now();
  end if;
  return new;
end $$;

drop trigger if exists passbook_stamp_payment on public.payments;
create trigger passbook_stamp_payment before insert on public.payments
  for each row execute function public.passbook_stamp_payment();

-- Closes a loan when every instalment is paid; opens it again if one is cancelled.
create or replace function public.passbook_check_loan(p_customer uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.customers; done boolean;
begin
  select * into c from public.customers where id = p_customer for update;
  if not c.auto_close then return; end if;
  done := coalesce(c.term_months * c.monthly_amount - c.opening_balance, c.paid_before * c.monthly_amount)
        + coalesce((select sum(amount) from public.payments where customer_id = c.id and status = 'Paid'), 0)
        >= c.term_months * c.monthly_amount and public.passbook_penalty(c.id) <= 0;
  if done and c.loan_status = 'Active' then
    update public.customers set loan_status = 'Completed', closed_at = now(),
           closed_by = (select email from public.profiles where id = auth.uid()) where id = c.id;
  elsif not done and c.loan_status = 'Completed' then
    update public.customers set loan_status = 'Active', closed_at = null, closed_by = null where id = c.id;
  end if;
end $$;

create or replace function public.passbook_after_payment() returns trigger
language plpgsql security definer set search_path = '' as $$
declare owed numeric;
begin
  if tg_op = 'UPDATE' and new.status = 'Void' and old.status <> 'Void' and new.is_settlement then
    update public.customers set loan_status = 'Active', closed_at = null, closed_by = null
     where id = new.customer_id and loan_status = 'Settled';
  end if;
  if new.status = 'Paid' and (tg_op = 'INSERT' or old.status <> 'Paid') then
    -- a penalty collected without being entered first is recorded as a charge too
    owed := public.passbook_penalty(new.customer_id);
    if owed < 0 then
      insert into public.charges (customer_id, amount, payment_id, staff_email)
      values (new.customer_id, -owed, new.id, new.staff_email);
    end if;
    -- an old settlement quote is wrong after a payment
    update public.customers set settlement_amount = null, settlement_on = null
     where id = new.customer_id and settlement_amount is not null;
  elsif tg_op = 'UPDATE' and new.status = 'Void' then
    update public.charges set voided = true, void_by = new.void_by where payment_id = new.id and not voided;
  end if;
  perform public.passbook_check_loan(new.customer_id);
  return null;
end $$;
drop trigger if exists passbook_after_payment on public.payments;
create trigger passbook_after_payment after insert or update of status on public.payments
  for each row execute function public.passbook_after_payment();

create or replace function public.passbook_after_customer() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.passbook_check_loan(new.id);
  return null;
end $$;
drop trigger if exists passbook_after_customer on public.customers;
create trigger passbook_after_customer after update of term_months, monthly_amount, paid_before, opening_balance on public.customers
  for each row execute function public.passbook_after_customer();

-- Early settlement: saves the settlement payment and closes the loan together.
-- Closing without a payment (settled directly with the finance company) is admin only.
drop function if exists public.settle_loan(uuid, uuid, numeric, text);
create or replace function public.settle_loan(p_customer uuid, p_payment uuid, p_amount numeric, p_reference text, p_branch text default null) returns void
language plpgsql security definer set search_path = '' as $$
declare st text;
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  select loan_status into st from public.customers where id = p_customer for update;
  if st is null then raise exception 'not_found'; end if;
  if exists (select 1 from public.payments where id = p_payment and customer_id = p_customer and is_settlement) then return; end if;
  if st <> 'Active' then raise exception 'loan_closed'; end if;
  if exists (select 1 from public.payments where customer_id = p_customer and status = 'Pending') then
    raise exception 'has_pending';
  end if;
  if coalesce(p_amount, 0) > 0 then
    if btrim(coalesce(p_reference, '')) = '' then raise exception 'reference_required'; end if;
    insert into public.payments (id, customer_id, amount, reference_no, status, branch_name, is_settlement)
    values (p_payment, p_customer, p_amount, p_reference, 'Paid', coalesce(p_branch, ''), true);
  elsif not public.is_admin() then
    raise exception 'not_admin';
  end if;
  update public.customers set loan_status = 'Settled', closed_at = now(),
         closed_by = (select email from public.profiles where id = auth.uid())
   where id = p_customer;
end $$;

-- The same, with the name of the person who took the money (read by passbook_stamp_payment).
create or replace function public.settle_with_staff(p_customer uuid, p_payment uuid, p_amount numeric, p_reference text, p_branch text, p_staff text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform set_config('passbook.staff', coalesce(p_staff, ''), true);
  perform public.settle_loan(p_customer, p_payment, p_amount, p_reference, p_branch);
end $$;

-- After an admin reopens a loan it no longer closes by itself.
create or replace function public.reopen_loan(p_customer uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  update public.customers set loan_status = 'Active', auto_close = false, closed_at = null, closed_by = null
   where id = p_customer and loan_status <> 'Active';
end $$;

-- ---------- Admin PIN (asked before something is removed) ----------

create table if not exists public.app_secrets (
  id           boolean primary key default true check (id),
  salt         text not null default replace(gen_random_uuid()::text, '-', ''),
  pin_hash     text,
  fails        int not null default 0,
  locked_until timestamptz
);
create or replace function public.passbook_check_pin(p_pin text) returns text
language plpgsql security definer set search_path = '' as $$
declare s public.app_secrets;
begin
  select * into s from public.app_secrets for update;
  if s.pin_hash is null then return 'no_pin'; end if;
  if s.locked_until > now() then return 'locked'; end if;
  if s.pin_hash = encode(sha256(convert_to(s.salt || coalesce(p_pin, ''), 'UTF8')), 'hex') then
    update public.app_secrets set fails = 0, locked_until = null;
    return 'ok';
  end if;
  update public.app_secrets set fails = case when s.fails >= 4 then 0 else s.fails + 1 end,
         locked_until = case when s.fails >= 4 then now() + interval '15 minutes' end;
  return 'wrong';
end $$;
create or replace function public.set_pin(p_old text, p_new text) returns text
language plpgsql security definer set search_path = '' as $$
declare r text;
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  if p_new !~ '^[0-9]{4,8}$' then raise exception 'bad_pin'; end if;
  insert into public.app_secrets (id) values (true) on conflict do nothing;
  r := public.passbook_check_pin(p_old);
  if r not in ('ok', 'no_pin') then return r; end if;
  update public.app_secrets set pin_hash = encode(sha256(convert_to(salt || p_new, 'UTF8')), 'hex'), fails = 0, locked_until = null;
  return 'ok';
end $$;
create or replace function public.remove_waiting(p_id uuid, p_pin text) returns text
language plpgsql security definer set search_path = '' as $$
declare r text;
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  r := public.passbook_check_pin(p_pin);
  if r = 'ok' then update public.waiting_loans set removed = true where id = p_id; end if;
  return r;
end $$;

-- ---------- Finished loans leave the database ----------
-- 35 days after a loan closes everything about it is deleted. Until then an admin can reopen it.
-- Only the QR code itself is kept, so an old sticker still answers "this loan is finished".

create table if not exists public.finished_qr (token text primary key, finished_on date not null default current_date);
create table if not exists public.receipt_trash (id uuid primary key);

create or replace function public.passbook_wipe(p_customer uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare c public.customers;
begin
  select * into c from public.customers where id = p_customer for update;
  if not found or c.loan_status = 'Active' then raise exception 'loan_active'; end if;
  insert into public.finished_qr (token, finished_on) values (c.qr_token, c.closed_at::date) on conflict do nothing;
  insert into public.receipt_trash select receipt from public.payments where customer_id = c.id and receipt is not null on conflict do nothing;
  delete from public.charges where customer_id = c.id;
  delete from public.balance_log where customer_id = c.id;
  delete from public.payments where customer_id = c.id;
  delete from public.customers where id = c.id;
  -- The imported row keeps only its loan reference, so importing the same file again cannot bring it back.
  update public.waiting_loans set removed = true, name = '-', nic = '-', phone = null, imei = null, device_model = null,
         finance_amount = null, down_payment = null where id = c.waiting_id or imei = c.imei;
end $$;
create or replace function public.purge_finished() returns int
language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  for r in select id from public.customers where loan_status <> 'Active' and closed_at < now() - interval '35 days' order by closed_at limit 200 loop
    perform public.passbook_wipe(r.id); n := n + 1;
  end loop;
  return n;
end $$;
create or replace function public.delete_finished(p_customer uuid, p_pin text) returns text
language plpgsql security definer set search_path = '' as $$
declare r text;
begin
  if not public.is_admin() then raise exception 'not_admin'; end if;
  r := public.passbook_check_pin(p_pin);
  if r = 'ok' then perform public.passbook_wipe(p_customer); end if;
  return r;
end $$;
create or replace function public.trash_done(p_ids uuid[]) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  delete from public.receipt_trash where id = any(p_ids);
end $$;

-- ---------- iPhone: a Shortcut sends receipts with a key that belongs to one phone ----------

create table if not exists public.share_keys (
  hash       text primary key,
  created_by uuid not null,
  created_at timestamptz not null default now()
);
create or replace function public.new_share_key(p_old text default null) returns text
language plpgsql security definer set search_path = '' as $$
declare k text := replace(gen_random_uuid()::text, '-', '');
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  delete from public.share_keys where hash = encode(sha256(convert_to(p_old, 'UTF8')), 'hex');
  insert into public.share_keys (hash, created_by) values (encode(sha256(convert_to(k, 'UTF8')), 'hex'), auth.uid());
  return k;
end $$;

-- The ONLY thing a customer (not logged in) can call. It needs the exact code
-- from the QR and never returns the NIC, phone or full account number.
-- Once the loan is finished the QR shows no details at all.
create or replace function public.get_passbook(p_token text, p_nic4 text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c public.customers; w public.waiting_loans; paid numeric;
begin
  select * into c from public.customers where qr_token = p_token for update;
  if not found then
    if exists (select 1 from public.finished_qr where token = p_token) then return jsonb_build_object('status', 'closed'); end if;
    -- A sticker printed before the shop added the details: says so, after the same NIC check.
    select * into w from public.waiting_loans where qr_token = p_token and not removed
       and not exists (select 1 from public.customers x where x.waiting_id = waiting_loans.id) for update;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    if w.nic_locked_until > now() then return jsonb_build_object('status', 'locked'); end if;
    if p_nic4 is null then return jsonb_build_object('status', 'nic_required'); end if;
    if p_nic4 <> right(regexp_replace(w.nic, '[^0-9]', '', 'g'), 4) then
      update public.waiting_loans set nic_locked_until = case when w.nic_fails >= 4 then now() + interval '15 minutes' end,
             nic_fails = case when w.nic_fails >= 4 then 0 else w.nic_fails + 1 end where id = w.id;
      return jsonb_build_object('status', 'nic_wrong');
    end if;
    if w.nic_fails > 0 then update public.waiting_loans set nic_fails = 0 where id = w.id; end if;
    return jsonb_build_object('status', 'preparing', 'name', w.name, 'finance_company', w.finance_company, 'device_model', w.device_model,
      'contacts', coalesce((select jsonb_agg(jsonb_build_object('name', b.name, 'address', b.address, 'phone', b.phone) order by b.created_at, b.name)
        from public.branches b where b.active and b.phone is not null), '[]'::jsonb));
  end if;
  if c.loan_status <> 'Active' then return jsonb_build_object('status', 'closed'); end if;

  -- Every customer must type the last 4 digits of the NIC.
  if c.nic_locked_until > now() then return jsonb_build_object('status', 'locked'); end if;
  if p_nic4 is null then return jsonb_build_object('status', 'nic_required'); end if;
  if p_nic4 <> right(regexp_replace(c.nic, '[^0-9]', '', 'g'), 4) then
    update public.customers
       set nic_locked_until = case when c.nic_fails >= 4 then now() + interval '15 minutes' end,
           nic_fails        = case when c.nic_fails >= 4 then 0 else c.nic_fails + 1 end
     where id = c.id;
    return jsonb_build_object('status', 'nic_wrong');
  end if;
  if c.nic_fails > 0 then update public.customers set nic_fails = 0 where id = c.id; end if;

  paid := coalesce(c.term_months * c.monthly_amount - c.opening_balance, c.paid_before * c.monthly_amount)
        + coalesce((select sum(amount) from public.payments where customer_id = c.id and status = 'Paid'), 0);
  return jsonb_build_object(
    'status', 'ok',
    'name', c.name,
    'finance_company', c.finance_company,
    'account_last4', right(c.account_number, 4),
    'monthly_amount', c.monthly_amount,
    'term_months', c.term_months,
    'first_due', c.first_due,
    'device_model', c.device_model,
    'branch', c.branch_name,
    'contacts', coalesce((
      select jsonb_agg(jsonb_build_object('name', b.name, 'address', b.address, 'phone', b.phone) order by b.name is distinct from c.branch_name, b.created_at, b.name)
        from public.branches b where b.active and b.phone is not null), '[]'::jsonb),
    'months_paid', greatest(0, least(c.term_months, floor(paid / c.monthly_amount))),
    'balance_on', c.balance_on,
    'remaining', greatest(0, c.term_months * c.monthly_amount - paid),
    'penalty', greatest(0, public.passbook_penalty(c.id)),
    'settlement_amount', c.settlement_amount,
    'settlement_on', c.settlement_on,
    'charges', coalesce((
      select jsonb_agg(jsonb_build_object('amount', h.amount, 'note', h.note, 'charged_on', h.charged_on) order by h.created_at desc)
        from public.charges h where h.customer_id = c.id and not h.voided), '[]'::jsonb),
    'payments', coalesce((
      select jsonb_agg(jsonb_build_object('amount', p.amount, 'late_fee', p.late_fee, 'status', p.status,
                                          'paid_at', p.paid_at, 'branch', p.branch_name,
                                          'reference_no', case when p.reference_no like 'WorkHub24 %' then null else p.reference_no end)
                       order by p.paid_at desc)
        from public.payments p where p.customer_id = c.id and p.status <> 'Void'), '[]'::jsonb));
end $$;

create index if not exists customers_newest_idx on public.customers (created_at desc, id);
create index if not exists charges_payment_idx on public.charges (payment_id);
create index if not exists balance_log_customer_idx on public.balance_log (customer_id);

-- Totals for the Payments screen. No date = everything still waiting.
create or replace function public.payment_totals(p_from timestamptz default null) returns table (branch_name text, staff_name text, total numeric)
language sql stable set search_path = '' as $$
  select p.branch_name, p.staff_name, sum(p.amount + p.late_fee) from public.payments p
   where p.status = case when p_from is null then 'Pending' else 'Paid' end
     and (p_from is null or p.paid_at >= p_from) and coalesce(p.reference_no, '') not like 'WorkHub24 %'
   group by 1, 2
$$;

-- ---------- Bills waiting for a shop PC ----------
-- A phone adds a row; the PC of that payment's branch takes it, prints it and marks it done.

create table if not exists public.print_jobs (
  id         uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id) on delete cascade,
  lang       text not null default 'en' check (lang in ('en','si','ta')),
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  printed_at timestamptz
);
create index if not exists print_jobs_waiting on public.print_jobs (created_at) where printed_at is null;
create index if not exists print_jobs_payment on public.print_jobs (payment_id);

create or replace function public.claim_print(p_branch text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare j public.print_jobs;
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  update public.print_jobs set claimed_at = now()
   where id = (select q.id from public.print_jobs q join public.payments p on p.id = q.payment_id
                where q.printed_at is null and p.status = 'Paid' and p.branch_name = p_branch
                  and q.created_at > now() - interval '12 hours'
                  and (q.claimed_at is null or q.claimed_at < now() - interval '10 minutes')
                order by q.created_at limit 1 for update of q skip locked)
  returning * into j;
  if j.id is null then return null; end if;
  return jsonb_build_object('id', j.id, 'payment_id', j.payment_id, 'lang', j.lang);
end $$;

create or replace function public.print_done(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_staff() then raise exception 'not_staff'; end if;
  update public.print_jobs set printed_at = now() where id = p_id and printed_at is null;
  delete from public.print_jobs where created_at < now() - interval '7 days';
end $$;

-- ---------- Lists for the staff screens (follow the rules below) ----------

create or replace view public.customer_list with (security_invoker = true) as
select c.id, c.qr_token, c.name, c.nic, c.phone, c.finance_company, c.account_number,
       c.monthly_amount, c.require_nic, c.created_at,
       exists (select 1 from public.payments p
                where p.customer_id = c.id and p.status = 'Paid'
                  and date_trunc('month', p.paid_at at time zone 'Asia/Colombo')
                    = date_trunc('month', now() at time zone 'Asia/Colombo')) as paid_this_month,
       exists (select 1 from public.payments p
                where p.customer_id = c.id and p.status = 'Pending') as has_pending,
       c.term_months, c.paid_before, c.loan_status, c.closed_at, c.closed_by,
       greatest(0, least(c.term_months, floor(t.paid / c.monthly_amount))) as months_paid,
       greatest(0, c.term_months * c.monthly_amount - t.paid) as remaining,
       c.branch_name, c.first_due, c.device_model, c.finance_amount, c.down_payment, c.service_charge,
       case when c.loan_status = 'Active' then greatest(0, (
         select count(*) from generate_series(0, c.term_months - 1) g
          where (c.first_due + make_interval(months => g))::date < (now() at time zone 'Asia/Colombo')::date)
         - greatest(0, floor(t.paid / c.monthly_amount))) else 0 end as overdue,
       c.imei, c.opening_balance, c.settlement_amount, c.settlement_on,
       greatest(0, coalesce((select sum(h.amount) from public.charges h where h.customer_id = c.id and not h.voided), 0)
                 - coalesce((select sum(p.late_fee) from public.payments p where p.customer_id = c.id and p.status = 'Paid'), 0)) as penalty,
       c.balance_on
  from public.customers c
  cross join lateral (select coalesce(c.term_months * c.monthly_amount - c.opening_balance, c.paid_before * c.monthly_amount) + coalesce(sum(p.amount), 0) as paid
                        from public.payments p where p.customer_id = c.id and p.status = 'Paid') t;

create or replace view public.payment_list with (security_invoker = true) as
select p.id, p.customer_id, p.amount, p.branch_name, p.reference_no, p.staff_email, p.status,
       p.paid_at, p.void_reason, c.name as customer_name, c.finance_company, c.qr_token, p.is_settlement, p.late_fee,
       p.bank, p.bank_at, p.receipt, p.staff_name
  from public.payments p join public.customers c on c.id = p.customer_id;

-- ---------- Row Level Security ----------

alter table public.profiles  enable row level security;
alter table public.customers enable row level security;
alter table public.payments  enable row level security;

drop policy if exists "read own or admin" on public.profiles;
create policy "read own or admin" on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_admin());
drop policy if exists "admin updates" on public.profiles;
create policy "admin updates" on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "staff read" on public.customers;
create policy "staff read" on public.customers for select to authenticated using (public.is_staff());
drop policy if exists "staff add" on public.customers;
create policy "staff add" on public.customers for insert to authenticated with check (public.is_staff());
drop policy if exists "admin edits" on public.customers;
create policy "admin edits" on public.customers for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists "staff read" on public.payments;
create policy "staff read" on public.payments for select to authenticated using (public.is_staff());
drop policy if exists "staff add" on public.payments;
create policy "staff add" on public.payments for insert to authenticated with check (public.is_staff());
alter table public.waiting_loans enable row level security;
drop policy if exists "staff read" on public.waiting_loans;
create policy "staff read" on public.waiting_loans for select to authenticated using (public.is_staff());
drop policy if exists "admin removes" on public.waiting_loans;
create policy "admin removes" on public.waiting_loans for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
alter table public.balance_log enable row level security;
drop policy if exists "admin read" on public.balance_log;
create policy "admin read" on public.balance_log for select to authenticated using (public.is_admin());
alter table public.charges enable row level security;
drop policy if exists "staff read" on public.charges;
create policy "staff read" on public.charges for select to authenticated using (public.is_staff());

alter table public.branches enable row level security;
drop policy if exists "staff read" on public.branches;
create policy "staff read" on public.branches for select to authenticated using (public.is_staff());
drop policy if exists "admin adds" on public.branches;
create policy "admin adds" on public.branches for insert to authenticated with check (public.is_admin());
drop policy if exists "admin edits" on public.branches;
create policy "admin edits" on public.branches for update to authenticated
  using (public.is_admin()) with check (public.is_admin());
alter table public.staff_names enable row level security;
drop policy if exists "staff read" on public.staff_names;
create policy "staff read" on public.staff_names for select to authenticated using (public.is_staff());
drop policy if exists "admin adds" on public.staff_names;
create policy "admin adds" on public.staff_names for insert to authenticated with check (public.is_admin());
drop policy if exists "admin edits" on public.staff_names;
create policy "admin edits" on public.staff_names for update to authenticated using (public.is_admin()) with check (public.is_admin());

alter table public.print_jobs enable row level security;
drop policy if exists "staff read" on public.print_jobs;
create policy "staff read" on public.print_jobs for select to authenticated using (public.is_staff());
drop policy if exists "staff add" on public.print_jobs;
create policy "staff add" on public.print_jobs for insert to authenticated with check (public.is_staff());
-- No update or delete rule on payments: only complete_payment / void_payment can change one.

revoke all on public.staff_names, public.print_jobs, public.waiting_loans, public.waiting_list, public.balance_log, public.charges, public.branches, public.profiles, public.customers, public.payments,
              public.customer_list, public.payment_list from anon, authenticated;
grant insert (name), update (active, phone, address) on public.branches to authenticated;
alter table public.app_secrets enable row level security;
alter table public.finished_qr enable row level security;
alter table public.share_keys enable row level security;
alter table public.receipt_trash enable row level security;
drop policy if exists "staff read" on public.receipt_trash;
create policy "staff read" on public.receipt_trash for select to authenticated using (public.is_staff());
revoke all on public.app_secrets, public.finished_qr, public.share_keys, public.receipt_trash from anon, authenticated;
grant select on public.receipt_trash to authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'service_role') then grant select on public.share_keys to service_role; end if;
end $$;
grant select, insert (name), update (active) on public.staff_names to authenticated;
grant insert (id, payment_id, lang) on public.print_jobs to authenticated;
grant select on public.print_jobs, public.waiting_loans, public.waiting_list, public.balance_log, public.charges, public.branches, public.profiles, public.customers, public.payments,
                public.customer_list, public.payment_list to authenticated;
grant update (full_name, role, assigned_branch, active) on public.profiles to authenticated;
grant insert (name, nic, phone, finance_company, account_number, monthly_amount, require_nic, term_months, paid_before, branch_name,
  first_due, device_model, finance_amount, down_payment, service_charge, imei, opening_balance, waiting_id)
  on public.customers to authenticated;
grant update (name, nic, phone, finance_company, account_number, monthly_amount, require_nic, qr_token, term_months, paid_before, branch_name,
  first_due, device_model, finance_amount, down_payment, service_charge, imei, opening_balance)
  on public.customers to authenticated;
grant insert (id, customer_id, amount, reference_no, status, paid_at, branch_name, late_fee, bank, bank_at, receipt, staff_name) on public.payments to authenticated;

revoke all on function public.qr_printed(uuid[]), public.passbook_keep_qr(), public.payment_totals(timestamptz), public.passbook_check_pin(text), public.set_pin(text, text), public.remove_waiting(uuid, text), public.passbook_wipe(uuid), public.purge_finished(), public.delete_finished(uuid, text), public.trash_done(uuid[]), public.new_share_key(text), public.settle_with_staff(uuid, uuid, numeric, text, text, text), public.claim_print(text), public.print_done(uuid), public.import_waiting(jsonb), public.set_account(uuid, text), public.set_balance(uuid, numeric), public.passbook_penalty(uuid), public.add_charge(uuid, uuid, numeric, text), public.void_charge(uuid),
  public.set_settlement(uuid, numeric), public.is_staff(), public.is_admin(), public.passbook_new_user(),
  public.passbook_stamp_payment(), public.passbook_check_loan(uuid), public.passbook_after_payment(),
  public.passbook_after_customer(), public.settle_loan(uuid, uuid, numeric, text, text), public.reopen_loan(uuid),
  public.complete_payment(uuid, text), public.complete_with_receipt(uuid, text, text, timestamptz, uuid),
  public.void_payment(uuid, text), public.get_passbook(text, text) from public, anon, authenticated;
grant execute on function public.qr_printed(uuid[]), public.payment_totals(timestamptz), public.set_pin(text, text), public.remove_waiting(uuid, text), public.purge_finished(), public.delete_finished(uuid, text), public.trash_done(uuid[]), public.new_share_key(text), public.settle_with_staff(uuid, uuid, numeric, text, text, text), public.claim_print(text), public.print_done(uuid), public.import_waiting(jsonb), public.set_account(uuid, text), public.set_balance(uuid, numeric), public.add_charge(uuid, uuid, numeric, text), public.void_charge(uuid),
  public.set_settlement(uuid, numeric), public.is_staff(), public.is_admin(),
  public.complete_payment(uuid, text), public.complete_with_receipt(uuid, text, text, timestamptz, uuid), public.void_payment(uuid, text),
  public.settle_loan(uuid, uuid, numeric, text, text), public.reopen_loan(uuid) to authenticated;
grant execute on function public.get_passbook(text, text) to anon, authenticated;

-- ---------- Receipt pictures (private; about 10 KB each) ----------
-- Staff can add and look. One can be removed only after its loan was deleted.

do $$ begin
  if to_regclass('storage.objects') is not null then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
      values ('receipts', 'receipts', false, 102400, array['image/webp', 'image/jpeg'])
      on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
    drop policy if exists "passbook staff add receipts" on storage.objects;
    create policy "passbook staff add receipts" on storage.objects for insert to authenticated
      with check (bucket_id = 'receipts' and public.is_staff() and name ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');
    drop policy if exists "passbook staff see receipts" on storage.objects;
    create policy "passbook staff see receipts" on storage.objects for select to authenticated
      using (bucket_id = 'receipts' and public.is_staff());
    drop policy if exists "passbook clear deleted receipts" on storage.objects;
    create policy "passbook clear deleted receipts" on storage.objects for delete to authenticated
      using (bucket_id = 'receipts' and public.is_staff() and exists (select 1 from public.receipt_trash r where r.id::text = name));
    insert into storage.buckets (id, name, public, file_size_limit) values ('inbox', 'inbox', false, 8388608) on conflict (id) do update set public = false;
    drop policy if exists "passbook staff open inbox" on storage.objects;
    create policy "passbook staff open inbox" on storage.objects for select to authenticated using (bucket_id = 'inbox' and public.is_staff());
    drop policy if exists "passbook staff empty inbox" on storage.objects;
    create policy "passbook staff empty inbox" on storage.objects for delete to authenticated using (bucket_id = 'inbox' and public.is_staff());
  end if;
end $$;

commit;

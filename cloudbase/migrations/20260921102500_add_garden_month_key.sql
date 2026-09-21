-- Add an explicit, indexed month key for Theo Garden.
-- CloudBase PostgreSQL REST does not consistently support PostgREST-style
-- compound date range filters, while simple equality filters are reliable.
alter table public.garden_entries
  add column if not exists month_key text;

update public.garden_entries
set month_key = to_char(day, 'YYYY-MM')
where month_key is null;

alter table public.garden_entries
  alter column month_key set not null;

alter table public.garden_entries
  drop constraint if exists garden_entries_month_key_check;

alter table public.garden_entries
  add constraint garden_entries_month_key_check
  check (month_key ~ '^[0-9]{4}-[0-9]{2}$');

create index if not exists garden_entries_month_key_idx
  on public.garden_entries(month_key, day desc, ts desc);

create table owners(user_id uuid primary key references auth.users on delete cascade);
alter table owners enable row level security;
create function is_owner() returns boolean language sql security definer set search_path=public
as $$ select exists(select 1 from owners where user_id=auth.uid()) $$;
create table posts(
 id uuid primary key default gen_random_uuid(), slug text unique not null,
 title text not null, description text, content text, cover_url text, category text,
 tags text[] default '{}', author text default 'The Byte Diaries', published_at date,
 status text not null default 'draft' check(status in('draft','published')),
 created_at timestamptz default now(), updated_at timestamptz default now());
create function touch() returns trigger language plpgsql as $$ begin new.updated_at=now(); return new; end $$;
create trigger posts_touch before update on posts for each row execute function touch();
alter table posts enable row level security;
create policy read_published on posts for select using(status='published');
create policy owner_all on posts for all to authenticated using(is_owner()) with check(is_owner());
insert into storage.buckets(id,name,public) values('covers','covers',true);
create policy owner_covers on storage.objects for all to authenticated
using(bucket_id='covers' and is_owner()) with check(bucket_id='covers' and is_owner());

-- API access (required on new Supabase projects; RLS still limits rows)
grant usage on schema public to anon, authenticated;
grant select on public.posts to anon;
grant select, insert, update, delete on public.posts to authenticated;
grant execute on function public.is_owner() to authenticated;

-- Run AFTER creating your user in Authentication (change the email):
-- insert into owners select id from auth.users where email='you@example.com';

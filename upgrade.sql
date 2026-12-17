-- Run once. Lets signed-in readers publish their own posts.
alter table posts add column if not exists author_id uuid default auth.uid();
update posts set author_id=(select user_id from owners limit 1) where author_id is null;

-- Block unsafe links and web addresses from strangers
alter table posts drop constraint if exists safe_post;
alter table posts add constraint safe_post check (
 slug ~ '^[a-z0-9-]+$'
 and coalesce(cover_url,'') ~ '^(https://[^[:space:]''"()\\;]+)?$'
 and length(title)<=200 and length(coalesce(content,''))<=50000) not valid;

create or replace function set_author() returns trigger language plpgsql as $$
begin
 if auth.uid() is not null then
  new.author_id=auth.uid();
  new.author=case when is_owner() then 'The Byte Diaries' else 'Community writer' end;
 end if;
 return new;
end $$;
drop trigger if exists posts_author on posts;
create trigger posts_author before insert or update on posts for each row execute function set_author();

drop policy if exists owner_all on posts;
drop policy if exists own_posts on posts;
create policy own_posts on posts for all to authenticated
 using(author_id=auth.uid()) with check(author_id=auth.uid());
drop policy if exists owner_remove on posts;
create policy owner_remove on posts for delete to authenticated using(is_owner());

-- Cover uploads: images only, 2 MB max, each user in their own folder
update storage.buckets set file_size_limit=2097152,
 allowed_mime_types=array['image/jpeg','image/png','image/webp','image/gif'] where id='covers';
drop policy if exists user_covers on storage.objects;
create policy user_covers on storage.objects for insert to authenticated
 with check(bucket_id='covers' and (storage.foldername(name))[1]=auth.uid()::text);

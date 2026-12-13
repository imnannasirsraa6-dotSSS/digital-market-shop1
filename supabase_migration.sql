-- Review and back up first. Do not rerun blindly: this stops if the private
-- admin table, admin-check function, or new policy names already exist.
-- This migration does not delete the five tables or their data. It removes
-- only the three named broad policies below; audit all other policies.
begin;
create schema if not exists shop_private;
do $$ begin
 if to_regclass('shop_private.admins') is not null then raise exception 'shop_private.admins already exists; review manually'; end if;
 if to_regprocedure('public.is_shop_admin()') is not null then raise exception 'public.is_shop_admin() already exists; review manually'; end if;
end $$;
create table shop_private.admins(user_id uuid primary key references auth.users(id) on delete cascade);
revoke all on shop_private.admins from public, anon, authenticated;
create function public.is_shop_admin() returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from shop_private.admins a where a.user_id=auth.uid()) $$;
revoke all on function public.is_shop_admin() from public, anon;
grant execute on function public.is_shop_admin() to authenticated;
-- products.status already exists in the owner's schema; no extra product columns are added.
alter table public.orders add column if not exists owner_uid uuid references auth.users(id) on delete set null;
alter table public.orders add column if not exists country_code text;
alter table public.orders add column if not exists product_id bigint references public.products(id) on delete set null;
alter table public.orders add column if not exists attachment_path text;
alter table public.messages add column if not exists owner_uid uuid references auth.users(id) on delete set null;
alter table public.products enable row level security;
alter table public.amazon_products enable row level security;
alter table public.orders enable row level security;
alter table public.messages enable row level security;
alter table public.admin_settings enable row level security;
drop policy if exists products_public_read on public.products;
create policy shop_products_public on public.products for select to anon, authenticated using (status = 'active');
create policy shop_products_admin on public.products for all to authenticated using (public.is_shop_admin()) with check (public.is_shop_admin());
-- The owner's existing amazon_products_public_read policy remains unchanged.
create policy shop_amazon_admin on public.amazon_products for all to authenticated using (public.is_shop_admin()) with check (public.is_shop_admin());
drop policy if exists orders_insert_only on public.orders;
create policy shop_order_insert on public.orders for insert to authenticated with check (
 owner_uid=auth.uid() and payment_status='pending' and payment_method='Payhip'
 and country_code is not null and country_code<>'PK' and country_code ~ '^[A-Z]{2}$'
 and char_length(coalesce(customer_name,'')) between 1 and 120
 and char_length(coalesce(customer_email,'')) between 3 and 254
 and char_length(coalesce(design_details,'')) between 1 and 5000
 and (attachment_path is null or split_part(attachment_path,'/',1)=auth.uid()::text)
 and exists (select 1 from public.products p where p.id=product_id and p.status='active' and p.category ~* '(service|editing|video|reel|tiktok|logo|graphics|design|thumbnail|invitation|banner|business card)' and p.price_usd>0 and p.image_url is not null and p.payhip_url is not null and p.name=product_name and single_or_bundle=case when p.is_bundle then 'BUNDLE' else 'SINGLE' end)
);
create policy shop_order_admin_select on public.orders for select to authenticated using (public.is_shop_admin());
drop policy if exists messages_insert_only on public.messages;
create policy shop_message_customer_insert on public.messages for insert to authenticated with check (owner_uid=auth.uid() and is_admin_reply=false and char_length(coalesce(message_text,'')) between 1 and 2000 and char_length(coalesce(sender_name,'')) between 1 and 120);
create policy shop_message_admin_insert on public.messages for insert to authenticated with check (public.is_shop_admin() and is_admin_reply=true and owner_uid is not null and char_length(coalesce(message_text,'')) between 1 and 2000);
create policy shop_message_select on public.messages for select to authenticated using (owner_uid=auth.uid() or public.is_shop_admin());
create policy shop_settings_admin on public.admin_settings for all to authenticated using (public.is_shop_admin()) with check (public.is_shop_admin());
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('shop-service-uploads','shop-service-uploads',false,26214400,array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime']) on conflict (id) do nothing;
do $$ begin
 if exists(select 1 from storage.buckets where id='shop-service-uploads' and (public is distinct from false or file_size_limit is distinct from 26214400::bigint or allowed_mime_types is distinct from array['image/jpeg','image/png','image/webp','video/mp4','video/quicktime'])) then raise exception 'Existing shop-service-uploads bucket has different or unsafe settings'; end if;
end $$;
create policy shop_upload_own_insert on storage.objects for insert to authenticated with check (bucket_id='shop-service-uploads' and (storage.foldername(name))[1]=auth.uid()::text);
create policy shop_upload_own_read on storage.objects for select to authenticated using (bucket_id='shop-service-uploads' and ((storage.foldername(name))[1]=auth.uid()::text or public.is_shop_admin()));
create policy shop_upload_own_delete on storage.objects for delete to authenticated using (bucket_id='shop-service-uploads' and (storage.foldername(name))[1]=auth.uid()::text);
-- Public clients need only these safe storefront columns. Review impact on other apps.
-- The owner must audit any existing PUBLIC/role/column grants that can override this.
revoke select on public.products from public, anon, authenticated;
grant select (id,name,category,price_usd,description,image_url,payhip_url,status,is_bundle) on public.products to anon,authenticated;
grant select on public.amazon_products to anon,authenticated;
grant insert,update,delete on public.products,public.amazon_products to authenticated;
grant insert,select on public.orders,public.messages to authenticated;
grant select,insert,update,delete on public.admin_settings to authenticated;
do $$ declare t text; seq text; begin
 foreach t in array array['products','orders','messages','amazon_products','admin_settings'] loop
  seq:=pg_get_serial_sequence('public.'||t,'id');
  if seq is not null then execute format('grant usage, select on sequence %s to authenticated',seq::regclass); end if;
 end loop;
end $$;
commit;
-- After creating your admin in Supabase Auth, run separately:
-- insert into shop_private.admins(user_id) values ('YOUR_ADMIN_AUTH_USER_UUID') on conflict do nothing;

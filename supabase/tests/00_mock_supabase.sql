-- Minimal stand-in for Supabase (auth schema, roles) so the migration can be
-- tested on a plain Postgres. Not for production.
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema auth;
create table auth.users (id uuid primary key, email text, raw_user_meta_data jsonb default '{}',
                         encrypted_password text, updated_at timestamptz,
                         instance_id uuid, aud varchar, role varchar, email_confirmed_at timestamptz,
                         raw_app_meta_data jsonb, created_at timestamptz, confirmation_token varchar,
                         recovery_token varchar, email_change varchar, email_change_token_new varchar);
create table auth.identities (id uuid primary key default gen_random_uuid(), user_id uuid not null, provider_id text not null,
                              provider text not null, identity_data jsonb not null, created_at timestamptz, updated_at timestamptz,
                              email text generated always as (lower(identity_data->>'email')) stored);
-- وەک Supabase: pgcrypto لە schema ی extensions
create schema if not exists extensions;
create extension if not exists pgcrypto schema extensions;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('test.jwt', true), ''), '{}')::jsonb $$;
create table auth.mfa_factors (id uuid primary key default gen_random_uuid(), user_id uuid not null,
                               factor_type text not null default 'totp', status text not null default 'verified');
grant usage on schema auth, public to anon, authenticated;
grant execute on function auth.jwt() to anon, authenticated;
grant all on auth.mfa_factors to authenticated; -- تەنها بۆ تاقیکردنەوە
grant execute on function auth.uid() to anon, authenticated;
create schema storage;
create table storage.buckets (id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects (id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid default auth.uid(), metadata jsonb,
                              created_at timestamptz default now());
create function storage.foldername(name text) returns text[] language sql immutable as $$
  select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant all on storage.objects to authenticated;
grant execute on function storage.foldername(text) to authenticated;
create function storage.filename(name text) returns text language sql immutable as $$
  select (string_to_array(name, '/'))[array_length(string_to_array(name, '/'), 1)] $$;
grant execute on function storage.filename(text) to authenticated;

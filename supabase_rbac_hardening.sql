
-- Supabase RBAC hardening for employee_profiles
-- Run in Supabase SQL Editor after employee_profiles table and basic RLS policies already exist.

-- 1) Helper: check whether the current authenticated user is Admin.
-- SECURITY DEFINER avoids RLS recursion when the function reads employee_profiles.
create or replace function public.is_current_user_admin()
returns boolean
language sql
security definer
stable
set search_path = public
as $$
  select exists (
    select 1
    from public.employee_profiles
    where id = auth.uid()
      and role = 'Admin'
  );
$$;

-- 2) Admin can view all employee profiles.
drop policy if exists "Admins can view all profiles" on public.employee_profiles;
create policy "Admins can view all profiles"
on public.employee_profiles
for select
to authenticated
using (public.is_current_user_admin());

-- 3) Admin can update all employee profiles, including role changes.
drop policy if exists "Admins can update all profiles" on public.employee_profiles;
create policy "Admins can update all profiles"
on public.employee_profiles
for update
to authenticated
using (public.is_current_user_admin())
with check (public.is_current_user_admin());

-- 4) Prevent regular users from promoting themselves by direct API calls.
-- SQL Editor / backend service calls are allowed because auth.uid() is null there.
create or replace function public.prevent_role_escalation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Allow manual admin/database operations from SQL Editor or service role.
  if auth.uid() is null then
    return new;
  end if;

  -- On initial profile creation from the browser, force default role to Viewer
  -- unless the current user is already Admin.
  if tg_op = 'INSERT' then
    if coalesce(new.role, 'Viewer') <> 'Viewer' and not public.is_current_user_admin() then
      new.role := 'Viewer';
    end if;
    return new;
  end if;

  -- On update, only Admin can change role.
  if tg_op = 'UPDATE' then
    if new.role is distinct from old.role and not public.is_current_user_admin() then
      raise exception 'Only Admin can change employee role';
    end if;
    return new;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_prevent_role_escalation on public.employee_profiles;
create trigger trg_prevent_role_escalation
before insert or update on public.employee_profiles
for each row
execute function public.prevent_role_escalation();

-- 5) Optional: if you already have your own confirmed account, make yourself Admin manually.
-- Replace the email below and run ONLY this line after the trigger is created.
-- update public.employee_profiles set role = 'Admin' where email = 'your-email@company.com';

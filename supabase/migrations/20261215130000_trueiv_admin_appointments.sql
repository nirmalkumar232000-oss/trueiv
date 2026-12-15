-- TRUE IV administrator role bootstrap and appointment access.
-- First create/invite the admin in Supabase Authentication > Users.
-- Replace the email below with the exact Auth email, then run this script.

begin;

drop policy if exists appointment_requests_admin_read on public.appointment_requests;
create policy appointment_requests_admin_read
on public.appointment_requests for select to authenticated
using (public.trueiv_current_staff_role() = 'administrator');

drop policy if exists appointments_admin_all on public.appointments;
create policy appointments_admin_all
on public.appointments for all to authenticated
using (public.trueiv_current_staff_role() = 'administrator')
with check (public.trueiv_current_staff_role() = 'administrator');

-- Appointment requests currently permit staff status changes only.
-- Admins may update the request status; other personal/contact fields remain protected.
drop policy if exists appointment_requests_admin_status_update on public.appointment_requests;
create policy appointment_requests_admin_status_update
on public.appointment_requests for update to authenticated
using (public.trueiv_current_staff_role() = 'administrator')
with check (public.trueiv_current_staff_role() = 'administrator');

do $$
declare
  admin_email text := lower('admin@yourdomain.com');
  admin_user_id uuid;
begin
  select id into admin_user_id
  from auth.users
  where lower(email) = admin_email
  limit 1;

  if admin_user_id is null then
    raise exception 'No Auth user found for %. Create the user in Supabase Auth first.', admin_email;
  end if;

  insert into public.staff_profiles(user_id, full_name, role, is_active)
  values (admin_user_id, 'TRUE IV Administrator', 'administrator', true)
  on conflict (user_id) do update
    set role = 'administrator', is_active = true, updated_at = now();
end $$;

notify pgrst, 'reload schema';
commit;

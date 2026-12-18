-- Prevent the staff provisioning endpoint from silently converting an
-- existing student or changing an already privileged staff member's role.
-- Staff role changes for non-applicant accounts require a separate approved
-- administrative process, not this onboarding endpoint.

create or replace function public.provision_staff_role(
  p_actor_id uuid,
  p_user_id uuid,
  p_role public.app_role
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $provision$
declare
  target_email text;
  target_metadata jsonb;
  existing_role public.app_role;
begin
  if p_actor_id is null or p_user_id is null or p_actor_id = p_user_id then
    raise exception 'A distinct authenticated administrator and target user are required';
  end if;

  if p_role is null or p_role not in ('lecturer','admissions_officer','registrar','bursar','ict_admin') then
    raise exception 'Role is not allowed through this provisioning function';
  end if;

  if not exists (
    select 1 from public.profiles
    where id = p_actor_id and role = 'super_admin' and is_active = true
  ) then
    raise exception 'The provisioning actor is not an active Super Administrator';
  end if;

  select email, raw_user_meta_data
  into target_email, target_metadata
  from auth.users
  where id = p_user_id and email_confirmed_at is not null;
  if not found then
    raise exception 'The target Auth user does not exist or has not confirmed their email';
  end if;

  select role into existing_role
  from public.profiles
  where id = p_user_id;

  if found and not exists (
    select 1 from public.profiles where id = p_user_id and is_active = true
  ) then
    raise exception 'This account is inactive. Account reactivation requires the separately approved ICT process.';
  end if;

  if found and existing_role not in ('applicant', p_role) then
    raise exception 'This account already has a different institutional role. Use the separately approved role-change process; student and privileged accounts cannot be overwritten here.';
  end if;

  -- Set the transaction-local JWT subject so the profile privilege trigger can
  -- verify that this update is being performed on behalf of the Super Admin.
  perform set_config('request.jwt.claim.sub', p_actor_id::text, true);

  insert into public.profiles(id, email, full_name, role, is_active)
  values (
    p_user_id,
    target_email,
    coalesce(target_metadata->>'full_name',''),
    p_role,
    true
  )
  on conflict (id) do update
    set email = excluded.email,
        full_name = excluded.full_name,
        role = excluded.role,
        is_active = true,
        updated_at = now();

  insert into public.audit_logs(actor_id, action, table_name, record_id, metadata)
  values (
    p_actor_id,
    'PROVISION_STAFF_ROLE',
    'profiles',
    p_user_id::text,
    jsonb_build_object('assigned_role', p_role)
  );

  return jsonb_build_object('success', true, 'user_id', p_user_id, 'role', p_role);
end
$provision$;

revoke all on function public.provision_staff_role(uuid,uuid,public.app_role) from public, anon, authenticated;
grant execute on function public.provision_staff_role(uuid,uuid,public.app_role) to service_role;

comment on function public.provision_staff_role(uuid,uuid,public.app_role) is
'Atomic staff onboarding. Only confirmed Auth users with no profile or an applicant profile can be assigned an allowed staff role. Existing students and different staff roles cannot be overwritten. Service-role only through the authenticated Edge Function.';

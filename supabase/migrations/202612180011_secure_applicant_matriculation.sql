-- Igbajo Polytechnic: secure admission-to-student matriculation.
-- Apply after migrations 001–010. Called only by the verified Registry Edge Function.

create or replace function public.prevent_self_role_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $role_guard$
declare
  actor_role public.app_role;
begin
  actor_role := public.current_app_role();

  if new.role is distinct from old.role then
    if actor_role in ('ict_admin','super_admin') then
      null;
    elsif actor_role = 'registrar' and old.role = 'applicant' and new.role = 'student' then
      null;
    else
      raise exception 'Role changes require authorised ICT administration or Registry matriculation';
    end if;
  end if;

  if new.is_active is distinct from old.is_active
     and coalesce(actor_role::text,'') not in ('ict_admin','super_admin') then
    raise exception 'Account activation changes require authorised ICT administration';
  end if;
  return new;
end
$role_guard$;

create or replace function public.matriculate_applicant(
  p_actor_id uuid,
  p_applicant_id uuid,
  p_application_id uuid,
  p_matric_number text,
  p_entry_session text,
  p_current_level text
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $matriculate$
declare
  actor_role public.app_role;
  target_email text;
  target_name text;
  target_programme uuid;
  created_student public.student_records%rowtype;
begin
  if p_actor_id is null or p_applicant_id is null or p_application_id is null
     or p_actor_id = p_applicant_id then
    raise exception 'A distinct Registry actor, applicant and offered application are required';
  end if;

  select role into actor_role from public.profiles
  where id = p_actor_id and is_active = true;
  if coalesce(actor_role::text,'') not in ('registrar','super_admin') then
    raise exception 'Only an active Registrar or Super Administrator can matriculate applicants';
  end if;

  if coalesce(trim(p_matric_number),'') = '' or coalesce(trim(p_entry_session),'') = ''
     or coalesce(trim(p_current_level),'') = '' then
    raise exception 'Matriculation number, entry session and current level are required';
  end if;

  select email, raw_user_meta_data->>'full_name'
  into target_email, target_name
  from auth.users
  where id = p_applicant_id and email_confirmed_at is not null;
  if not found then
    raise exception 'Applicant Auth account does not exist or has not confirmed its email';
  end if;

  select programme_id into target_programme
  from public.applications
  where id = p_application_id
    and applicant_id = p_applicant_id
    and status = 'offered';
  if not found or target_programme is null then
    raise exception 'Only an offered application with a confirmed programme can be matriculated';
  end if;

  if not exists (select 1 from public.academic_sessions where name = p_entry_session) then
    raise exception 'Entry session is not present in the institutional academic session register';
  end if;

  if exists (select 1 from public.student_records where user_id = p_applicant_id) then
    raise exception 'This applicant already has a student record';
  end if;

  perform set_config('request.jwt.claim.sub', p_actor_id::text, true);

  update public.profiles
  set role = 'student', email = target_email, full_name = coalesce(target_name, full_name)
  where id = p_applicant_id and role = 'applicant' and is_active = true;
  if not found then
    raise exception 'Applicant profile is not active or is not in applicant status';
  end if;

  insert into public.student_records(
    user_id, matric_number, programme_id, entry_session, current_level, academic_status
  )
  values (
    p_applicant_id, trim(p_matric_number), target_programme,
    trim(p_entry_session), trim(p_current_level), 'active'
  )
  returning * into created_student;

  insert into public.audit_logs(actor_id, action, table_name, record_id, metadata)
  values (
    p_actor_id,
    'MATRICULATE_APPLICANT',
    'student_records',
    created_student.id::text,
    jsonb_build_object(
      'application_id', p_application_id,
      'applicant_id', p_applicant_id,
      'matric_number', created_student.matric_number
    )
  );

  return jsonb_build_object(
    'success', true,
    'student_record_id', created_student.id,
    'matric_number', created_student.matric_number,
    'user_id', created_student.user_id,
    'programme_id', created_student.programme_id
  );
end
$matriculate$;

revoke all on function public.matriculate_applicant(uuid,uuid,uuid,text,text,text) from public, anon, authenticated;
grant execute on function public.matriculate_applicant(uuid,uuid,uuid,text,text,text) to service_role;

comment on function public.matriculate_applicant(uuid,uuid,uuid,text,text,text) is
'Atomic admission-to-student conversion. Requires an offered application, confirmed Auth email, active Registry actor and an existing academic session.';

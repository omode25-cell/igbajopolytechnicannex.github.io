-- Configurable applicant document checklist and a controlled submit action.
-- Requirements are set by Admissions/Registry; no assumptions are hard-coded
-- about the institution's current admission document policy.

create table if not exists public.application_document_requirements (
  id uuid primary key default gen_random_uuid(),
  entry_type text not null check (entry_type in ('ND','HND','returning_applicant')),
  document_type text not null,
  display_label text not null,
  instructions text,
  is_required boolean not null default true,
  is_active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(entry_type, document_type),
  check (length(trim(document_type)) > 0),
  check (length(trim(display_label)) > 0)
);

alter table public.application_document_requirements enable row level security;
create policy "applicants read active application document requirements"
on public.application_document_requirements for select to authenticated
using (
  is_active = true
  or public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[])
);
create policy "Admissions manages application document requirements"
on public.application_document_requirements for all to authenticated
using (public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]));

create or replace function public.submit_application(p_application_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $submit$
declare
  actor_id uuid := auth.uid();
  target public.applications%rowtype;
  required_count integer;
  missing_documents text[];
begin
  if actor_id is null then
    raise exception 'Sign in before submitting an application';
  end if;

  if not exists (
    select 1 from public.profiles
    where id = actor_id and role = 'applicant' and is_active = true
  ) then
    raise exception 'Only an active applicant account can submit an application';
  end if;

  if not exists (
    select 1 from auth.users
    where id = actor_id and email_confirmed_at is not null
  ) then
    raise exception 'Confirm your email address before submitting an application';
  end if;

  select * into target
  from public.applications
  where id = p_application_id and applicant_id = actor_id
  for update;

  if not found then
    raise exception 'Application was not found for this applicant';
  end if;
  if target.status not in ('draft','awaiting_documents') then
    raise exception 'Only a draft or an application returned for documents can be submitted';
  end if;
  if target.programme_id is null or coalesce(trim(target.intake),'') = '' then
    raise exception 'Select a programme and enter the intended intake before submission';
  end if;
  if target.status = 'draft' and not exists (
    select 1 from public.programmes
    where id = target.programme_id and is_accepting_applications = true
      and (target.entry_type = 'returning_applicant' or award_level = target.entry_type)
  ) then
    raise exception 'The selected programme is not currently accepting new applications';
  end if;
  if not exists (
    select 1 from public.applicant_details d
    where d.applicant_id = actor_id
      and d.date_of_birth is not null
      and d.date_of_birth <= current_date
      and coalesce(trim(d.address),'') <> ''
      and coalesce(trim(d.state_of_origin),'') <> ''
      and coalesce(trim(d.lga),'') <> ''
  ) then
    raise exception 'Complete your date of birth, address, state of origin and local government details first';
  end if;

  select count(*) into required_count
  from public.application_document_requirements
  where entry_type = target.entry_type and is_active = true and is_required = true;

  if required_count = 0 then
    raise exception 'Admissions has not configured required documents for this application route yet';
  end if;

  select array_agg(r.display_label order by r.sort_order, r.display_label)
  into missing_documents
  from public.application_document_requirements r
  where r.entry_type = target.entry_type
    and r.is_active = true
    and r.is_required = true
    and not exists (
      select 1 from public.document_records d
      where d.application_id = target.id
        and d.owner_id = actor_id
        and d.document_type = r.document_type
        and d.review_status <> 'rejected'
    );

  if coalesce(array_length(missing_documents, 1), 0) > 0 then
    raise exception 'Upload the required documents before submission: %', array_to_string(missing_documents, ', ');
  end if;

  perform set_config('igbajo.application_submission', 'on', true);

  update public.applications
  set status = 'submitted', submitted_at = now(), updated_at = now()
  where id = target.id;

  return jsonb_build_object(
    'success', true,
    'application_id', target.id,
    'status', 'submitted',
    'submitted_at', now()
  );
end
$submit$;

revoke all on function public.submit_application(uuid) from public, anon;
grant execute on function public.submit_application(uuid) to authenticated;

comment on function public.submit_application(uuid) is
'Applicant-owned application submission or resubmission. Requires active applicant role, accepting programme, complete applicant details and every active required document configured for the entry route.';

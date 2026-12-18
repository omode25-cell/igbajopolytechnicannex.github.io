-- Igbajo Polytechnic secure backend foundation
-- Apply in a new Supabase project after institutional approval.
create extension if not exists pgcrypto;

do $$ begin
  create type public.app_role as enum ('applicant','student','lecturer','admissions_officer','registrar','bursar','ict_admin','super_admin');
exception when duplicate_object then null; end $$;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text,
  phone text,
  role public.app_role not null default 'applicant',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.programmes (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  title text not null,
  award_level text not null check (award_level in ('ND','HND','Other')),
  department text,
  nbte_status text not null default 'unverified' check (nbte_status in ('active','expired','approval_to_commence','unverified')),
  status_checked_at timestamptz,
  is_accepting_applications boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.applications (
  id uuid primary key default gen_random_uuid(),
  applicant_id uuid not null references public.profiles(id),
  application_number text unique,
  entry_type text not null check (entry_type in ('ND','HND','returning_applicant')),
  programme_id uuid references public.programmes(id),
  intake text,
  status text not null default 'draft' check (status in ('draft','submitted','under_review','awaiting_documents','offered','rejected','withdrawn')),
  submitted_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.applicant_details (
  applicant_id uuid primary key references public.profiles(id) on delete cascade,
  date_of_birth date,
  address text,
  state_of_origin text,
  lga text,
  next_of_kin_name text,
  next_of_kin_phone text,
  updated_at timestamptz not null default now()
);

create table if not exists public.student_records (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references public.profiles(id),
  matric_number text unique not null,
  programme_id uuid references public.programmes(id),
  entry_session text,
  current_level text,
  academic_status text not null default 'active' check (academic_status in ('active','deferred','suspended','withdrawn','graduated')),
  created_at timestamptz not null default now()
);

create table if not exists public.academic_sessions (
  id uuid primary key default gen_random_uuid(),
  name text unique not null,
  starts_on date,
  ends_on date,
  is_current boolean not null default false
);

create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  title text not null,
  programme_id uuid references public.programmes(id),
  level text,
  semester text,
  credit_units integer not null default 0 check (credit_units >= 0),
  is_active boolean not null default true
);

create table if not exists public.course_enrollments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.student_records(id),
  course_id uuid not null references public.courses(id),
  session_id uuid not null references public.academic_sessions(id),
  status text not null default 'registered' check (status in ('registered','dropped','completed')),
  registered_at timestamptz not null default now(),
  unique(student_id, course_id, session_id)
);

create table if not exists public.results (
  id uuid primary key default gen_random_uuid(),
  enrollment_id uuid not null unique references public.course_enrollments(id),
  score numeric(5,2) check (score between 0 and 100),
  grade text,
  remarks text,
  approved_by uuid references public.profiles(id),
  approved_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.document_records (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id),
  application_id uuid references public.applications(id),
  student_record_id uuid references public.student_records(id),
  document_type text not null,
  storage_path text not null unique,
  original_filename text not null,
  mime_type text,
  file_size_bytes bigint check (file_size_bytes > 0),
  review_status text not null default 'pending' check (review_status in ('pending','accepted','rejected')),
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.verification_requests (
  id uuid primary key default gen_random_uuid(),
  student_record_id uuid not null references public.student_records(id),
  request_type text not null check (request_type in ('transcript','certificate','enrolment_confirmation','external_verification')),
  destination_body text,
  reference_number text unique,
  status text not null default 'received' check (status in ('received','under_review','awaiting_authorisation','submitted_externally','completed','rejected')),
  external_reference text,
  outcome_note text,
  requested_by uuid not null references public.profiles(id),
  handled_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id),
  action text not null,
  table_name text not null,
  record_id text,
  occurred_at timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb
);

create or replace function public.current_app_role()
returns public.app_role
language sql stable security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid() and is_active = true
$$;

create or replace function public.has_any_role(allowed public.app_role[])
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce(public.current_app_role() = any(allowed), false)
$$;

create or replace function public.set_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

create or replace function public.write_audit_log()
returns trigger language plpgsql security definer
set search_path = public
as $audit$
declare rid text;
begin
  rid := coalesce(to_jsonb(new)->>'id', to_jsonb(old)->>'id');
  insert into public.audit_logs(actor_id, action, table_name, record_id)
  values (auth.uid(), tg_op, tg_table_name, rid);
  if tg_op = 'DELETE' then return old; else return new; end if;
end $audit$;

-- Profiles: users can read/update their own non-role fields; role changes are admin-only.
alter table public.profiles enable row level security;
create policy "profile read self or authorised staff" on public.profiles for select to authenticated
using (id = auth.uid() or public.has_any_role(array['admissions_officer','registrar','ict_admin','super_admin']::public.app_role[]));
create policy "profile update self" on public.profiles for update to authenticated
using (id = auth.uid()) with check (id = auth.uid());
create policy "profile admin manage" on public.profiles for all to authenticated
using (public.has_any_role(array['ict_admin','super_admin']::public.app_role[]))
with check (public.has_any_role(array['ict_admin','super_admin']::public.app_role[]));

alter table public.programmes enable row level security;
create policy "programmes public read" on public.programmes for select to anon, authenticated using (true);
create policy "programmes admin manage" on public.programmes for all to authenticated
using (public.has_any_role(array['registrar','ict_admin','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','ict_admin','super_admin']::public.app_role[]));

alter table public.applications enable row level security;
create policy "applicant reads own applications" on public.applications for select to authenticated
using (applicant_id = auth.uid() or public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]));
create policy "applicant creates own draft" on public.applications for insert to authenticated
with check (applicant_id = auth.uid() and status = 'draft');
create policy "applicant edits own draft" on public.applications for update to authenticated
using (applicant_id = auth.uid() and status = 'draft')
with check (applicant_id = auth.uid() and status = 'draft');
create policy "admissions staff manage applications" on public.applications for all to authenticated
using (public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]));

alter table public.applicant_details enable row level security;
create policy "applicant details self or admissions" on public.applicant_details for all to authenticated
using (applicant_id = auth.uid() or public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]))
with check (applicant_id = auth.uid() or public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]));

alter table public.student_records enable row level security;
create policy "student reads own record" on public.student_records for select to authenticated
using (user_id = auth.uid() or public.has_any_role(array['registrar','lecturer','bursar','super_admin']::public.app_role[]));
create policy "registrar manages student records" on public.student_records for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.academic_sessions enable row level security;
create policy "authenticated reads sessions" on public.academic_sessions for select to authenticated using (true);
create policy "registrar manages sessions" on public.academic_sessions for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.courses enable row level security;
create policy "authenticated reads active courses" on public.courses for select to authenticated using (is_active = true or public.has_any_role(array['registrar','lecturer','super_admin']::public.app_role[]));
create policy "registrar manages courses" on public.courses for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.course_enrollments enable row level security;
create policy "students read own enrollments" on public.course_enrollments for select to authenticated
using (exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
 or public.has_any_role(array['registrar','lecturer','super_admin']::public.app_role[]));
create policy "registrar manages enrollments" on public.course_enrollments for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.results enable row level security;
create policy "students read own approved results" on public.results for select to authenticated
using ((approved_at is not null and exists (
  select 1 from public.course_enrollments e join public.student_records s on s.id=e.student_id
  where e.id=enrollment_id and s.user_id=auth.uid()
)) or public.has_any_role(array['registrar','lecturer','super_admin']::public.app_role[]));
create policy "academic staff manage results" on public.results for all to authenticated
using (public.has_any_role(array['lecturer','registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['lecturer','registrar','super_admin']::public.app_role[]));

alter table public.document_records enable row level security;
create policy "owner or admissions can read documents" on public.document_records for select to authenticated
using (owner_id = auth.uid() or public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]));
create policy "owner adds own document metadata" on public.document_records for insert to authenticated
with check (owner_id = auth.uid());
create policy "authorised staff reviews documents" on public.document_records for update to authenticated
using (public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['admissions_officer','registrar','super_admin']::public.app_role[]));

alter table public.verification_requests enable row level security;
create policy "student sees own verification requests" on public.verification_requests for select to authenticated
using (requested_by = auth.uid() or public.has_any_role(array['registrar','super_admin']::public.app_role[]));
create policy "student requests own verification" on public.verification_requests for insert to authenticated
with check (requested_by = auth.uid() and status = 'received');
create policy "registrar manages verification" on public.verification_requests for update to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.audit_logs enable row level security;
create policy "auditors read logs" on public.audit_logs for select to authenticated
using (public.has_any_role(array['ict_admin','super_admin']::public.app_role[]));
-- No client insert/update/delete policies for audit_logs.

-- Private bucket: objects are never public. Upload/download permissions are scoped by owner folder.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('student-private-documents','student-private-documents',false,10485760,
  array['application/pdf','image/jpeg','image/png'])
on conflict (id) do nothing;

create policy "users upload into own private folder" on storage.objects for insert to authenticated
with check (bucket_id = 'student-private-documents' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "users read own private folder or authorised staff" on storage.objects for select to authenticated
using (bucket_id = 'student-private-documents' and (
  (storage.foldername(name))[1] = auth.uid()::text or
  public.has_any_role(array['admissions_officer','registrar','ict_admin','super_admin']::public.app_role[])
));
create policy "users delete own private pending files" on storage.objects for delete to authenticated
using (bucket_id = 'student-private-documents' and (storage.foldername(name))[1] = auth.uid()::text);

-- Audit sensitive record changes.
drop trigger if exists audit_applications on public.applications;
create trigger audit_applications after insert or update or delete on public.applications
for each row execute function public.write_audit_log();
drop trigger if exists audit_student_records on public.student_records;
create trigger audit_student_records after insert or update or delete on public.student_records
for each row execute function public.write_audit_log();
drop trigger if exists audit_results on public.results;
create trigger audit_results after insert or update or delete on public.results
for each row execute function public.write_audit_log();
drop trigger if exists audit_verification_requests on public.verification_requests;
create trigger audit_verification_requests after insert or update or delete on public.verification_requests
for each row execute function public.write_audit_log();

drop trigger if exists profiles_updated_at on public.profiles;
create trigger profiles_updated_at before update on public.profiles for each row execute function public.set_updated_at();
drop trigger if exists applications_updated_at on public.applications;
create trigger applications_updated_at before update on public.applications for each row execute function public.set_updated_at();
drop trigger if exists verification_updated_at on public.verification_requests;
create trigger verification_updated_at before update on public.verification_requests for each row execute function public.set_updated_at();

-- Role assignment is deliberately not exposed to end users. Provision roles through
-- a trusted administrator process/service-role operation after identity verification.


-- Prevent privilege escalation through self-service profile updates.
create or replace function public.prevent_self_role_change()
returns trigger language plpgsql security definer
set search_path = public
as $$
begin
  if new.role is distinct from old.role
     and not public.has_any_role(array['ict_admin','super_admin']::public.app_role[]) then
    raise exception 'Role changes require an authorised administrator';
  end if;
  if new.is_active is distinct from old.is_active
     and not public.has_any_role(array['ict_admin','super_admin']::public.app_role[]) then
    raise exception 'Account activation changes require an authorised administrator';
  end if;
  return new;
end $$;

drop trigger if exists protect_profile_privileges on public.profiles;
create trigger protect_profile_privileges before update on public.profiles
for each row execute function public.prevent_self_role_change();

-- Create a least-privilege applicant profile automatically after Auth signup.
create or replace function public.handle_new_auth_user()
returns trigger language plpgsql security definer
set search_path = public
as $$
begin
  insert into public.profiles(id, email, full_name, role)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'full_name',''), 'applicant')
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_auth_user();

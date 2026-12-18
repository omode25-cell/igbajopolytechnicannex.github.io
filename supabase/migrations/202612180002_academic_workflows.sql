-- Igbajo Polytechnic: academic operations and scoped access hardening
-- Apply only after the initial institutional schema migration.
-- Review with the institution's ICT/Registry teams before any real data is loaded.

create table if not exists public.lecturer_course_assignments (
  id uuid primary key default gen_random_uuid(),
  lecturer_id uuid not null references public.profiles(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  assigned_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  unique (lecturer_id, course_id, session_id)
);

create table if not exists public.course_registration_windows (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  programme_id uuid references public.programmes(id),
  level text,
  semester text,
  opens_at timestamptz not null,
  closes_at timestamptz not null,
  is_open boolean not null default false,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  check (closes_at > opens_at)
);

create table if not exists public.timetable_entries (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  venue text,
  delivery_mode text not null default 'in_person' check (delivery_mode in ('in_person','online','hybrid')),
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);

create table if not exists public.academic_notices (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  body text not null,
  audience text not null default 'all' check (audience in ('all','applicants','students','lecturers','staff')),
  published_at timestamptz,
  expires_at timestamptz,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.course_assignments (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  title text not null,
  instructions text not null default '',
  due_at timestamptz,
  max_score numeric(6,2) not null default 100 check (max_score > 0),
  published boolean not null default false,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.assignment_submissions (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.course_assignments(id) on delete cascade,
  student_id uuid not null references public.student_records(id) on delete cascade,
  response_text text,
  storage_path text,
  submitted_at timestamptz not null default now(),
  score numeric(6,2),
  feedback text,
  graded_by uuid references public.profiles(id),
  graded_at timestamptz,
  unique (assignment_id, student_id),
  check (score is null or score >= 0)
);

alter table public.results
  add column if not exists workflow_status text not null default 'draft'
    check (workflow_status in ('draft','submitted','approved','returned')),
  add column if not exists submitted_by uuid references public.profiles(id),
  add column if not exists returned_note text;

create unique index if not exists one_current_academic_session
  on public.academic_sessions (is_current) where is_current = true;

create index if not exists idx_course_assignments_course_session
  on public.course_assignments(course_id, session_id, published);
create index if not exists idx_timetable_session_start
  on public.timetable_entries(session_id, starts_at);
create index if not exists idx_notices_published
  on public.academic_notices(published_at, expires_at);

create or replace function public.is_assigned_lecturer(target_course uuid, target_session uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1 from public.lecturer_course_assignments lca
    where lca.lecturer_id = auth.uid()
      and lca.course_id = target_course
      and lca.session_id = target_session
  )
$$;

create or replace function public.is_enrolled_student(target_course uuid, target_session uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.course_enrollments e
    join public.student_records s on s.id = e.student_id
    where s.user_id = auth.uid()
      and e.course_id = target_course
      and e.session_id = target_session
      and e.status = 'registered'
  )
$$;

-- Tighten overly broad initial lecturer policies. Lecturers only see/manage courses
-- assigned to them, and only work with their own assigned course results.
drop policy if exists "students read own enrollments" on public.course_enrollments;
create policy "students and assigned lecturers read enrolments" on public.course_enrollments
for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
  or public.is_assigned_lecturer(course_id, session_id)
);

drop policy if exists "registrar manages enrollments" on public.course_enrollments;
create policy "student registers own courses in open window" on public.course_enrollments
for insert to authenticated
with check (
  exists (
    select 1 from public.student_records s
    join public.courses c on c.id = course_id
    where s.id = student_id and s.user_id = auth.uid()
      and s.academic_status = 'active'
      and c.is_active = true
      and (c.programme_id is null or c.programme_id = s.programme_id)
      and (c.level is null or c.level = s.current_level)
  )
  and exists (
    select 1 from public.course_registration_windows w
    where w.session_id = course_enrollments.session_id
      and w.is_open = true
      and now() between w.opens_at and w.closes_at
  )
);
create policy "registrar manages enrolments" on public.course_enrollments
for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

drop policy if exists "academic staff manage results" on public.results;
create policy "lecturer drafts and submits assigned course results" on public.results
for all to authenticated
using (
  public.has_any_role(array['registrar','super_admin']::public.app_role[])
  or exists (
    select 1 from public.course_enrollments e
    where e.id = enrollment_id
      and public.is_assigned_lecturer(e.course_id, e.session_id)
  )
)
with check (
  public.has_any_role(array['registrar','super_admin']::public.app_role[])
  or (
    workflow_status in ('draft','submitted')
    and exists (
      select 1 from public.course_enrollments e
      where e.id = enrollment_id
        and public.is_assigned_lecturer(e.course_id, e.session_id)
    )
  )
);

drop policy if exists "students read own approved results" on public.results;
create policy "students read approved own results" on public.results
for select to authenticated
using (
  workflow_status = 'approved'
  and exists (
    select 1 from public.course_enrollments e
    join public.student_records s on s.id = e.student_id
    where e.id = enrollment_id and s.user_id = auth.uid()
  )
);

alter table public.lecturer_course_assignments enable row level security;
create policy "lecturers read own course assignments" on public.lecturer_course_assignments
for select to authenticated
using (lecturer_id = auth.uid() or public.has_any_role(array['registrar','ict_admin','super_admin']::public.app_role[]));
create policy "registrar assigns lecturers" on public.lecturer_course_assignments
for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.course_registration_windows enable row level security;
create policy "signed in users read registration windows" on public.course_registration_windows
for select to authenticated using (true);
create policy "registrar manages registration windows" on public.course_registration_windows
for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.timetable_entries enable row level security;
create policy "students see timetable for enrolled courses" on public.timetable_entries
for select to authenticated
using (
  public.is_enrolled_student(course_id, session_id)
  or public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "registrar manages timetable" on public.timetable_entries
for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.academic_notices enable row level security;
create policy "users read currently published notices" on public.academic_notices
for select to anon, authenticated
using (
  published_at is not null and published_at <= now()
  and (expires_at is null or expires_at > now())
);
create policy "registrar publishes notices" on public.academic_notices
for all to authenticated
using (public.has_any_role(array['registrar','ict_admin','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','ict_admin','super_admin']::public.app_role[]));

alter table public.course_assignments enable row level security;
create policy "enrolled students and assigned lecturers read assignments" on public.course_assignments
for select to authenticated
using (
  (published = true and public.is_enrolled_student(course_id, session_id))
  or public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "assigned lecturers manage assignments" on public.course_assignments
for all to authenticated
using (public.is_assigned_lecturer(course_id, session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.is_assigned_lecturer(course_id, session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.assignment_submissions enable row level security;
create policy "students read own submissions and lecturers read assigned submissions" on public.assignment_submissions
for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  or exists(
    select 1 from public.course_assignments a
    where a.id = assignment_id and public.is_assigned_lecturer(a.course_id, a.session_id)
  )
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "students submit to enrolled published assignments" on public.assignment_submissions
for insert to authenticated
with check (
  exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  and exists(
    select 1 from public.course_assignments a
    where a.id = assignment_id and a.published = true
      and (a.due_at is null or now() <= a.due_at)
      and public.is_enrolled_student(a.course_id, a.session_id)
  )
);
create policy "assigned lecturers grade submissions" on public.assignment_submissions
for update to authenticated
using (
  exists(
    select 1 from public.course_assignments a
    where a.id = assignment_id and public.is_assigned_lecturer(a.course_id, a.session_id)
  ) or public.has_any_role(array['registrar','super_admin']::public.app_role[])
)
with check (
  exists(
    select 1 from public.course_assignments a
    where a.id = assignment_id and public.is_assigned_lecturer(a.course_id, a.session_id)
  ) or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);

-- Audit academic configuration and assignment/submission changes.
create or replace function public.audit_row_change()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare rid text;
begin
  rid := coalesce(to_jsonb(new)->>'id', to_jsonb(old)->>'id');
  insert into public.audit_logs(actor_id, action, table_name, record_id)
  values (auth.uid(), tg_op, tg_table_name, rid);
  if tg_op = 'DELETE' then return old; else return new; end if;
end $$;

do $$
declare t text;
begin
  foreach t in array array[
    'lecturer_course_assignments','course_registration_windows','timetable_entries',
    'academic_notices','course_assignments','assignment_submissions'
  ] loop
    execute format('drop trigger if exists audit_%I on public.%I', t, t);
    execute format('create trigger audit_%I after insert or update or delete on public.%I for each row execute function public.audit_row_change()', t, t);
  end loop;
end $$;

comment on table public.lecturer_course_assignments is 'Registrar-controlled lecturer-to-course assignments; limits lecturer visibility and grading scope.';
comment on table public.course_registration_windows is 'Registrar-controlled registration windows. Course registration is denied outside an open window.';
comment on table public.assignment_submissions is 'Student submissions and lecturer grading records; private attachments belong in the private storage bucket.';

-- Course learning units: structured lessons and learning resources.
-- Students can read published content only for courses in which they are enrolled.
-- Lecturers can manage content only for courses assigned to them in the relevant session.

create table if not exists public.course_learning_units (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  title text not null check (length(trim(title)) between 3 and 180),
  summary text not null default '' check (length(summary) <= 1200),
  content text not null default '' check (length(content) <= 50000),
  resource_url text,
  resource_label text,
  unit_type text not null default 'lesson'
    check (unit_type in ('lesson','reading','video','external_resource')),
  sort_order integer not null default 0 check (sort_order >= 0),
  is_published boolean not null default false,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (resource_url is null or resource_url ~ '^https?://'),
  check (resource_label is null or length(resource_label) <= 180)
);

create index if not exists idx_learning_units_course_order
  on public.course_learning_units(course_id, session_id, sort_order, created_at);

alter table public.course_learning_units enable row level security;

create policy "enrolled students read published learning units"
on public.course_learning_units for select to authenticated
using (
  is_published = true
  and public.is_enrolled_student(course_id, session_id)
);

create policy "assigned lecturers and registry read learning units"
on public.course_learning_units for select to authenticated
using (
  public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);

create policy "assigned lecturers create learning units"
on public.course_learning_units for insert to authenticated
with check (
  created_by = auth.uid()
  and (
    public.is_assigned_lecturer(course_id, session_id)
    or public.has_any_role(array['registrar','super_admin']::public.app_role[])
  )
);

create policy "assigned lecturers update learning units"
on public.course_learning_units for update to authenticated
using (
  public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
)
with check (
  public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);

create policy "assigned lecturers delete learning units"
on public.course_learning_units for delete to authenticated
using (
  public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);

drop trigger if exists course_learning_units_updated_at on public.course_learning_units;
create trigger course_learning_units_updated_at
before update on public.course_learning_units
for each row execute function public.set_updated_at();

drop trigger if exists course_learning_units_audit on public.course_learning_units;
create trigger course_learning_units_audit
after insert or update or delete on public.course_learning_units
for each row execute function public.audit_row_change();

comment on table public.course_learning_units is
'Teaching content published by assigned lecturers for a specific course and academic session. Student visibility is limited to enrolled students and published units.';

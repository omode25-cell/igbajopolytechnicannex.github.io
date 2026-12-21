-- Server-verified completion tracking for published course learning units.
-- Students can mark only published lessons in courses where they are currently enrolled.
create table if not exists public.course_learning_progress (
  id uuid primary key default gen_random_uuid(),
  learning_unit_id uuid not null references public.course_learning_units(id) on delete cascade,
  student_id uuid not null references public.student_records(id) on delete cascade,
  completed_at timestamptz not null default now(),
  unique (learning_unit_id, student_id)
);
create index if not exists idx_course_learning_progress_student
  on public.course_learning_progress(student_id, completed_at desc);
alter table public.course_learning_progress enable row level security;
create policy "students and assigned staff read course learning progress"
on public.course_learning_progress for select to authenticated
using (
  public.is_current_user_student_record(student_id)
  or exists (
    select 1 from public.course_learning_units u
    where u.id=learning_unit_id
      and (public.is_assigned_lecturer(u.course_id,u.session_id)
        or public.has_any_role(array['registrar','super_admin']::public.app_role[]))
  )
);
-- Writes are intentionally available only through the validated RPC below.
create or replace function public.set_course_learning_unit_completion(
  p_learning_unit_id uuid, p_completed boolean
) returns boolean
language plpgsql security definer
set search_path=public
set row_security=off
as $fn$
declare v_student uuid; v_course uuid; v_session uuid; v_published boolean;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select s.id into v_student
  from public.student_records s
  join public.profiles p on p.id=s.user_id and p.is_active=true
  where s.user_id=auth.uid() and s.academic_status='active';
  if v_student is null then raise exception 'Active student record required'; end if;
  select course_id,session_id,is_published
    into v_course,v_session,v_published
  from public.course_learning_units where id=p_learning_unit_id;
  if not found or not v_published then raise exception 'Published learning unit not found'; end if;
  if not public.is_enrolled_student(v_course,v_session) then
    raise exception 'Student is not enrolled in this course';
  end if;
  if coalesce(p_completed,false) then
    insert into public.course_learning_progress(learning_unit_id,student_id)
    values(p_learning_unit_id,v_student)
    on conflict(learning_unit_id,student_id) do nothing;
  else
    delete from public.course_learning_progress
    where learning_unit_id=p_learning_unit_id and student_id=v_student;
  end if;
  return coalesce(p_completed,false);
end
$fn$;
revoke all on function public.set_course_learning_unit_completion(uuid,boolean) from public, anon;
grant execute on function public.set_course_learning_unit_completion(uuid,boolean) to authenticated;
drop trigger if exists course_learning_progress_audit on public.course_learning_progress;
create trigger course_learning_progress_audit
after insert or update or delete on public.course_learning_progress
for each row execute function public.audit_row_change();
comment on table public.course_learning_progress is
'Server-verified completion markers for published learning units; a student can update only their own progress in an enrolled course.';

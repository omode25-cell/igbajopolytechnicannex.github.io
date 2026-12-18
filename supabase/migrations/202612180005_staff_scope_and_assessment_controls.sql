-- Igbajo Polytechnic: staff class-list privacy, audience-aware notices and assessment limits.
-- Apply after migrations 001–004.

drop policy if exists "profile read self or authorised staff" on public.profiles;
create policy "profile read self or authorised staff or assigned lecturer"
on public.profiles for select to authenticated
using (
  id = auth.uid()
  or public.has_any_role(array['admissions_officer','registrar','ict_admin','super_admin']::public.app_role[])
  or exists (
    select 1
    from public.student_records s
    join public.course_enrollments e on e.student_id = s.id
    where s.user_id = profiles.id
      and public.is_assigned_lecturer(e.course_id, e.session_id)
  )
);

drop policy if exists "users read currently published notices" on public.academic_notices;
create policy "users read notices for their audience"
on public.academic_notices for select to anon, authenticated
using (
  published_at is not null and published_at <= now()
  and (expires_at is null or expires_at > now())
  and (
    audience = 'all'
    or (auth.uid() is not null and audience = 'applicants' and public.current_app_role() = 'applicant')
    or (auth.uid() is not null and audience = 'students' and public.current_app_role() = 'student')
    or (auth.uid() is not null and audience = 'lecturers' and public.current_app_role() = 'lecturer')
    or (auth.uid() is not null and audience = 'staff' and public.current_app_role() in ('lecturer','admissions_officer','registrar','bursar','ict_admin','super_admin'))
  )
);

create or replace function public.guard_assignment_score()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare max_allowed numeric(6,2);
begin
  select max_score into max_allowed
  from public.course_assignments where id = new.assignment_id;
  if max_allowed is null then
    raise exception 'Assignment not found';
  end if;
  if new.score is not null and (new.score < 0 or new.score > max_allowed) then
    raise exception 'Score must be between zero and the assignment maximum';
  end if;
  if tg_op = 'UPDATE' and new.student_id is distinct from old.student_id then
    raise exception 'A submission cannot be reassigned to another student';
  end if;
  if tg_op = 'UPDATE' and new.assignment_id is distinct from old.assignment_id then
    raise exception 'A submission cannot be moved to another assignment';
  end if;
  return new;
end
$$;

drop trigger if exists enforce_assignment_score on public.assignment_submissions;
create trigger enforce_assignment_score
before insert or update on public.assignment_submissions
for each row execute function public.guard_assignment_score();

comment on function public.guard_assignment_score() is
'Prevents assignment grades from exceeding the configured maximum and prevents reassignment of a submission.';

-- Igbajo Polytechnic: final safeguards for registration and result moderation.
-- Apply after migrations 001 and 002.

drop policy if exists "student registers own courses in open window" on public.course_enrollments;
create policy "student registers eligible courses in open window" on public.course_enrollments
for insert to authenticated
with check (
  exists (
    select 1
    from public.student_records s
    join public.courses c on c.id = course_id
    where s.id = student_id and s.user_id = auth.uid()
      and s.academic_status = 'active'
      and c.is_active = true
      and (c.programme_id is null or c.programme_id = s.programme_id)
      and (c.level is null or c.level = s.current_level)
      and (c.semester is null or exists (
        select 1 from public.course_registration_windows w
        where w.session_id = course_enrollments.session_id
          and w.semester = c.semester
      ))
      and exists (
        select 1 from public.course_registration_windows w
        where w.session_id = course_enrollments.session_id
          and w.is_open = true
          and now() between w.opens_at and w.closes_at
          and (w.programme_id is null or w.programme_id = s.programme_id)
          and (w.level is null or w.level = s.current_level)
          and (w.semester is null or c.semester is null or w.semester = c.semester)
      )
  )
);

create or replace function public.guard_result_moderation()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare actor_role public.app_role;
begin
  actor_role := public.current_app_role();

  if new.score is not null and (new.score < 0 or new.score > 100) then
    raise exception 'Result score must be between 0 and 100';
  end if;

  if tg_op = 'UPDATE' and old.workflow_status = 'approved'
     and coalesce(actor_role::text,'') not in ('registrar','super_admin') then
    raise exception 'Approved results are locked; only Registry can amend them';
  end if;

  if new.workflow_status = 'approved' then
    if coalesce(actor_role::text,'') not in ('registrar','super_admin') then
      raise exception 'Only authorised Registry staff can approve results';
    end if;
    new.approved_by := auth.uid();
    new.approved_at := now();
  elsif new.workflow_status = 'submitted' and (tg_op = 'INSERT' or old.workflow_status is distinct from 'submitted') then
    new.submitted_by := auth.uid();
    new.approved_by := null;
    new.approved_at := null;
  elsif new.workflow_status = 'returned' then
    if coalesce(actor_role::text,'') not in ('registrar','super_admin') then
      raise exception 'Only Registry can return a result for correction';
    end if;
    new.approved_by := null;
    new.approved_at := null;
  end if;

  return new;
end
$$;

drop trigger if exists enforce_result_moderation on public.results;
create trigger enforce_result_moderation
before insert or update on public.results
for each row execute function public.guard_result_moderation();

comment on function public.guard_result_moderation() is
'Enforces Registry-only result approval and prevents lecturers from modifying approved results.';

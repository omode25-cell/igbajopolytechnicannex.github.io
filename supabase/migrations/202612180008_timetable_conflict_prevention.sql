-- Igbajo Polytechnic: timetable conflict prevention and academic operations hardening.
-- Apply after migrations 001–007.

create or replace function public.guard_timetable_conflicts()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.ends_at <= new.starts_at then
    raise exception 'Timetable end must be later than start';
  end if;

  if exists (
    select 1
    from public.timetable_entries t
    where t.session_id = new.session_id
      and t.id is distinct from new.id
      and t.starts_at < new.ends_at
      and t.ends_at > new.starts_at
      and (
        t.course_id = new.course_id
        or (
          new.venue is not null and t.venue is not null
          and lower(trim(t.venue)) = lower(trim(new.venue))
        )
        or exists (
          select 1
          from public.lecturer_course_assignments old_assignment
          join public.lecturer_course_assignments new_assignment
            on new_assignment.lecturer_id = old_assignment.lecturer_id
          where old_assignment.course_id = t.course_id
            and old_assignment.session_id = t.session_id
            and new_assignment.course_id = new.course_id
            and new_assignment.session_id = new.session_id
        )
      )
  ) then
    raise exception 'Timetable conflict: course, venue or assigned lecturer is already scheduled during this period';
  end if;
  return new;
end
$$;

drop trigger if exists prevent_timetable_conflicts on public.timetable_entries;
create trigger prevent_timetable_conflicts
before insert or update on public.timetable_entries
for each row execute function public.guard_timetable_conflicts();

create index if not exists idx_timetable_venue_period
on public.timetable_entries(session_id, venue, starts_at, ends_at);

comment on function public.guard_timetable_conflicts() is
'Prevents overlapping bookings for the same course, physical venue or assigned lecturer within an academic session.';

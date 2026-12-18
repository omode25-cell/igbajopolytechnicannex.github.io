-- Enforce the admissions state machine at the database boundary.
-- Applicant submission is allowed only through submit_application(); staff
-- decisions are restricted to explicit forward transitions.

create or replace function public.guard_application_status_transition()
returns trigger
language plpgsql
security definer
set search_path = public
as $application_guard$
declare
  actor_role text;
  submission_path text;
begin
  if new.applicant_id is distinct from old.applicant_id then
    raise exception 'Application ownership cannot be changed';
  end if;

  if new.status is distinct from old.status then
    actor_role := coalesce(public.current_app_role()::text, '');
    submission_path := coalesce(current_setting('igbajo.application_submission', true), '');

    if actor_role = 'applicant' then
      if submission_path <> 'on'
         or old.status not in ('draft','awaiting_documents')
         or new.status <> 'submitted' then
        raise exception 'Applicants can submit or resubmit only through the validated application submission workflow';
      end if;
    elsif actor_role in ('admissions_officer','registrar','super_admin') then
      if not (
        (old.status = 'submitted' and new.status in ('under_review','awaiting_documents','offered','rejected','withdrawn'))
        or (old.status = 'under_review' and new.status in ('awaiting_documents','offered','rejected','withdrawn'))
        or (old.status = 'awaiting_documents' and new.status in ('under_review','rejected','withdrawn'))
        or (old.status = 'offered' and new.status = 'withdrawn')
      ) then
        raise exception 'This application status transition is not permitted';
      end if;
    else
      raise exception 'Your account is not authorised to change application status';
    end if;
  end if;

  return new;
end
$application_guard$;

drop trigger if exists enforce_application_status_transition on public.applications;
create trigger enforce_application_status_transition
before update of status, applicant_id on public.applications
for each row execute function public.guard_application_status_transition();

comment on function public.guard_application_status_transition() is
'Enforces applicant-only validated submission and explicit Admissions/Registry application status transitions.';

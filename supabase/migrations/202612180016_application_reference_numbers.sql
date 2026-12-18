-- Generate a stable internal application reference when an applicant
-- saves a draft. This is an application tracking number, not a matriculation
-- number and not a substitute for the institution's approved matric format.

create sequence if not exists public.application_number_seq;

create or replace function public.assign_application_number()
returns trigger
language plpgsql
security definer
set search_path = public
as $application_number$
begin
  if coalesce(trim(new.application_number), '') = '' then
    new.application_number :=
      'IGP-APP-' || to_char(clock_timestamp(), 'YYYY') || '-' ||
      lpad(nextval('public.application_number_seq')::text, 6, '0');
  end if;
  return new;
end
$application_number$;

drop trigger if exists assign_application_number on public.applications;
create trigger assign_application_number
before insert on public.applications
for each row execute function public.assign_application_number();

comment on function public.assign_application_number() is
'Assigns a unique internal application reference. Does not create or assign a student matriculation number.';

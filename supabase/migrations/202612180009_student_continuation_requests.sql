-- Igbajo Polytechnic: student continuation, resumption and Registry service requests.
-- Apply after migrations 001–008.

create table if not exists public.student_service_requests (
  id uuid primary key default gen_random_uuid(),
  request_number text not null unique default ('SSR-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10))),
  student_id uuid not null references public.student_records(id) on delete restrict,
  request_type text not null check (request_type in ('resumption','deferment','reinstatement','withdrawal','change_of_programme','clearance','other')),
  reason text not null,
  requested_effective_date date,
  supporting_document_path text,
  status text not null default 'submitted' check (status in ('submitted','under_review','awaiting_documents','approved','rejected','completed','cancelled')),
  review_note text,
  requested_by uuid not null references public.profiles(id),
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_student_service_requests_student
on public.student_service_requests(student_id, created_at desc);
create index if not exists idx_student_service_requests_queue
on public.student_service_requests(status, created_at);

alter table public.student_service_requests enable row level security;
create policy "students read own service requests and Registry reads all"
on public.student_service_requests for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id=student_id and s.user_id=auth.uid())
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "students submit own service requests"
on public.student_service_requests for insert to authenticated
with check (
  requested_by=auth.uid() and status='submitted'
  and exists(select 1 from public.student_records s where s.id=student_id and s.user_id=auth.uid())
);
create policy "students cancel own unreviewed requests"
on public.student_service_requests for update to authenticated
using (
  requested_by=auth.uid() and status in ('submitted','awaiting_documents')
)
with check (
  requested_by=auth.uid() and status='cancelled'
);
create policy "Registry manages service requests"
on public.student_service_requests for update to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

create or replace function public.guard_student_service_request()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare student_status text;
begin
  if tg_op = 'INSERT' then
    if auth.uid() is null or new.status <> 'submitted' or new.requested_by <> auth.uid() then
      raise exception 'Student service requests must be submitted by the authenticated student';
    end if;
    return new;
  end if;

  if new.student_id is distinct from old.student_id
     or new.request_type is distinct from old.request_type
     or new.requested_by is distinct from old.requested_by then
    raise exception 'Request ownership and type cannot be changed';
  end if;

  if coalesce(public.current_app_role()::text,'') in ('student','applicant') then
    if new.status <> 'cancelled' or old.status not in ('submitted','awaiting_documents') then
      raise exception 'Students may only cancel requests that have not entered Registry review';
    end if;
    return new;
  end if;

  if coalesce(public.current_app_role()::text,'') not in ('registrar','super_admin') then
    raise exception 'Only Registry can process student service requests';
  end if;

  if new.status is distinct from old.status and not (
    (old.status='submitted' and new.status in ('under_review','awaiting_documents','approved','rejected'))
    or (old.status='under_review' and new.status in ('awaiting_documents','approved','rejected'))
    or (old.status='awaiting_documents' and new.status in ('under_review','approved','rejected'))
    or (old.status='approved' and new.status='completed')
  ) then
    raise exception 'Invalid student service request status transition';
  end if;

  if new.status in ('under_review','awaiting_documents','approved','rejected','completed') then
    new.reviewed_by := auth.uid();
    new.reviewed_at := now();
  end if;

  if old.status is distinct from 'approved' and new.status='approved' then
    select academic_status into student_status
    from public.student_records where id=new.student_id;

    if new.request_type='resumption' then
      if student_status <> 'deferred' then raise exception 'Only a deferred student can be approved for resumption'; end if;
      update public.student_records set academic_status='active' where id=new.student_id;
    elsif new.request_type='deferment' then
      if student_status <> 'active' then raise exception 'Only an active student can be approved for deferment'; end if;
      update public.student_records set academic_status='deferred' where id=new.student_id;
    elsif new.request_type='reinstatement' then
      if student_status <> 'suspended' then raise exception 'Only a suspended student can be reinstated'; end if;
      update public.student_records set academic_status='active' where id=new.student_id;
    elsif new.request_type='withdrawal' then
      if student_status='graduated' then raise exception 'A graduated student record cannot be withdrawn'; end if;
      update public.student_records set academic_status='withdrawn' where id=new.student_id;
    end if;
  end if;
  return new;
end
$$;

drop trigger if exists enforce_student_service_request on public.student_service_requests;
create trigger enforce_student_service_request
before insert or update on public.student_service_requests
for each row execute function public.guard_student_service_request();

drop trigger if exists student_service_requests_updated_at on public.student_service_requests;
create trigger student_service_requests_updated_at before update on public.student_service_requests
for each row execute function public.set_updated_at();

drop trigger if exists audit_student_service_requests on public.student_service_requests;
create trigger audit_student_service_requests after insert or update or delete on public.student_service_requests
for each row execute function public.audit_row_change();

comment on table public.student_service_requests is
'Authenticated student requests for resumption, deferment, reinstatement, withdrawal and other Registry services; approval updates only the relevant student academic status.';

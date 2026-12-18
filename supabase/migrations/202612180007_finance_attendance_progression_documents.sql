-- Igbajo Polytechnic: finance, attendance, progression and controlled academic documents.
-- Apply only after migrations 001–006, first in an institution-owned staging project.

create table if not exists public.fee_assessments (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.student_records(id) on delete restrict,
  session_id uuid not null references public.academic_sessions(id) on delete restrict,
  fee_code text not null,
  description text not null,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null default 'NGN',
  due_at timestamptz,
  status text not null default 'open' check (status in ('open','partially_paid','paid','waived')),
  assessed_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  unique(student_id, session_id, fee_code)
);

-- Composite target for the ownership-preserving payment foreign key.
create unique index if not exists fee_assessments_id_student_unique
  on public.fee_assessments(id, student_id);

create table if not exists public.payment_records (
  id uuid primary key default gen_random_uuid(),
  fee_assessment_id uuid not null references public.fee_assessments(id) on delete restrict,
  student_id uuid not null references public.student_records(id) on delete restrict,
  amount numeric(12,2) not null check (amount > 0),
  currency char(3) not null default 'NGN',
  payment_channel text,
  payment_reference text unique,
  evidence_path text,
  status text not null default 'pending' check (status in ('pending','confirmed','rejected','reversed')),
  submitted_at timestamptz not null default now(),
  verified_by uuid references public.profiles(id),
  verified_at timestamptz,
  verification_note text,
  constraint payment_student_matches_assessment foreign key (fee_assessment_id, student_id)
    references public.fee_assessments(id, student_id) deferrable initially immediate
);

create table if not exists public.attendance_sessions (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete restrict,
  session_id uuid not null references public.academic_sessions(id) on delete restrict,
  held_at timestamptz not null,
  topic text,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.attendance_records (
  id uuid primary key default gen_random_uuid(),
  attendance_session_id uuid not null references public.attendance_sessions(id) on delete cascade,
  student_id uuid not null references public.student_records(id) on delete restrict,
  attendance_status text not null check (attendance_status in ('present','absent','late','excused')),
  note text,
  recorded_by uuid not null references public.profiles(id),
  recorded_at timestamptz not null default now(),
  unique(attendance_session_id, student_id)
);

create table if not exists public.academic_progression (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.student_records(id) on delete restrict,
  from_level text,
  to_level text,
  decision text not null check (decision in ('promoted','repeat','deferred','suspended','reinstated','graduated')),
  effective_on date not null default current_date,
  reason text,
  recorded_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create table if not exists public.academic_document_issues (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.student_records(id) on delete restrict,
  document_type text not null check (document_type in ('transcript','certificate','enrolment_letter')),
  issue_status text not null default 'draft' check (issue_status in ('draft','approved','issued','revoked')),
  document_number text unique,
  storage_path text unique,
  recipient text,
  notes text,
  approved_by uuid references public.profiles(id),
  approved_at timestamptz,
  issued_by uuid references public.profiles(id),
  issued_at timestamptz,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now()
);

create index if not exists idx_fee_assessments_student_session on public.fee_assessments(student_id, session_id);
create index if not exists idx_payment_records_student_status on public.payment_records(student_id, status);
create index if not exists idx_attendance_session_held_at on public.attendance_sessions(session_id, held_at);
create index if not exists idx_attendance_records_student on public.attendance_records(student_id, attendance_session_id);
create index if not exists idx_progression_student_date on public.academic_progression(student_id, effective_on desc);
create index if not exists idx_academic_document_student on public.academic_document_issues(student_id, created_at desc);

alter table public.fee_assessments enable row level security;
create policy "students read own fee assessments"
on public.fee_assessments for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  or public.has_any_role(array['bursar','registrar','super_admin']::public.app_role[])
);
create policy "bursary manages fee assessments"
on public.fee_assessments for all to authenticated
using (public.has_any_role(array['bursar','registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['bursar','registrar','super_admin']::public.app_role[]));

alter table public.payment_records enable row level security;
create policy "students read own payment records"
on public.payment_records for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  or public.has_any_role(array['bursar','registrar','super_admin']::public.app_role[])
);
create policy "students submit own pending payment records"
on public.payment_records for insert to authenticated
with check (
  status = 'pending' and verified_by is null and verified_at is null
  and exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  and exists(select 1 from public.fee_assessments f where f.id = fee_assessment_id and f.student_id = payment_records.student_id)
);
create policy "bursary verifies payment records"
on public.payment_records for update to authenticated
using (public.has_any_role(array['bursar','registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['bursar','registrar','super_admin']::public.app_role[]));

create or replace function public.guard_payment_record()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare assessment_amount numeric(12,2);
declare assessment_currency char(3);
declare paid_so_far numeric(12,2);
begin
  select amount, currency into assessment_amount, assessment_currency from public.fee_assessments
  where id = new.fee_assessment_id and student_id = new.student_id;
  if assessment_amount is null then raise exception 'Fee assessment does not belong to this student'; end if;
  if new.currency <> assessment_currency then raise exception 'Payment currency must match the assessed fee currency'; end if;
  if new.amount > assessment_amount then raise exception 'Payment amount cannot exceed the assessed fee'; end if;
  if coalesce(trim(new.payment_reference),'') = '' then raise exception 'A payment reference is required'; end if;
  if tg_op = 'UPDATE' then
    if new.student_id is distinct from old.student_id or new.fee_assessment_id is distinct from old.fee_assessment_id
       or new.amount is distinct from old.amount or new.currency is distinct from old.currency
       or new.payment_reference is distinct from old.payment_reference then
      raise exception 'Submitted payment identity and amount cannot be edited; create a corrected payment record';
    end if;
    if old.status in ('confirmed','reversed') and new.status is distinct from old.status then
      raise exception 'Confirmed or reversed payment records are locked; use a controlled reversal procedure';
    end if;
  end if;
  if new.status = 'confirmed' then
    if coalesce(public.current_app_role()::text,'') not in ('bursar','registrar','super_admin') then
      raise exception 'Only authorised Bursary or Registry staff can confirm a payment';
    end if;
    select coalesce(sum(amount),0) into paid_so_far
    from public.payment_records
    where fee_assessment_id = new.fee_assessment_id and status = 'confirmed'
      and (tg_op = 'INSERT' or id <> new.id);
    if paid_so_far + new.amount > assessment_amount then
      raise exception 'Confirmed payments cannot exceed the assessed fee';
    end if;
    new.verified_by := auth.uid();
    new.verified_at := now();
  elsif new.status = 'pending' and (tg_op = 'INSERT' or old.status is distinct from 'pending') then
    new.verified_by := null;
    new.verified_at := null;
  elsif new.status = 'rejected' then
    if coalesce(public.current_app_role()::text,'') not in ('bursar','registrar','super_admin') then
      raise exception 'Only authorised staff can reject a payment';
    end if;
    new.verified_by := auth.uid();
    new.verified_at := now();
  end if;
  return new;
end
$$;

drop trigger if exists enforce_payment_record on public.payment_records;
create trigger enforce_payment_record before insert or update on public.payment_records
for each row execute function public.guard_payment_record();

create or replace function public.refresh_fee_assessment_balance()
returns trigger language plpgsql security definer
set search_path = public
as $balance$
declare target_id uuid;
declare total_paid numeric(12,2);
declare target_amount numeric(12,2);
begin
  target_id := coalesce(new.fee_assessment_id, old.fee_assessment_id);
  select amount into target_amount from public.fee_assessments where id = target_id;
  select coalesce(sum(amount),0) into total_paid from public.payment_records
    where fee_assessment_id = target_id and status = 'confirmed';
  update public.fee_assessments
  set status = case
    when status = 'waived' then 'waived'
    when total_paid >= target_amount then 'paid'
    when total_paid > 0 then 'partially_paid'
    else 'open'
  end
  where id = target_id;
  if tg_op = 'DELETE' then return old; else return new; end if;
end
$balance$;
drop trigger if exists refresh_fee_balance on public.payment_records;
create trigger refresh_fee_balance after insert or update or delete on public.payment_records
for each row execute function public.refresh_fee_assessment_balance();

alter table public.attendance_sessions enable row level security;
create policy "students and staff read relevant attendance sessions"
on public.attendance_sessions for select to authenticated
using (
  public.is_assigned_lecturer(course_id, session_id)
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
  or public.is_enrolled_student(course_id, session_id)
);
create policy "assigned lecturers create attendance sessions"
on public.attendance_sessions for insert to authenticated
with check (public.is_assigned_lecturer(course_id, session_id) and created_by = auth.uid());
create policy "assigned lecturers update attendance sessions"
on public.attendance_sessions for update to authenticated
using (public.is_assigned_lecturer(course_id, session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.is_assigned_lecturer(course_id, session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));

alter table public.attendance_records enable row level security;
create policy "students read own attendance and staff read scoped attendance"
on public.attendance_records for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id = student_id and s.user_id = auth.uid())
  or exists(select 1 from public.attendance_sessions a where a.id = attendance_session_id and public.is_assigned_lecturer(a.course_id,a.session_id))
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "assigned lecturers record enrolled student attendance"
on public.attendance_records for insert to authenticated
with check (
  recorded_by = auth.uid()
  and exists (
    select 1
    from public.attendance_sessions a
    join public.course_enrollments e
      on e.course_id = a.course_id and e.session_id = a.session_id
    where a.id = attendance_session_id
      and e.student_id = attendance_records.student_id
      and e.status = 'registered'
      and public.is_assigned_lecturer(a.course_id,a.session_id)
  )
);
create policy "assigned lecturers update attendance records"
on public.attendance_records for update to authenticated
using (
  exists(select 1 from public.attendance_sessions a where a.id=attendance_session_id and public.is_assigned_lecturer(a.course_id,a.session_id))
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
)
with check (
  exists(select 1 from public.attendance_sessions a where a.id=attendance_session_id and public.is_assigned_lecturer(a.course_id,a.session_id))
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);

alter table public.academic_progression enable row level security;
create policy "students read own progression and Registry reads all"
on public.academic_progression for select to authenticated
using (
  exists(select 1 from public.student_records s where s.id=student_id and s.user_id=auth.uid())
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "Registry records academic progression"
on public.academic_progression for insert to authenticated
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]) and recorded_by=auth.uid());

create or replace function public.apply_academic_progression()
returns trigger language plpgsql security definer
set search_path = public
as $$
begin
  if coalesce(public.current_app_role()::text,'') not in ('registrar','super_admin')
     or new.recorded_by is distinct from auth.uid() then
    raise exception 'Only authenticated Registry staff can record academic progression';
  end if;
  update public.student_records
  set current_level = case
        when new.decision = 'promoted' then coalesce(new.to_level,current_level)
        when new.decision = 'repeat' then coalesce(new.from_level,current_level)
        else current_level
      end,
      academic_status = case new.decision
        when 'deferred' then 'deferred'
        when 'suspended' then 'suspended'
        when 'reinstated' then 'active'
        when 'graduated' then 'graduated'
        when 'promoted' then 'active'
        when 'repeat' then 'active'
      end
  where id = new.student_id;
  return new;
end
$$;
drop trigger if exists apply_academic_progression on public.academic_progression;
create trigger apply_academic_progression after insert on public.academic_progression
for each row execute function public.apply_academic_progression();

create policy "Registry uploads issued documents into student private folders"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'student-private-documents'
  and public.has_any_role(array['registrar','super_admin']::public.app_role[])
  and exists (
    select 1 from public.student_records s
    where s.user_id::text = (storage.foldername(name))[1]
  )
);

alter table public.academic_document_issues enable row level security;
create policy "students read own issued academic documents"
on public.academic_document_issues for select to authenticated
using (
  (issue_status = 'issued' and exists(select 1 from public.student_records s where s.id=student_id and s.user_id=auth.uid()))
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "Registry creates and manages academic document issues"
on public.academic_document_issues for all to authenticated
using (public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.has_any_role(array['registrar','super_admin']::public.app_role[]));

create or replace function public.guard_academic_document_issue()
returns trigger language plpgsql security definer
set search_path = public
as $$
declare student_status text;
begin
  if coalesce(public.current_app_role()::text,'') not in ('registrar','super_admin') then
    raise exception 'Only authorised Registry staff can manage academic documents';
  end if;
  if tg_op = 'UPDATE' and (
    new.student_id is distinct from old.student_id or
    new.document_type is distinct from old.document_type
  ) then
    raise exception 'Issued document identity cannot be changed';
  end if;
  if new.issue_status = 'approved' and (tg_op = 'INSERT' or old.issue_status is distinct from 'approved') then
    new.approved_by := auth.uid();
    new.approved_at := now();
  end if;
  if new.issue_status = 'issued' then
    if tg_op <> 'UPDATE' or old.issue_status <> 'approved' then
      raise exception 'A document must be approved before it can be issued';
    end if;
    if new.approved_by is null or new.approved_by = auth.uid() then
      raise exception 'A different authorised officer must issue an approved document';
    end if;
    if coalesce(new.document_number,'') = '' or coalesce(new.storage_path,'') = '' then
      raise exception 'An issued document requires a document number and private storage file';
    end if;
    select academic_status into student_status from public.student_records where id = new.student_id;
    if new.document_type = 'certificate' and student_status <> 'graduated' then
      raise exception 'A certificate can only be issued after Registry records graduation';
    end if;
    new.issued_by := auth.uid();
    new.issued_at := now();
  end if;
  return new;
end
$$;
drop trigger if exists enforce_academic_document_issue on public.academic_document_issues;
create trigger enforce_academic_document_issue before insert or update on public.academic_document_issues
for each row execute function public.guard_academic_document_issue();

-- All new institutional tables are audited.
do $$
declare t text;
begin
  foreach t in array array[
    'fee_assessments','payment_records','attendance_sessions','attendance_records',
    'academic_progression','academic_document_issues'
  ] loop
    execute format('drop trigger if exists audit_%I on public.%I', t, t);
    execute format('create trigger audit_%I after insert or update or delete on public.%I for each row execute function public.audit_row_change()', t, t);
  end loop;
end $$;

comment on table public.payment_records is
'Student-submitted payment references remain pending until independently verified by authorised Bursary staff. Never store card numbers or banking credentials.';
comment on table public.academic_document_issues is
'Registry-controlled document workflow. Approval and issuance require two different authorised officers; certificate issuance requires graduated status.';

-- Igbajo Polytechnic: ownership checks for private documents and verification requests.
-- Apply after migrations 001–005.

drop policy if exists "owner adds own document metadata" on public.document_records;
create policy "owner adds documents linked only to own records"
on public.document_records for insert to authenticated
with check (
  owner_id = auth.uid()
  and (
    application_id is null
    or exists (
      select 1 from public.applications a
      where a.id = application_id and a.applicant_id = auth.uid()
    )
  )
  and (
    student_record_id is null
    or exists (
      select 1 from public.student_records s
      where s.id = student_record_id and s.user_id = auth.uid()
    )
  )
);

drop policy if exists "student requests own verification" on public.verification_requests;
create policy "student requests verification for own record"
on public.verification_requests for insert to authenticated
with check (
  requested_by = auth.uid()
  and status = 'received'
  and exists (
    select 1 from public.student_records s
    where s.id = student_record_id and s.user_id = auth.uid()
  )
);

comment on policy "owner adds documents linked only to own records"
on public.document_records is
'An authenticated user can upload metadata only for their own account, application and student record.';
comment on policy "student requests verification for own record"
on public.verification_requests is
'A student can request verification only for the student record linked to their authenticated account.';

-- Allow Registry to upload controlled academic-document drafts into the
-- student's private folder. The bucket remains private; reads still use the
-- existing staff/student select policy and signed URLs.
drop policy if exists "users upload into own private folder" on storage.objects;

create policy "users and Registry upload private documents"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'student-private-documents'
  and (
    (storage.foldername(name))[1] = auth.uid()::text
    or (
      public.has_any_role(array['registrar','super_admin']::public.app_role[])
      and exists (
        select 1
        from public.student_records s
        where s.user_id::text = (storage.foldername(name))[1]
      )
    )
  )
);

comment on policy "users and Registry upload private documents" on storage.objects is
'Applicants/students upload into their own private folder; Registry/Super Admin may upload an issued-document draft into an existing student folder. Bucket is never public.';

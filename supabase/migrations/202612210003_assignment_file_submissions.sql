-- Private file-based course assignment submissions.
-- Students can upload only to an assignment they are currently enrolled in;
-- assigned lecturers and Registry can read submitted work through signed URLs.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values(
 'course-assignment-submissions','course-assignment-submissions',false,26214400,
 array[
  'application/pdf','application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'text/plain','image/jpeg','image/png'
 ]
)
on conflict(id) do update set
 public=false,
 file_size_limit=excluded.file_size_limit,
 allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "students upload enrolled assignment work" on storage.objects;
create policy "students upload enrolled assignment work"
on storage.objects for insert to authenticated
with check (
 bucket_id='course-assignment-submissions'
 and (storage.foldername(name))[1]=auth.uid()::text
 and exists (
  select 1
  from public.student_records s
  join public.profiles p on p.id=s.user_id and p.is_active=true
  join public.course_assignments a
    on a.id::text=(storage.foldername(name))[2]
   and a.published=true
   and (a.due_at is null or now()<=a.due_at)
  where s.user_id=auth.uid()
    and s.academic_status='active'
    and public.is_enrolled_student(a.course_id,a.session_id)
 )
);

drop policy if exists "students remove unlinked assignment upload" on storage.objects;
create policy "students remove unlinked assignment upload"
on storage.objects for delete to authenticated
using (
 bucket_id='course-assignment-submissions'
 and (storage.foldername(name))[1]=auth.uid()::text
 and not exists (
  select 1 from public.assignment_submissions sub where sub.storage_path=name
 )
);

drop policy if exists "students and assigned staff read submitted assignment files" on storage.objects;
create policy "students and assigned staff read submitted assignment files"
on storage.objects for select to authenticated
using (
 bucket_id='course-assignment-submissions'
 and exists (
  select 1
  from public.assignment_submissions sub
  join public.course_assignments a on a.id=sub.assignment_id
  join public.student_records s on s.id=sub.student_id
  where sub.storage_path=name
   and (
    s.user_id=auth.uid()
    or public.is_assigned_lecturer(a.course_id,a.session_id)
    or public.has_any_role(array['registrar','super_admin']::public.app_role[])
   )
 )
);

comment on bucket is 'Private student assignment uploads; access is limited to the submitting student, assigned lecturer and Registry/Super Admin.';

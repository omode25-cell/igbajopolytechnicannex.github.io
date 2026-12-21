-- Private file-based course assignment submissions.
-- SECURITY DEFINER helpers avoid recursive evaluation of student/profile RLS
-- when Storage evaluates policies across multiple private buckets.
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

create or replace function public.can_upload_assignment_file(p_assignment_id text)
returns boolean language sql stable security definer
set search_path=public set row_security=off
as $fn$
 select auth.uid() is not null and exists (
  select 1
  from public.student_records s
  join public.profiles p on p.id=s.user_id and p.is_active=true
  join public.course_assignments a on a.id::text=p_assignment_id
   and a.published=true
   and (a.due_at is null or now()<=a.due_at)
  where s.user_id=auth.uid()
   and s.academic_status='active'
   and public.is_enrolled_student(a.course_id,a.session_id)
 )
$fn$;

create or replace function public.can_read_assignment_submission_file(p_path text)
returns boolean language sql stable security definer
set search_path=public set row_security=off
as $fn$
 select auth.uid() is not null and exists (
  select 1
  from public.assignment_submissions sub
  join public.course_assignments a on a.id=sub.assignment_id
  join public.student_records s on s.id=sub.student_id
  where sub.storage_path=p_path
   and (
    s.user_id=auth.uid()
    or public.is_assigned_lecturer(a.course_id,a.session_id)
    or public.has_any_role(array['registrar','super_admin']::public.app_role[])
   )
 )
$fn$;

create or replace function public.can_delete_unlinked_assignment_upload(p_path text)
returns boolean language sql stable security definer
set search_path=public set row_security=off
as $fn$
 select auth.uid() is not null
  and split_part(p_path,'/',1)=auth.uid()::text
  and not exists (
   select 1 from public.assignment_submissions sub where sub.storage_path=p_path
  )
$fn$;

revoke all on function public.can_upload_assignment_file(text) from public, anon;
revoke all on function public.can_read_assignment_submission_file(text) from public, anon;
revoke all on function public.can_delete_unlinked_assignment_upload(text) from public, anon;
grant execute on function public.can_upload_assignment_file(text) to authenticated;
grant execute on function public.can_read_assignment_submission_file(text) to authenticated;
grant execute on function public.can_delete_unlinked_assignment_upload(text) to authenticated;

drop policy if exists "students upload enrolled assignment work" on storage.objects;
create policy "students upload enrolled assignment work"
on storage.objects for insert to authenticated
with check (
 case when bucket_id='course-assignment-submissions' then
  (storage.foldername(name))[1]=auth.uid()::text
  and public.can_upload_assignment_file((storage.foldername(name))[2])
 else false end
);

drop policy if exists "students remove unlinked assignment upload" on storage.objects;
create policy "students remove unlinked assignment upload"
on storage.objects for delete to authenticated
using (
 case when bucket_id='course-assignment-submissions' then
  public.can_delete_unlinked_assignment_upload(name)
 else false end
);

drop policy if exists "students and assigned staff read submitted assignment files" on storage.objects;
create policy "students and assigned staff read submitted assignment files"
on storage.objects for select to authenticated
using (
 case when bucket_id='course-assignment-submissions' then
  public.can_read_assignment_submission_file(name)
 else false end
);

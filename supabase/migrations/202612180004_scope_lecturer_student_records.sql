-- Igbajo Polytechnic: restrict lecturer access to student records to their assigned classes.
-- Apply after migrations 001–003.

drop policy if exists "student reads own record" on public.student_records;
create policy "students registrar and assigned lecturers read scoped student records"
on public.student_records for select to authenticated
using (
  user_id = auth.uid()
  or public.has_any_role(array['registrar','super_admin']::public.app_role[])
  or exists (
    select 1
    from public.course_enrollments e
    where e.student_id = student_records.id
      and public.is_assigned_lecturer(e.course_id, e.session_id)
  )
);

comment on policy "students registrar and assigned lecturers read scoped student records"
on public.student_records is
'Students see their own record; Registry sees institutional records; lecturers see only students enrolled in courses assigned to them.';

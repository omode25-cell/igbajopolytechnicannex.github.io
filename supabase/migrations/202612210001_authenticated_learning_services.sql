-- Authenticated learning services: exams, course discussions, library and support.
-- Apply after 202612190001_course_learning_units.sql in an institution-owned staging project.
create table if not exists public.exam_assessments (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  title text not null check (length(trim(title)) between 3 and 180),
  instructions text not null default '' check (length(instructions) <= 5000),
  duration_minutes integer not null default 30 check (duration_minutes between 1 and 240),
  available_from timestamptz,
  available_until timestamptz,
  attempt_limit integer not null default 1 check (attempt_limit between 1 and 10),
  pass_mark numeric(5,2) not null default 40 check (pass_mark between 0 and 100),
  status text not null default 'draft' check (status in ('draft','published','closed')),
  created_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (available_until is null or available_from is null or available_until > available_from)
);
create table if not exists public.exam_questions (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.exam_assessments(id) on delete cascade,
  prompt text not null check (length(trim(prompt)) between 3 and 4000),
  options jsonb not null check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 8),
  correct_option integer not null check (correct_option between 0 and 7),
  explanation text not null default '' check (length(explanation) <= 3000),
  points numeric(6,2) not null default 1 check (points > 0),
  sort_order integer not null default 0 check (sort_order >= 0),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_attempts (
  id uuid primary key default gen_random_uuid(),
  assessment_id uuid not null references public.exam_assessments(id) on delete cascade,
  student_id uuid not null references public.student_records(id) on delete cascade,
  started_at timestamptz not null default now(),
  expires_at timestamptz not null,
  submitted_at timestamptz,
  status text not null default 'in_progress' check (status in ('in_progress','submitted','expired','voided')),
  score numeric(7,2),
  total_points numeric(7,2),
  created_at timestamptz not null default now()
);
create table if not exists public.exam_responses (
  id uuid primary key default gen_random_uuid(),
  attempt_id uuid not null references public.exam_attempts(id) on delete cascade,
  question_id uuid not null references public.exam_questions(id) on delete cascade,
  selected_option integer not null check (selected_option between 0 and 7),
  is_correct boolean not null,
  awarded_points numeric(6,2) not null default 0,
  answered_at timestamptz not null default now(),
  unique(attempt_id, question_id)
);
create index if not exists idx_exam_assessments_course on public.exam_assessments(course_id,session_id,status);
create index if not exists idx_exam_attempts_student on public.exam_attempts(student_id,created_at desc);
alter table public.exam_assessments enable row level security;
alter table public.exam_questions enable row level security;
alter table public.exam_questions drop constraint if exists exam_questions_correct_option_range_check;
alter table public.exam_questions add constraint exam_questions_correct_option_range_check
check (correct_option < jsonb_array_length(options));
alter table public.exam_questions drop constraint if exists exam_questions_points_ceiling_check;
alter table public.exam_questions add constraint exam_questions_points_ceiling_check
check (points <= 100);
alter table public.exam_attempts enable row level security;
alter table public.exam_responses enable row level security;
create policy "enrolled students read published assessments" on public.exam_assessments
for select to authenticated using (status='published' and public.is_enrolled_student(course_id,session_id));
drop policy if exists "assigned teaching staff manage assessments" on public.exam_assessments;
create policy "assigned teaching staff read assessments" on public.exam_assessments
for select to authenticated using (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));
create policy "assigned teaching staff create assessments" on public.exam_assessments
for insert to authenticated with check (
 created_by=auth.uid()
 and (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))
);
create policy "assigned teaching staff update assessments" on public.exam_assessments
for update to authenticated using (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));
create policy "assigned teaching staff delete assessments" on public.exam_assessments
for delete to authenticated using (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));
create policy "teaching staff manage exam questions" on public.exam_questions
for all to authenticated using (exists(select 1 from public.exam_assessments a where a.id=assessment_id and (public.is_assigned_lecturer(a.course_id,a.session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))))
with check (exists(select 1 from public.exam_assessments a where a.id=assessment_id and (public.is_assigned_lecturer(a.course_id,a.session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))));
create or replace function public.is_current_user_student_records_staff()
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.is_active=true
  and p.role=any(array['registrar','lecturer','bursar','super_admin']::public.app_role[]))
$fn$;
create or replace function public.is_current_user_registry_admin()
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.is_active=true
  and p.role=any(array['registrar','super_admin']::public.app_role[]))
$fn$;
revoke all on function public.is_current_user_student_records_staff() from public, anon;
revoke all on function public.is_current_user_registry_admin() from public, anon;
grant execute on function public.is_current_user_student_records_staff() to authenticated;
grant execute on function public.is_current_user_registry_admin() to authenticated;

drop policy if exists "student reads own record" on public.student_records;
create policy "student reads own record" on public.student_records for select to authenticated
using (user_id=auth.uid() or public.is_current_user_student_records_staff());
drop policy if exists "registrar manages student records" on public.student_records;
create policy "registrar manages student records" on public.student_records for all to authenticated
using (public.is_current_user_registry_admin())
with check (public.is_current_user_registry_admin());

-- Role lookups run as the trusted function owner so RLS policies do not recurse through profile reads.
create or replace function public.current_app_role()
returns public.app_role language sql stable security definer
set search_path=public set row_security=off
as $fn$
 select role from public.profiles where id=auth.uid() and is_active=true
$fn$;
create or replace function public.has_any_role(allowed public.app_role[])
returns boolean language sql stable security definer
set search_path=public set row_security=off
as $fn$
 select coalesce(public.current_app_role() = any(allowed), false)
$fn$;

-- Course-scope helpers also require the institutional profile to remain active.
create or replace function public.is_assigned_lecturer(target_course uuid, target_session uuid)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(
  select 1 from public.lecturer_course_assignments lca
  join public.profiles p on p.id=lca.lecturer_id and p.is_active=true
  where lca.lecturer_id=auth.uid() and lca.course_id=target_course and lca.session_id=target_session
 )
$fn$;
create or replace function public.is_enrolled_student(target_course uuid, target_session uuid)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(
  select 1 from public.course_enrollments e
  join public.student_records s on s.id=e.student_id
  join public.profiles p on p.id=s.user_id and p.is_active=true
  where s.user_id=auth.uid() and e.course_id=target_course and e.session_id=target_session and e.status='registered'
 )
$fn$;
create or replace function public.is_current_user_student_record(p_student_id uuid)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.student_records s join public.profiles p on p.id=s.user_id and p.is_active=true where s.id=p_student_id and s.user_id=auth.uid())
$fn$;
create or replace function public.is_assigned_lecturer_for_assessment(p_assessment_id uuid)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.exam_assessments e where e.id=p_assessment_id and public.is_assigned_lecturer(e.course_id,e.session_id))
$fn$;
create or replace function public.is_assigned_lecturer_for_exam_attempt(p_attempt_id uuid)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(
  select 1 from public.exam_attempts x join public.exam_assessments e on e.id=x.assessment_id
  where x.id=p_attempt_id and public.is_assigned_lecturer(e.course_id,e.session_id)
 )
$fn$;
revoke all on function public.is_current_user_student_record(uuid) from public, anon;
revoke all on function public.is_assigned_lecturer_for_assessment(uuid) from public, anon;
revoke all on function public.is_assigned_lecturer_for_exam_attempt(uuid) from public, anon;
grant execute on function public.is_current_user_student_record(uuid) to authenticated;
grant execute on function public.is_assigned_lecturer_for_assessment(uuid) to authenticated;
grant execute on function public.is_assigned_lecturer_for_exam_attempt(uuid) to authenticated;

drop policy if exists "students read own exam attempts" on public.exam_attempts;
create policy "students and assigned staff read exam attempts" on public.exam_attempts
for select to authenticated using (
 public.is_current_user_student_record(student_id)
 or public.is_assigned_lecturer_for_assessment(assessment_id)
 or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
create policy "assigned staff read exam responses" on public.exam_responses
for select to authenticated using (
 public.is_assigned_lecturer_for_exam_attempt(attempt_id)
 or public.has_any_role(array['registrar','super_admin']::public.app_role[])
);
-- Students cannot directly select exam_questions: answer keys remain private.
create or replace function public.start_exam_attempt(p_assessment_id uuid)
returns uuid language plpgsql security definer set search_path=public
set row_security=off
as $fn$
declare v_student uuid; v_assessment public.exam_assessments%rowtype; v_attempt uuid;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 select s.id into v_student from public.student_records s join public.profiles p on p.id=s.user_id and p.is_active=true where s.user_id=auth.uid() and s.academic_status='active';
 if v_student is null then raise exception 'Active student record required'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_assessment_id::text || ':' || v_student::text, 0));
 select * into v_assessment from public.exam_assessments where id=p_assessment_id and status='published';
 if not found then raise exception 'Assessment is not available'; end if;
 if not public.is_enrolled_student(v_assessment.course_id,v_assessment.session_id) then raise exception 'Student is not enrolled in this course'; end if;
 if (v_assessment.available_from is not null and now()<v_assessment.available_from) or (v_assessment.available_until is not null and now()>v_assessment.available_until) then raise exception 'Assessment is outside its availability window'; end if;
 update public.exam_attempts set status='expired',submitted_at=coalesce(submitted_at,now())
 where assessment_id=p_assessment_id and student_id=v_student and status='in_progress' and expires_at<=now();
 if not exists(select 1 from public.exam_questions where assessment_id=p_assessment_id) then raise exception 'Assessment has no questions yet'; end if;
 if (select count(*) from public.exam_attempts where assessment_id=p_assessment_id and student_id=v_student and status in ('in_progress','submitted','expired')) >= v_assessment.attempt_limit then raise exception 'Attempt limit reached'; end if;
 insert into public.exam_attempts(assessment_id,student_id,expires_at) values(p_assessment_id,v_student,now()+make_interval(mins=>v_assessment.duration_minutes)) returning id into v_attempt;
 return v_attempt;
end $fn$;

create or replace function public.get_exam_attempt_questions(p_attempt_id uuid)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare v_user uuid; v_payload jsonb;
begin
 select s.user_id into v_user from public.exam_attempts a join public.student_records s on s.id=a.student_id join public.profiles p on p.id=s.user_id and p.is_active=true where a.id=p_attempt_id and a.status='in_progress' and a.expires_at>now();
 if v_user is distinct from auth.uid() then raise exception 'Attempt not found, expired or not accessible'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'prompt',q.prompt,'options',q.options,'points',q.points,'sort_order',q.sort_order,'selected_option',r.selected_option) order by q.sort_order),'[]'::jsonb)
 into v_payload from public.exam_questions q join public.exam_attempts a on a.assessment_id=q.assessment_id
 left join public.exam_responses r on r.attempt_id=p_attempt_id and r.question_id=q.id
 where a.id=p_attempt_id;
 return v_payload;
end $$;
create or replace function public.save_exam_attempt_answers(p_attempt_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path=public
set row_security=off
as $fn$
declare v_student uuid; v_assessment uuid; v_expiry timestamptz; v_status text; v_item jsonb; v_q public.exam_questions%rowtype; v_choice integer; v_count integer:=0;
begin
 select a.student_id,a.assessment_id,a.expires_at,a.status
 into v_student,v_assessment,v_expiry,v_status
 from public.exam_attempts a join public.student_records s on s.id=a.student_id join public.profiles p on p.id=s.user_id and p.is_active=true
 where a.id=p_attempt_id and s.user_id=auth.uid() for update;
 if not found or v_status<>'in_progress' then raise exception 'Active attempt not found'; end if;
 if jsonb_typeof(p_answers)<>'array' then raise exception 'Answers must be an array'; end if;
 if now()>=v_expiry then
  update public.exam_attempts set status='expired',submitted_at=now() where id=p_attempt_id;
  return jsonb_build_object('status','expired','saved_count',0);
 end if;
 for v_item in select value from jsonb_array_elements(p_answers) loop
  v_count:=v_count+1;
  if v_count>200 then raise exception 'Too many answers'; end if;
  select * into v_q from public.exam_questions where id=(v_item->>'question_id')::uuid and assessment_id=v_assessment;
  if not found then raise exception 'Question does not belong to this assessment'; end if;
  v_choice:=(v_item->>'selected_option')::integer;
  if v_choice<0 or v_choice>=jsonb_array_length(v_q.options) then raise exception 'Invalid answer option'; end if;
  insert into public.exam_responses(attempt_id,question_id,selected_option,is_correct,awarded_points)
  values(p_attempt_id,v_q.id,v_choice,v_choice=v_q.correct_option,case when v_choice=v_q.correct_option then v_q.points else 0 end)
  on conflict(attempt_id,question_id) do update set selected_option=excluded.selected_option,is_correct=excluded.is_correct,awarded_points=excluded.awarded_points,answered_at=now();
 end loop;
 return jsonb_build_object('status','saved','saved_count',v_count);
end $fn$;


create or replace function public.submit_exam_attempt(p_attempt_id uuid,p_answers jsonb)
returns jsonb language plpgsql security definer set search_path=public
as $$
declare v_student uuid; v_assessment uuid; v_expiry timestamptz; v_status text; v_score numeric(7,2):=0; v_total numeric(7,2):=0; v_count integer:=0; v_item jsonb; v_q public.exam_questions%rowtype; v_choice integer;
begin
 select a.student_id,a.assessment_id,a.expires_at,a.status into v_student,v_assessment,v_expiry,v_status from public.exam_attempts a join public.student_records s on s.id=a.student_id join public.profiles p on p.id=s.user_id and p.is_active=true where a.id=p_attempt_id and s.user_id=auth.uid() for update;
 if not found or v_status<>'in_progress' then raise exception 'Active attempt not found'; end if;
 if jsonb_typeof(p_answers)<>'array' then raise exception 'Answers must be an array'; end if;
 if now()>=v_expiry then
   update public.exam_attempts set status='expired',submitted_at=now() where id=p_attempt_id;
   return jsonb_build_object('status','expired','submitted',false,'message','Attempt time has expired');
 end if;
 for v_item in select value from jsonb_array_elements(p_answers) loop
   v_count:=v_count+1;
   if v_count>200 then raise exception 'Too many answers'; end if;
   select * into v_q from public.exam_questions where id=(v_item->>'question_id')::uuid and assessment_id=v_assessment;
   if not found then raise exception 'Question does not belong to this assessment'; end if;
   v_choice:=(v_item->>'selected_option')::integer;
   if v_choice<0 or v_choice>=jsonb_array_length(v_q.options) then raise exception 'Invalid answer option'; end if;
   insert into public.exam_responses(attempt_id,question_id,selected_option,is_correct,awarded_points)
   values(p_attempt_id,v_q.id,v_choice,v_choice=v_q.correct_option,case when v_choice=v_q.correct_option then v_q.points else 0 end)
   on conflict(attempt_id,question_id) do update set selected_option=excluded.selected_option,is_correct=excluded.is_correct,awarded_points=excluded.awarded_points,answered_at=now();
 end loop;
 select coalesce(sum(awarded_points),0),coalesce((select sum(points) from public.exam_questions where assessment_id=v_assessment),0)
 into v_score,v_total from public.exam_responses where attempt_id=p_attempt_id;
 update public.exam_attempts set status='submitted',submitted_at=now(),score=v_score,total_points=v_total where id=p_attempt_id;
 return jsonb_build_object('submitted',true,'score',v_score,'total_points',v_total);
end $$;
revoke all on function public.start_exam_attempt(uuid) from public, anon;
revoke all on function public.get_exam_attempt_questions(uuid) from public, anon;
revoke all on function public.save_exam_attempt_answers(uuid,jsonb) from public, anon;
revoke all on function public.submit_exam_attempt(uuid,jsonb) from public, anon;
grant execute on function public.start_exam_attempt(uuid) to authenticated;
grant execute on function public.get_exam_attempt_questions(uuid) to authenticated;
grant execute on function public.save_exam_attempt_answers(uuid,jsonb) to authenticated;
grant execute on function public.submit_exam_attempt(uuid,jsonb) to authenticated;
create table if not exists public.course_discussions (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  session_id uuid not null references public.academic_sessions(id) on delete cascade,
  author_id uuid not null references public.profiles(id),
  title text not null check(length(trim(title)) between 3 and 180),
  body text not null check(length(trim(body)) between 1 and 10000),
  status text not null default 'published' check(status in ('published','hidden','locked')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.course_discussion_replies (
  id uuid primary key default gen_random_uuid(),
  discussion_id uuid not null references public.course_discussions(id) on delete cascade,
  author_id uuid not null references public.profiles(id),
  body text not null check(length(trim(body)) between 1 and 5000),
  status text not null default 'published' check(status in ('published','hidden')),
  created_at timestamptz not null default now()
);
alter table public.course_discussions enable row level security;
alter table public.course_discussion_replies enable row level security;
create policy "enrolled course members read discussions" on public.course_discussions
for select to authenticated using ((status='published' and public.is_enrolled_student(course_id,session_id)) or public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));
create policy "enrolled students and lecturers create discussions" on public.course_discussions
for insert to authenticated with check (author_id=auth.uid() and (public.is_enrolled_student(course_id,session_id) or public.is_assigned_lecturer(course_id,session_id)));
drop policy if exists "authors and teaching staff update discussions" on public.course_discussions;
create policy "authors edit own course discussions" on public.course_discussions
for update to authenticated using (author_id=auth.uid() and public.is_enrolled_student(course_id,session_id))
with check (author_id=auth.uid() and public.is_enrolled_student(course_id,session_id));
create policy "teaching staff moderate course discussions" on public.course_discussions
for update to authenticated using (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]))
with check (public.is_assigned_lecturer(course_id,session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[]));
create policy "course members read published replies" on public.course_discussion_replies
for select to authenticated using (
 status='published' and exists(select 1 from public.course_discussions d where d.id=discussion_id and ((d.status='published' and public.is_enrolled_student(d.course_id,d.session_id)) or public.is_assigned_lecturer(d.course_id,d.session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[])))
 or status<>'published' and (public.has_any_role(array['registrar','super_admin']::public.app_role[]) or exists(select 1 from public.course_discussions d where d.id=discussion_id and public.is_assigned_lecturer(d.course_id,d.session_id)))
);
create policy "course members reply" on public.course_discussion_replies
for insert to authenticated with check (author_id=auth.uid() and exists(select 1 from public.course_discussions d where d.id=discussion_id and d.status='published' and (public.is_enrolled_student(d.course_id,d.session_id) or public.is_assigned_lecturer(d.course_id,d.session_id))));
create policy "teaching staff moderate discussion replies" on public.course_discussion_replies
for update to authenticated using (
 exists(select 1 from public.course_discussions d where d.id=discussion_id and (public.is_assigned_lecturer(d.course_id,d.session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[])))
) with check (
 exists(select 1 from public.course_discussions d where d.id=discussion_id and (public.is_assigned_lecturer(d.course_id,d.session_id) or public.has_any_role(array['registrar','super_admin']::public.app_role[])))
);
create table if not exists public.library_resources (
  id uuid primary key default gen_random_uuid(),
  title text not null check(length(trim(title)) between 3 and 200),
  description text not null default '' check(length(description)<=3000),
  resource_type text not null default 'link' check(resource_type in ('link','document','video','reading_list')),
  category text not null default 'general',
  course_id uuid references public.courses(id) on delete set null,
  session_id uuid references public.academic_sessions(id) on delete set null,
  external_url text,
  storage_path text,
  visibility text not null default 'institution' check(visibility in ('institution','enrolled_course','staff')),
  status text not null default 'draft' check(status in ('draft','published','archived')),
  uploaded_by uuid not null references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check(external_url is null or external_url ~ '^https?://'),
  check(storage_path is null or length(storage_path)<=500),
  check(visibility<>'enrolled_course' or (course_id is not null and session_id is not null))
);
create or replace function public.is_active_institutional_user()
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.is_active=true)
$fn$;
create or replace function public.is_current_user_support_staff()
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(
  select 1 from public.profiles p
  where p.id=auth.uid() and p.is_active=true
    and p.role=any(array['admissions_officer','registrar','bursar','ict_admin','super_admin']::public.app_role[])
 )
$fn$;
revoke all on function public.is_active_institutional_user() from public, anon;
revoke all on function public.is_current_user_support_staff() from public, anon;
grant execute on function public.is_active_institutional_user() to authenticated;
grant execute on function public.is_current_user_support_staff() to authenticated;

create or replace function public.is_current_user_library_manager()
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.is_active=true
  and p.role=any(array['lecturer','registrar','ict_admin','super_admin']::public.app_role[]))
$fn$;
create or replace function public.is_current_user_library_admin()
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(select 1 from public.profiles p where p.id=auth.uid() and p.is_active=true
  and p.role=any(array['registrar','ict_admin','super_admin']::public.app_role[]))
$fn$;
revoke all on function public.is_current_user_library_manager() from public, anon;
revoke all on function public.is_current_user_library_admin() from public, anon;
grant execute on function public.is_current_user_library_manager() to authenticated;
grant execute on function public.is_current_user_library_admin() to authenticated;

alter table public.library_resources enable row level security;
drop policy if exists "read published institutional library" on public.library_resources;
create policy "read published institutional library" on public.library_resources
for select to authenticated using (
 status='published' and visibility='institution'
 and public.is_active_institutional_user()
);
create policy "read published course library" on public.library_resources
for select to authenticated using (status='published' and visibility='enrolled_course' and public.is_enrolled_student(course_id,session_id));
create policy "staff read library resources" on public.library_resources
for select to authenticated using (public.is_current_user_library_manager() or (course_id is not null and public.is_assigned_lecturer(course_id,session_id)));
create policy "staff insert library resources" on public.library_resources
for insert to authenticated with check (uploaded_by=auth.uid() and public.is_current_user_library_manager());
create policy "staff update library resources" on public.library_resources
for update to authenticated using (public.is_current_user_library_manager())
with check (public.is_current_user_library_manager());
create policy "staff delete library resources" on public.library_resources
for delete to authenticated using (public.is_current_user_library_admin());

create or replace function public.guard_library_resource_owner()
returns trigger language plpgsql security definer set search_path=public as $fn$
begin
 if new.uploaded_by is distinct from old.uploaded_by or new.created_at is distinct from old.created_at then
  raise exception 'Library resource uploader and creation time are immutable';
 end if;
 return new;
end $fn$;
drop trigger if exists guard_library_resource_owner on public.library_resources;
create trigger guard_library_resource_owner before update on public.library_resources
for each row execute function public.guard_library_resource_owner();

-- Private object storage for institutional library documents.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values(
 'institutional-library','institutional-library',false,52428800,
 array[
  'application/pdf','application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation'
 ]
)
on conflict(id) do update set
 public=false,
 file_size_limit=excluded.file_size_limit,
 allowed_mime_types=excluded.allowed_mime_types;

drop policy if exists "library members read private resources" on storage.objects;
create or replace function public.can_read_institutional_library_object(p_path text)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select exists(
  select 1 from public.library_resources r
  where r.storage_path=p_path and (
   public.is_current_user_library_manager()
   or (r.status='published' and r.visibility='institution' and public.is_active_institutional_user())
   or (r.status='published' and r.visibility='enrolled_course' and public.is_enrolled_student(r.course_id,r.session_id))
  )
 )
$fn$;
create or replace function public.can_upload_institutional_library_object(p_path text,p_owner uuid)
returns boolean language sql stable security definer set search_path=public
set row_security=off
as $fn$
 select p_owner=auth.uid()
  and split_part(p_path,'/',1)=auth.uid()::text
  and exists(
   select 1 from public.profiles p where p.id=auth.uid() and p.is_active=true
    and p.role=any(array['lecturer','registrar','ict_admin','super_admin']::public.app_role[])
  )
$fn$;
revoke all on function public.can_read_institutional_library_object(text) from public, anon;
revoke all on function public.can_upload_institutional_library_object(text,uuid) from public, anon;
grant execute on function public.can_read_institutional_library_object(text) to authenticated;
grant execute on function public.can_upload_institutional_library_object(text,uuid) to authenticated;

create policy "library members read private resources" on storage.objects
for select to authenticated using (
 bucket_id='institutional-library' and public.can_read_institutional_library_object(name)
);
drop policy if exists "library managers upload private resources" on storage.objects;
create or replace function public.guard_institutional_library_storage_upload()
returns trigger language plpgsql security definer set search_path=public
set row_security=off
as $fn$
begin
 if new.bucket_id='institutional-library'
    and not public.can_upload_institutional_library_object(new.name,new.owner_id) then
  raise exception 'Only active library managers may upload institutional resources to their own storage folder';
 end if;
 return new;
end $fn$;
drop trigger if exists guard_institutional_library_storage_upload on storage.objects;
create trigger guard_institutional_library_storage_upload before insert on storage.objects
for each row execute function public.guard_institutional_library_storage_upload();
revoke all on function public.guard_institutional_library_storage_upload() from public, anon;
grant execute on function public.guard_institutional_library_storage_upload() to authenticated;

create policy "library managers upload private resources" on storage.objects
for insert to authenticated with check (
 bucket_id='institutional-library'
 and owner_id=auth.uid()
 and (storage.foldername(name))[1]=auth.uid()::text
);
drop policy if exists "library managers delete private resources" on storage.objects;
create policy "library managers delete private resources" on storage.objects
for delete to authenticated using (
 bucket_id='institutional-library'
 and public.is_current_user_library_admin()
);

create table if not exists public.student_support_tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_number text unique,
  requester_id uuid not null references public.profiles(id),
  category text not null check(length(trim(category)) between 2 and 80),
  subject text not null check(length(trim(subject)) between 3 and 160),
  description text not null check(length(trim(description)) between 5 and 8000),
  status text not null default 'open' check(status in ('open','assigned','in_progress','waiting_for_student','resolved','closed')),
  priority text not null default 'normal' check(priority in ('low','normal','high')),
  assigned_to uuid references public.profiles(id),
  resolution_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.student_support_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.student_support_tickets(id) on delete cascade,
  author_id uuid not null references public.profiles(id),
  body text not null check(length(trim(body)) between 1 and 5000),
  internal_note boolean not null default false,
  created_at timestamptz not null default now()
);
create sequence if not exists public.student_support_ticket_number_seq;
create or replace function public.assign_support_ticket_number()
returns trigger language plpgsql set search_path=public as $$
begin
 if new.ticket_number is null then new.ticket_number:='IP-SUP-'||to_char(now(),'YYMM')||'-'||lpad(nextval('public.student_support_ticket_number_seq')::text,6,'0'); end if;
 return new;
end $$;
create trigger student_support_ticket_number before insert on public.student_support_tickets for each row execute function public.assign_support_ticket_number();
create or replace function public.guard_support_ticket_insert()
returns trigger language plpgsql security definer set search_path=public as $fn$
begin
 new.ticket_number:=null;
 if not public.is_current_user_support_staff() then
  new.status:='open';
  new.assigned_to:=null;
  new.resolution_note:=null;
 end if;
 return new;
end $fn$;

drop trigger if exists guard_support_ticket_insert on public.student_support_tickets;
create trigger guard_support_ticket_insert before insert on public.student_support_tickets
for each row execute function public.guard_support_ticket_insert();
alter table public.student_support_tickets enable row level security;
alter table public.student_support_messages enable row level security;
create policy "requesters read own tickets and support staff read queue" on public.student_support_tickets
for select to authenticated using (requester_id=auth.uid() or public.is_current_user_support_staff());
create policy "authenticated users open own support tickets" on public.student_support_tickets
for insert to authenticated with check (
 requester_id=auth.uid()
 and public.is_active_institutional_user()
);
create policy "requester and support staff update ticket" on public.student_support_tickets
for update to authenticated using (requester_id=auth.uid() or public.is_current_user_support_staff())
with check (requester_id=auth.uid() or public.is_current_user_support_staff());
create policy "ticket participants read messages" on public.student_support_messages
for select to authenticated using (exists(select 1 from public.student_support_tickets t where t.id=ticket_id and (t.requester_id=auth.uid() or public.is_current_user_support_staff())) and (not internal_note or public.is_current_user_support_staff()));
create policy "ticket participants add messages" on public.student_support_messages
for insert to authenticated with check (author_id=auth.uid() and not internal_note and exists(select 1 from public.student_support_tickets t where t.id=ticket_id and (t.requester_id=auth.uid() or public.is_current_user_support_staff())));
create index if not exists idx_support_tickets_requester on public.student_support_tickets(requester_id,created_at desc);
create index if not exists idx_support_tickets_queue on public.student_support_tickets(status,priority,created_at);
drop trigger if exists exam_assessments_updated_at on public.exam_assessments;
create trigger exam_assessments_updated_at before update on public.exam_assessments for each row execute function public.set_updated_at();
drop trigger if exists course_discussions_updated_at on public.course_discussions;
create trigger course_discussions_updated_at before update on public.course_discussions for each row execute function public.set_updated_at();
drop trigger if exists library_resources_updated_at on public.library_resources;
create trigger library_resources_updated_at before update on public.library_resources for each row execute function public.set_updated_at();
drop trigger if exists student_support_tickets_updated_at on public.student_support_tickets;
create trigger student_support_tickets_updated_at before update on public.student_support_tickets for each row execute function public.set_updated_at();

-- Preserve published assessments and all assessment history from destructive deletion.
create or replace function public.guard_exam_assessment_delete()
returns trigger language plpgsql security definer set search_path=public as $fn$
begin
 if old.status<>'draft' or exists(select 1 from public.exam_attempts where assessment_id=old.id) then
  raise exception 'Only unused draft assessments may be deleted; close published assessments instead';
 end if;
 return old;
end $fn$;
drop trigger if exists guard_exam_assessment_delete on public.exam_assessments;
create trigger guard_exam_assessment_delete before delete on public.exam_assessments
for each row execute function public.guard_exam_assessment_delete();

-- Assessment authorship is set by the authenticated creator and cannot be reassigned.
create or replace function public.guard_exam_assessment_creator()
returns trigger language plpgsql security definer set search_path=public as $fn$
begin
 if new.created_by is distinct from old.created_by then
  raise exception 'Assessment creator cannot be changed';
 end if;
 return new;
end $fn$;

drop trigger if exists guard_exam_assessment_creator on public.exam_assessments;
create trigger guard_exam_assessment_creator before update on public.exam_assessments
for each row execute function public.guard_exam_assessment_creator();

-- A published assessment must contain a complete, non-empty question set.
create or replace function public.guard_exam_assessment_publish()
returns trigger language plpgsql security definer set search_path=public as $fn$
begin
 if tg_op='INSERT' then
  if new.status='published' then
   raise exception 'Create assessments as drafts and publish after adding questions';
  end if;
  return new;
 end if;
 if new.status='published' and old.status is distinct from 'published'
    and not exists(select 1 from public.exam_questions where assessment_id=new.id) then
  raise exception 'Add at least one question before publishing an assessment';
 end if;
 if old.status='published' and new.status='draft'
    and exists(select 1 from public.exam_attempts where assessment_id=old.id) then
  raise exception 'An assessment with attempts cannot be returned to draft';
 end if;
 return new;
end $fn$;

drop trigger if exists guard_exam_assessment_publish on public.exam_assessments;
create trigger guard_exam_assessment_publish before insert or update of status on public.exam_assessments
for each row execute function public.guard_exam_assessment_publish();

-- Freeze question content once an assessment is published or has any attempt.
create or replace function public.guard_exam_question_changes()
returns trigger language plpgsql security definer set search_path=public as $fn$
declare v_assessment uuid; v_status text;
begin
 if tg_op='DELETE' and pg_trigger_depth()>1 then return old; end if;
 if tg_op='UPDATE' and new.assessment_id is distinct from old.assessment_id then
   raise exception 'A question cannot be moved to another assessment';
 end if;
 v_assessment:=case when tg_op='DELETE' then old.assessment_id else new.assessment_id end;
 select status into v_status from public.exam_assessments where id=v_assessment;
 if v_status is distinct from 'draft' then
   raise exception 'Questions can only be changed while the assessment is a draft';
 end if;
 if exists(select 1 from public.exam_attempts where assessment_id=v_assessment) then
   raise exception 'Questions cannot change after an examination attempt has started';
 end if;
 if tg_op='INSERT' then
  if (select count(*) from public.exam_questions where assessment_id=v_assessment)>=200 then
   raise exception 'An assessment cannot contain more than 200 questions';
  end if;
  if new.sort_order=0 then
   select coalesce(max(sort_order)+1,0) into new.sort_order from public.exam_questions where assessment_id=v_assessment;
  end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end $fn$;

drop trigger if exists guard_exam_question_changes on public.exam_questions;
create trigger guard_exam_question_changes before insert or update or delete on public.exam_questions
for each row execute function public.guard_exam_question_changes();

-- Only authenticated users may invoke privileged examination RPCs.
revoke all on function public.start_exam_attempt(uuid) from public, anon;
revoke all on function public.get_exam_attempt_questions(uuid) from public, anon;
revoke all on function public.save_exam_attempt_answers(uuid,jsonb) from public, anon;
revoke all on function public.submit_exam_attempt(uuid,jsonb) from public, anon;
grant execute on function public.start_exam_attempt(uuid) to authenticated;
grant execute on function public.get_exam_attempt_questions(uuid) to authenticated;
grant execute on function public.save_exam_attempt_answers(uuid,jsonb) to authenticated;
grant execute on function public.submit_exam_attempt(uuid,jsonb) to authenticated;

-- Keep discussion ownership and course scope immutable for ordinary authors.
create or replace function public.guard_course_discussion_update()
returns trigger language plpgsql security definer set search_path=public as $fn$
begin
 if old.author_id=auth.uid() and not public.has_any_role(array['lecturer','registrar','super_admin']::public.app_role[]) then
   if new.author_id is distinct from old.author_id or new.course_id is distinct from old.course_id
      or new.session_id is distinct from old.session_id or new.status is distinct from old.status then
     raise exception 'Authors may edit discussion text but cannot move, reassign or moderate a thread';
   end if;
 end if;
 return new;
end $fn$;

drop trigger if exists guard_course_discussion_update on public.course_discussions;
create trigger guard_course_discussion_update before update on public.course_discussions
for each row execute function public.guard_course_discussion_update();

-- External institutional resources must use encrypted HTTPS links.
alter table public.library_resources drop constraint if exists library_resources_external_url_check;
alter table public.library_resources add constraint library_resources_external_url_check
check(external_url is null or external_url ~ '^https://');

-- Prevent students from changing workflow state or assigning support cases to themselves.
create or replace function public.guard_support_ticket_update()
returns trigger language plpgsql security definer set search_path=public as $$
begin
 if old.requester_id=auth.uid() and not public.is_current_user_support_staff() then
   if new.status is distinct from old.status or new.priority is distinct from old.priority
      or new.assigned_to is distinct from old.assigned_to or new.resolution_note is distinct from old.resolution_note
      or new.ticket_number is distinct from old.ticket_number or new.requester_id is distinct from old.requester_id
      or new.category is distinct from old.category or new.subject is distinct from old.subject
      or new.description is distinct from old.description or new.created_at is distinct from old.created_at then
     raise exception 'Requesters may add messages but cannot edit ticket identity or workflow fields';
   end if;
 end if;
 return new;
end $$;
drop trigger if exists guard_support_ticket_update on public.student_support_tickets;
create trigger guard_support_ticket_update before update on public.student_support_tickets
for each row execute function public.guard_support_ticket_update();
create policy "support staff add internal notes" on public.student_support_messages
for insert to authenticated with check (
  author_id=auth.uid() and internal_note=true
  and public.is_current_user_support_staff()
);
-- Attempt and response read policies above use non-recursive SECURITY DEFINER scope helpers.
-- Keep an audit trail for institutional content and support workflows.
do $$ declare t text; begin
 foreach t in array array['exam_assessments','exam_questions','exam_attempts','exam_responses','course_discussions','course_discussion_replies','library_resources','student_support_tickets','student_support_messages'] loop
   execute format('drop trigger if exists %I_audit on public.%I',t,t);
   execute format('create trigger %I_audit after insert or update or delete on public.%I for each row execute function public.audit_row_change()',t,t);
 end loop;
end $$;

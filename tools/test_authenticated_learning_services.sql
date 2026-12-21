-- Structural and privilege regression checks for authenticated learning services.
-- Run only after the complete migration chain in the disposable CI database.
do $$
declare
  v_name text;
  v_enabled boolean;
  v_def text;
begin
  foreach v_name in array array[
    'exam_assessments','exam_questions','exam_attempts','exam_responses',
    'course_discussions','course_discussion_replies','library_resources',
    'student_support_tickets','student_support_messages'
  ] loop
    select c.relrowsecurity into v_enabled
    from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relname=v_name;
    if v_enabled is distinct from true then
      raise exception 'RLS is not enabled on public.%',v_name;
    end if;
  end loop;

  if has_function_privilege('anon','public.start_exam_attempt(uuid)','EXECUTE')
     or has_function_privilege('anon','public.get_exam_attempt_questions(uuid)','EXECUTE')
     or has_function_privilege('anon','public.save_exam_attempt_answers(uuid,jsonb)','EXECUTE')
     or has_function_privilege('anon','public.submit_exam_attempt(uuid,jsonb)','EXECUTE') then
    raise exception 'Anonymous role can execute an examination RPC';
  end if;
  if not has_function_privilege('authenticated','public.start_exam_attempt(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.get_exam_attempt_questions(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.save_exam_attempt_answers(uuid,jsonb)','EXECUTE')
     or not has_function_privilege('authenticated','public.submit_exam_attempt(uuid,jsonb)','EXECUTE') then
    raise exception 'Authenticated role is missing examination RPC execution';
  end if;

  if has_function_privilege('anon','public.is_current_user_student_record(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.is_current_user_student_record(uuid)','EXECUTE')
     or has_function_privilege('anon','public.is_assigned_lecturer_for_exam_attempt(uuid)','EXECUTE') then
    raise exception 'Examination RLS helper permissions are not restricted correctly';
  end if;

  if has_function_privilege('anon','public.is_active_institutional_user()','EXECUTE')
     or not has_function_privilege('authenticated','public.is_active_institutional_user()','EXECUTE')
     or has_function_privilege('anon','public.is_current_user_support_staff()','EXECUTE')
     or not has_function_privilege('authenticated','public.is_current_user_support_staff()','EXECUTE')
     or has_function_privilege('anon','public.is_current_user_library_manager()','EXECUTE')
     or not has_function_privilege('authenticated','public.is_current_user_library_manager()','EXECUTE') then
    raise exception 'Active-profile and staff-scope helper permissions are not restricted correctly';
  end if;

  if has_function_privilege('anon','public.can_read_institutional_library_object(text)','EXECUTE')
     or not has_function_privilege('authenticated','public.can_read_institutional_library_object(text)','EXECUTE')
 then
    raise exception 'Private library storage helper permissions are not restricted correctly';
  end if;

  if has_function_privilege('anon','public.is_current_user_student_records_staff()','EXECUTE')
     or not has_function_privilege('authenticated','public.is_current_user_student_records_staff()','EXECUTE')
     or has_function_privilege('anon','public.is_current_user_registry_admin()','EXECUTE')
     or not has_function_privilege('authenticated','public.is_current_user_registry_admin()','EXECUTE') then
    raise exception 'Student-record RLS helper permissions are not restricted correctly';
  end if;

  if exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='exam_questions'
      and cmd in ('SELECT','ALL') and 'authenticated'=any(roles)
      and (qual is null or (position('is_assigned_lecturer' in qual)=0 and position('has_any_role' in qual)=0))
  ) then
    raise exception 'An unrestricted examination question policy could expose answer keys';
  end if;

  select qual into v_def from pg_policies
  where schemaname='public' and tablename='exam_responses'
    and policyname='assigned staff read exam responses' and cmd='SELECT';
  if v_def is null or position('student_records' in v_def)>0 then
    raise exception 'Students must not read scoring columns from exam response records';
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='exam_assessments'
      and policyname='assigned teaching staff create assessments'
      and position('created_by' in with_check)>0
  ) then
    raise exception 'Assessment creator ownership is not enforced on insert';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.exam_questions'::regclass
      and conname='exam_questions_correct_option_range_check'
  ) then
    raise exception 'Correct answer index is not bounded by option count';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='library_resources'
      and policyname='read published institutional library' and cmd='SELECT'
  ) then
    raise exception 'Published institutional library read policy is missing';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='student_support_messages'
      and policyname='support staff add internal notes' and cmd='INSERT'
  ) then
    raise exception 'Staff-only internal support note policy is missing';
  end if;

  if not exists(select 1 from storage.buckets where id='institutional-library' and public=false and file_size_limit=52428800) then
    raise exception 'Private institutional library storage bucket is missing or incorrectly public';
  end if;

  if not exists(select 1 from storage.buckets where id='course-assignment-submissions' and public=false and file_size_limit=26214400) then
    raise exception 'Private assignment submission bucket is missing or incorrectly configured';
  end if;
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='students upload enrolled assignment work' and cmd='INSERT')
     or not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='students and assigned staff read submitted assignment files' and cmd='SELECT') then
    raise exception 'Assignment storage access policies are missing';
  end if;
  if has_function_privilege('anon','public.can_upload_assignment_file(text)','EXECUTE')
     or not has_function_privilege('authenticated','public.can_upload_assignment_file(text)','EXECUTE')
     or has_function_privilege('anon','public.can_read_assignment_submission_file(text)','EXECUTE')
     or not has_function_privilege('authenticated','public.can_read_assignment_submission_file(text)','EXECUTE') then
    raise exception 'Assignment storage helper permissions are not restricted correctly';
  end if;
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='library members read private resources') then
    raise exception 'Private library storage read policy is missing';
  end if;

  if exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and cmd in ('INSERT','ALL') and coalesce(with_check,'') ilike '%institutional-library%') then
    raise exception 'Direct browser storage uploads must remain disabled until a trusted upload service is activated';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.library_resources'::regclass
      and tgname='guard_library_resource_owner' and not tgisinternal
  ) then
    raise exception 'Library resource attribution guard is missing';
  end if;


  select pg_get_functiondef('public.start_exam_attempt(uuid)'::regprocedure) into v_def;
  if position('pg_advisory_xact_lock' in v_def)=0
     or position('hashtextextended(v_student::text, 0)' in v_def)=0
     or position('Another examination attempt is already in progress' in v_def)=0 then
    raise exception 'Per-student active examination concurrency guard is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.exam_questions'::regclass
      and tgname='guard_exam_question_changes' and not tgisinternal
  ) then
    raise exception 'Published examination question freeze trigger is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.student_support_tickets'::regclass
      and tgname='guard_support_ticket_update' and not tgisinternal
  ) then
    raise exception 'Support workflow ownership guard is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.student_support_tickets'::regclass
      and tgname='guard_support_ticket_insert' and not tgisinternal
  ) then
    raise exception 'Support ticket creation guard is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.exam_assessments'::regclass
      and tgname='guard_exam_assessment_publish' and not tgisinternal
  ) then
    raise exception 'Assessment publication completeness guard is missing';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.exam_assessments'::regclass
      and tgname='guard_exam_assessment_delete' and not tgisinternal
  ) then
    raise exception 'Published assessment deletion guard is missing';
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='course_discussion_replies'
      and policyname='teaching staff moderate discussion replies' and cmd='UPDATE'
  ) then
    raise exception 'Teaching staff reply moderation policy is missing';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.library_resources'::regclass
      and conname='library_resources_external_url_check'
  ) then
    raise exception 'HTTPS-only library URL constraint is missing';
  end if;

  raise notice 'Authenticated learning services schema, RLS, RPC grants and critical guards passed.';
end $$;


-- End-to-end RLS and RPC smoke test using synthetic identities in the disposable CI database.
-- Everything is rolled back; no real institutional data is touched.
begin;
insert into auth.users(id,email) values
 ('10000000-0000-4000-8000-000000000001','ci-student@example.invalid'),
 ('20000000-0000-4000-8000-000000000002','ci-lecturer@example.invalid'),
 ('30000000-0000-4000-8000-000000000003','ci-registrar@example.invalid');
alter table public.profiles disable trigger protect_profile_privileges;
insert into public.profiles(id,email,full_name,role,is_active) values
 ('10000000-0000-4000-8000-000000000001','ci-student@example.invalid','CI Student','student',true),
 ('20000000-0000-4000-8000-000000000002','ci-lecturer@example.invalid','CI Lecturer','lecturer',true),
 ('30000000-0000-4000-8000-000000000003','ci-registrar@example.invalid','CI Registrar','registrar',true)
on conflict(id) do update set email=excluded.email,full_name=excluded.full_name,role=excluded.role,is_active=true;
alter table public.profiles enable trigger protect_profile_privileges;
insert into public.programmes(id,code,title,award_level)
values('40000000-0000-4000-8000-000000000004','CI-ND','CI Test Programme','ND');
insert into public.academic_sessions(id,name,is_current)
values('50000000-0000-4000-8000-000000000005','CI Test Session',true);
insert into public.courses(id,code,title,programme_id,level,semester,credit_units,is_active)
values('60000000-0000-4000-8000-000000000006','CI-101','CI Test Course','40000000-0000-4000-8000-000000000004','ND1','First',2,true);
insert into public.student_records(id,user_id,matric_number,programme_id,entry_session,current_level,academic_status)
values('70000000-0000-4000-8000-000000000007','10000000-0000-4000-8000-000000000001','CI/ND/0001','40000000-0000-4000-8000-000000000004','CI Test Session','ND1','active');
insert into public.course_enrollments(student_id,course_id,session_id,status)
values('70000000-0000-4000-8000-000000000007','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','registered');
insert into public.lecturer_course_assignments(lecturer_id,course_id,session_id,assigned_by)
values('20000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','30000000-0000-4000-8000-000000000003');
insert into public.exam_assessments(id,course_id,session_id,title,instructions,duration_minutes,attempt_limit,pass_mark,status,created_by)
values('80000000-0000-4000-8000-000000000008','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','CI Secure Exam','Answer the test question.',15,1,50,'draft','20000000-0000-4000-8000-000000000002');
insert into public.exam_questions(id,assessment_id,prompt,options,correct_option,points,sort_order)
values('90000000-0000-4000-8000-000000000009','80000000-0000-4000-8000-000000000008','Which option is correct?','["Incorrect","Correct"]'::jsonb,1,2,0);
insert into public.exam_assessments(id,course_id,session_id,title,instructions,duration_minutes,attempt_limit,pass_mark,status,created_by)
values('81000000-0000-4000-8000-000000000018','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','CI Second Exam','Second active-attempt guard test.',15,2,50,'draft','20000000-0000-4000-8000-000000000002');
insert into public.exam_questions(id,assessment_id,prompt,options,correct_option,points,sort_order)
values('91000000-0000-4000-8000-000000000019','81000000-0000-4000-8000-000000000018','Second test question?','["A","B"]'::jsonb,0,1,0);
update public.exam_assessments set status='published' where id in ('80000000-0000-4000-8000-000000000008','81000000-0000-4000-8000-000000000018');

set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
do $test$
declare
 v_attempt uuid;
 v_payload jsonb;
 v_result jsonb;
 v_ticket uuid;
 v_count integer;
 v_blocked boolean;
begin
 if (select count(*) from public.exam_questions)<>0 then
  raise exception 'Student can directly read examination answer-key rows';
 end if;
 v_attempt:=public.start_exam_attempt('80000000-0000-4000-8000-000000000008');
 v_blocked:=false;
 begin
  perform public.start_exam_attempt('81000000-0000-4000-8000-000000000018');
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Student was able to start two simultaneous examinations'; end if;
 v_payload:=public.get_exam_attempt_questions(v_attempt);
 if jsonb_array_length(v_payload)<>1 or v_payload::text like '%correct_option%' then
  raise exception 'Exam question RPC returned answer-key data or an incorrect question set';
 end if;
 v_result:=public.save_exam_attempt_answers(v_attempt,jsonb_build_array(jsonb_build_object('question_id','90000000-0000-4000-8000-000000000009','selected_option',1)));
 if v_result->>'status'<>'saved' or (v_result->>'saved_count')::integer<>1 then
  raise exception 'Secure answer autosave did not persist the selected answer';
 end if;
 v_payload:=public.get_exam_attempt_questions(v_attempt);
 if (v_payload->0->>'selected_option')::integer<>1 then
  raise exception 'Saved answer was not restored for attempt resume';
 end if;
 if (select count(*) from public.exam_responses)<>0 then
  raise exception 'Student can directly read confidential examination scoring responses';
 end if;
 v_result:=public.submit_exam_attempt(v_attempt,jsonb_build_array(jsonb_build_object('question_id','90000000-0000-4000-8000-000000000009','selected_option',1)));
 if (v_result->>'score')::numeric<>2 or (v_result->>'total_points')::numeric<>2 then
  raise exception 'Server-side examination scoring returned an incorrect result';
 end if;
 v_blocked:=false;
 begin
  perform public.start_exam_attempt('80000000-0000-4000-8000-000000000008');
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Examination attempt limit was not enforced'; end if;

 insert into public.student_support_tickets(
  id,requester_id,ticket_number,category,subject,description,status,priority,assigned_to,resolution_note
 ) values(
  'a0000000-0000-4000-8000-00000000000a','10000000-0000-4000-8000-000000000001',
  'FORGED-CI-TICKET','Academic guidance','CI support test','Synthetic support case for RLS test',
  'resolved','high','30000000-0000-4000-8000-000000000003','forged resolution'
 ) returning id into v_ticket;
 if (select status from public.student_support_tickets where id=v_ticket)<>'open'
    or (select assigned_to from public.student_support_tickets where id=v_ticket) is not null
    or (select resolution_note from public.student_support_tickets where id=v_ticket) is not null
    or (select ticket_number from public.student_support_tickets where id=v_ticket)='FORGED-CI-TICKET' then
  raise exception 'Student ticket creation was able to forge staff workflow fields';
 end if;
 v_blocked:=false;
 begin
  update public.student_support_tickets set status='resolved' where id=v_ticket;
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Student was able to change support ticket workflow status'; end if;
 v_blocked:=false;
 begin
  insert into public.student_support_messages(ticket_id,author_id,body,internal_note)
  values(v_ticket,'10000000-0000-4000-8000-000000000001','Attempted private note',true);
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Student was able to create a staff-only internal note'; end if;

 insert into public.course_discussions(id,course_id,session_id,author_id,title,body,status)
 values('f0000000-0000-4000-8000-00000000000f','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001','CI Forum Thread','Synthetic shared discussion','published');
 insert into public.course_discussion_replies(id,discussion_id,author_id,body,status)
 values('f1000000-0000-4000-8000-000000000010','f0000000-0000-4000-8000-00000000000f','10000000-0000-4000-8000-000000000001','Synthetic reply','published');
 if (select count(*) from public.course_discussions where id='f0000000-0000-4000-8000-00000000000f')<>1
    or (select count(*) from public.course_discussion_replies where id='f1000000-0000-4000-8000-000000000010')<>1 then
  raise exception 'Enrolled student cannot create or read a shared course discussion';
 end if;
 v_blocked:=false;
 begin
  update public.course_discussions set status='hidden' where id='f0000000-0000-4000-8000-00000000000f';
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Discussion author was able to moderate their own thread'; end if;
 update public.course_discussion_replies set status='hidden' where id='f1000000-0000-4000-8000-000000000010';
 if (select status from public.course_discussion_replies where id='f1000000-0000-4000-8000-000000000010')<>'published' then
  raise exception 'Student was able to moderate a discussion reply';
 end if;
end $test$;

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
do $test$
declare
 v_blocked boolean;
begin
 if (select count(*) from public.exam_questions where assessment_id='80000000-0000-4000-8000-000000000008')<>1
    or (select count(*) from public.exam_responses)<>1 then
  raise exception 'Assigned lecturer cannot review examination questions and responses';
 end if;
 v_blocked:=false;
 begin
  update public.exam_questions set prompt='Changed after publication'
  where id='90000000-0000-4000-8000-000000000009';
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Published exam question content was editable'; end if;
 v_blocked:=false;
 begin
  delete from public.exam_assessments where id='80000000-0000-4000-8000-000000000008';
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Published assessment history could be deleted'; end if;
 v_blocked:=false;
 begin
  insert into public.exam_assessments(id,course_id,session_id,title,duration_minutes,attempt_limit,pass_mark,status,created_by)
  values('d0000000-0000-4000-8000-00000000000d','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','CI Direct Publish',10,1,50,'published',auth.uid());
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'An assessment could be inserted directly as published'; end if;
 v_blocked:=false;
 begin
  insert into public.exam_assessments(id,course_id,session_id,title,duration_minutes,attempt_limit,pass_mark,status,created_by)
  values('e0000000-0000-4000-8000-00000000000e','60000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','CI Spoof Creator',10,1,50,'draft','10000000-0000-4000-8000-000000000001');
 exception when others then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'A lecturer could forge an assessment creator identity'; end if;
 update public.course_discussions set status='hidden' where id='f0000000-0000-4000-8000-00000000000f';
 update public.course_discussion_replies set status='hidden' where id='f1000000-0000-4000-8000-000000000010';
 if (select count(*) from public.course_discussions where id='f0000000-0000-4000-8000-00000000000f')<>1
    or (select status from public.course_discussion_replies where id='f1000000-0000-4000-8000-000000000010')<>'hidden' then
  raise exception 'Assigned lecturer cannot moderate a course thread and reply';
 end if;
end $test$;

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','30000000-0000-4000-8000-000000000003',true);
do $test$
declare v_ticket uuid; v_probe integer;
begin
 if not public.is_current_user_library_manager() then raise exception 'CI registrar was not recognised as a library manager'; end if;
 select id into v_ticket from public.student_support_tickets where subject='CI support test';
 update public.student_support_tickets set status='in_progress',assigned_to=auth.uid(),resolution_note='Assigned by CI registrar' where id=v_ticket;
 insert into public.student_support_messages(ticket_id,author_id,body,internal_note)
 values(v_ticket,auth.uid(),'CI internal note',true);
 insert into public.library_resources(id,title,description,resource_type,category,external_url,storage_path,visibility,status,uploaded_by)
 values('b0000000-0000-4000-8000-00000000000b','CI Published Library File','Private test file','document','general',null,'30000000-0000-4000-8000-000000000003/ci-test.pdf','institution','draft',auth.uid());
 update public.library_resources set status='published' where id='b0000000-0000-4000-8000-00000000000b';
 insert into public.library_resources(id,title,description,resource_type,category,visibility,status,uploaded_by)
 values('c0000000-0000-4000-8000-00000000000c','CI Staff Only Resource','Not for students','link','general','staff','published',auth.uid());
 if (select count(*) from public.student_support_messages where ticket_id=v_ticket and internal_note)<>1 then
  raise exception 'Support staff cannot create or read internal notes';
 end if;
end $test$;

reset role;
insert into storage.objects(bucket_id,name,owner_id)
values('institutional-library','30000000-0000-4000-8000-000000000003/ci-test.pdf','30000000-0000-4000-8000-000000000003');
set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
do $test$
declare
 v_ticket uuid;
begin
 if (select count(*) from public.library_resources where id='b0000000-0000-4000-8000-00000000000b')<>1 then
  raise exception 'Active student cannot read published institutional library resource';
 end if;
 if (select count(*) from public.library_resources where id='c0000000-0000-4000-8000-00000000000c')<>0 then
  raise exception 'Student can read staff-only library resource';
 end if;
 if (select count(*) from storage.objects where bucket_id='institutional-library' and name='30000000-0000-4000-8000-000000000003/ci-test.pdf')<>1 then
  raise exception 'Student cannot read the published institutional library file';
 end if;
 select id into v_ticket from public.student_support_tickets where subject='CI support test';
 if (select count(*) from public.student_support_messages where ticket_id=v_ticket and internal_note)<>0 then
  raise exception 'Student can read staff-only internal support notes';
 end if;
 if (select count(*) from public.course_discussions where id='f0000000-0000-4000-8000-00000000000f')<>0
    or (select count(*) from public.course_discussion_replies where id='f1000000-0000-4000-8000-000000000010')<>0 then
  raise exception 'Student can read a hidden discussion thread or reply';
 end if;
end $test$;
reset role;
rollback;

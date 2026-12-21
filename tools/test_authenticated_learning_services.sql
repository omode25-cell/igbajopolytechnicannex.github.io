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
  if not exists(select 1 from pg_policies where schemaname='storage' and tablename='objects' and policyname='library members read private resources') then
    raise exception 'Private library storage read policy is missing';
  end if;

  select pg_get_functiondef('public.start_exam_attempt(uuid)'::regprocedure) into v_def;
  if position('pg_advisory_xact_lock' in v_def)=0 then
    raise exception 'Examination attempt concurrency lock is missing';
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

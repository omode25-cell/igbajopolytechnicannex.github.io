(()=>{"use strict";
const $=id=>document.getElementById(id),show=(id,on)=>{const node=$(id);node.hidden=!on;node.classList.toggle("hidden",!on);},say=(id,s)=>$(id).textContent=s;
let role="",courses=[],attemptId=null,questions=[],attemptTimer=null,answerSaveTimer=null,answerSaveInFlight=Promise.resolve(),attemptSubmissionInFlight=false,supportSearchTimer=null,assessmentRows=[],editingQuestionId=null,supportQueueRows=[],supportQueueOffset=0,supportQueueHasMore=false,libraryOffset=0,libraryHasMore=false;
const staffRoles=["admissions_officer","registrar","bursar","ict_admin","super_admin"];
const student=()=>role==="student",lecturer=()=>role==="lecturer"||role==="super_admin",support=()=>staffRoles.includes(role),moderator=()=>lecturer()||["registrar"].includes(role),libraryManager=()=>["lecturer","registrar","ict_admin","super_admin"].includes(role);
const checked=async p=>{const r=await p;if(r&&r.error)throw r.error;return r&&Object.prototype.hasOwnProperty.call(r,"data")?r.data:r;};
const msg=(s,k)=>{say("alsStatus",s);$("alsStatus").className="notice "+(k||"");};
const el=(tag,cls,txt)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(txt!==undefined)n.textContent=txt;return n;};
const btn=(txt,fn,cls)=>{const b=el("button",cls||"",txt);b.type="button";b.addEventListener("click",fn);return b;};
const card=(title,body)=>{const n=el("article","als-item");n.append(el("h4","",title),el("p","",body));return n;};
const fill=(id,items,label)=>{const s=$(id);s.replaceChildren(new Option(label,""));items.forEach(x=>s.add(new Option(x.label,x.value)));};
function setLoginEnabled(enabled){$("alsLogin").querySelectorAll("input,button").forEach(control=>{control.disabled=!enabled;});}
async function init(){
 const r=await IgbajoBackend.readiness();
 if(!r.configured){setLoginEnabled(false);msg("Supabase is not configured. The authenticated services are unavailable; Learning Hub preview data remains separate.");return;}
 if(!r.database){setLoginEnabled(false);msg(r.message,"error");return;}
 setLoginEnabled(true);
 msg(r.message);
 const session=await IgbajoBackend.getSession();
 if(session.error)throw session.error;
 if(session.data?.session)await activateWorkspace();
}
async function activateWorkspace(){
 const p=await checked(IgbajoBackend.getMyProfile());
 if(!p?.is_active)throw Error("Your institutional profile is inactive. Contact ICT.");
 role=p.role;
 if(!student()&&!lecturer()&&!support())throw Error("Your institutional role does not have access to these learning services.");
 $("alsName").textContent=p.full_name||p.email;
 $("alsRole").textContent="Role: "+role;
 show("alsAuth",false);show("alsWorkspace",true);show("alsSignout",true);
 show("alsLibraryCreate",libraryManager());show("alsDiscussionCreate",student()||lecturer());
 msg("Signed in. Database row-level security remains the authority for every operation.","success");
 await loadCourses();tab(student()||lecturer()?"exams":"support");
}
async function loadCourses(){if(student()){const s=await checked(IgbajoBackend.getMyStudentRecord());if(!s)throw Error("No active student record is linked to this account.");const rows=await checked(IgbajoBackend.getMyCourseContexts());courses=rows.map(x=>({value:x.course_id+"|"+x.session_id,label:(x.courses?.code||"Course")+" · "+(x.courses?.title||"")}));}else if(["registrar","ict_admin","super_admin"].includes(role)){const [rows,session]=await Promise.all([checked(IgbajoBackend.listInstitutionalCourses()),checked(IgbajoBackend.getCurrentAcademicSession())]);if(!session?.id){courses=[];msg("No current academic session is configured. Course-based authoring is unavailable until Registry sets one.","error");}else courses=rows.map(x=>({value:x.id+"|"+session.id,label:(x.code||"Course")+" · "+(x.title||"")}));}else if(lecturer()){const rows=await checked(IgbajoBackend.listMyAssignedCourses());courses=rows.map(x=>({value:x.course_id+"|"+x.session_id,label:(x.courses?.code||"Course")+" · "+(x.courses?.title||"")}));}fill("alsDiscussionCourse",courses,"Choose course");fill("alsExamCourse",courses,"Choose course");fill("alsResourceCourse",courses,"Choose assigned course");}
function tab(name){if(attemptId&&name!=="exams"&&!confirm("An examination is in progress. Your saved answers remain stored, but the examination timer continues. Leave the examination view?"))return;document.querySelectorAll(".als-tabs button").forEach(b=>b.classList.toggle("active",b.dataset.tab===name));document.querySelectorAll(".als-panel").forEach(p=>p.hidden=p.id!=="als-"+name);({exams:loadExams,discussions:loadDiscussions,library:loadLibrary,support:loadSupport}[name]||(()=>{}))().catch(e=>msg(e.message,"error"));}
async function loadExams(){
 show("alsStudentExams",student());show("alsLecturerExams",lecturer());
 if(student()){
  const [available,history]=await Promise.all([checked(IgbajoBackend.listMyExamAssessments()),checked(IgbajoBackend.listMyExamAttempts())]);
  $("alsAssessmentList").replaceChildren();
  const activeAttempt=history.find(x=>x.status==="in_progress"&&new Date(x.expires_at).getTime()>Date.now());
  if(activeAttempt)$("alsAssessmentList").append(el("p","als-feedback","You have an examination in progress. Resume it from your history before starting another."));
  available.forEach(a=>{const c=card(a.title,(a.courses?.code||"Course")+" · "+a.duration_minutes+" minutes · "+(a.instructions||""));const startButton=btn("Start examination",()=>start(a).catch(e=>msg(e.message,"error")));startButton.disabled=Boolean(activeAttempt);if(activeAttempt)startButton.title="Resume your active examination first.";c.append(startButton);$("alsAssessmentList").append(c);});
  if(!available.length)$("alsAssessmentList").append(el("p","muted","No published assessments are available for your enrolled courses."));
  $("alsAttemptHistory").replaceChildren();
  history.forEach(x=>{const c=card(x.exam_assessments?.title||"Assessment",x.status+" · "+(x.submitted_at?new Date(x.submitted_at).toLocaleString():"Started "+new Date(x.started_at).toLocaleString())+" · Score "+(x.score??"—")+"/"+(x.total_points??"—"));if(x.status==="in_progress")c.append(btn("Resume attempt",()=>resumeAttempt(x).catch(e=>msg(e.message,"error"))));$("alsAttemptHistory").append(c);});
  if(!history.length)$("alsAttemptHistory").append(el("p","muted","No examination attempts yet."));
 }
 if(lecturer()){
  assessmentRows=await checked(IgbajoBackend.listTeachingExamAssessments());
  fill("alsManageAssessment",assessmentRows.map(x=>({value:x.id,label:x.title+" · "+x.status})),"Choose assessment");
  $("alsQuestionBank").replaceChildren();$("alsQuestionForm").querySelectorAll("input,textarea,button").forEach(x=>{if(x.id!=="alsCancelQuestionEdit")x.disabled=true;});show("alsPublishAssessment",false);
 }
}
async function start(a){
 if(attemptId)throw Error("Finish or submit your current examination before starting another.");
 if(!confirm("Start this timed examination now? The server enforces the attempt limit and expiry."))return;
 const id=await checked(IgbajoBackend.startExamAttempt(a.id));
 const details=await checked(IgbajoBackend.getExamAttemptDetails(id));
 if(!details?.expires_at)throw Error("The server did not return the examination expiry time. You can resume this attempt from your history.");
 await openAttempt(id,a.title,a.instructions,new Date(details.expires_at).getTime());
}
async function resumeAttempt(a){
 if(attemptId&&attemptId!==a.id)throw Error("Another examination attempt is already open. Submit it before switching attempts.");
 if(a.expires_at&&new Date(a.expires_at).getTime()<=Date.now()){say("alsAttemptMessage","This attempt has expired. Refresh your examination history.");return;}
 await openAttempt(a.id,a.exam_assessments?.title||"Examination attempt",a.exam_assessments?.instructions||"",new Date(a.expires_at).getTime());
}
async function openAttempt(id,title,instructions,expiresAt){
 attemptId=id;questions=await checked(IgbajoBackend.getExamAttemptQuestions(id));
 if(!Array.isArray(questions))throw Error("The examination attempt is no longer available.");
 $("alsAttemptForm").querySelector("button[type=submit]").disabled=false;
 say("alsAttemptTitle",title);say("alsAttemptInstructions",instructions||"");
 const host=$("alsQuestions");host.replaceChildren();
 questions.forEach((q,i)=>{const fs=el("fieldset","als-question");fs.append(el("legend","",(i+1)+". "+q.prompt+" ("+q.points+" points)"));q.options.forEach((v,j)=>{const l=el("label","als-option"),r=el("input");r.type="radio";r.name="q_"+q.id;r.value=String(j);r.checked=q.selected_option!==null&&q.selected_option!==undefined&&Number(q.selected_option)===j;l.append(r,el("span","",String(v)));fs.append(l);});host.append(fs);});
 host.onchange=()=>{if(answerSaveTimer)clearTimeout(answerSaveTimer);answerSaveTimer=setTimeout(async()=>{if(!attemptId)return;const answers=questions.flatMap(q=>{const v=host.querySelector('input[name="q_'+q.id+'"]:checked');return v?[{question_id:q.id,selected_option:Number(v.value)}]:[];});if(!answers.length)return;say("alsAttemptMessage","Saving your answers securely…");answerSaveInFlight=(async()=>{try{const saved=await checked(IgbajoBackend.saveExamAttemptAnswers(attemptId,answers));say("alsAttemptMessage",saved.status==="expired"?"The examination time has expired.":"Answers saved securely ("+saved.saved_count+").");}catch(err){say("alsAttemptMessage","Answer save failed: "+err.message);}})();await answerSaveInFlight;},650);};
 show("alsAttemptArea",true);startAttemptTimer(expiresAt);
}
async function submitActiveAttempt(automatic=false){
 if(!attemptId||attemptSubmissionInFlight)return;
 if(!automatic&&!confirm("Submit this examination? You cannot reopen this attempt."))return;
 if(answerSaveTimer){clearTimeout(answerSaveTimer);answerSaveTimer=null;}
 attemptSubmissionInFlight=true;
 const id=attemptId,b=$("alsAttemptForm").querySelector("button[type=submit]");
 b.disabled=true;$("alsQuestions").querySelectorAll("input").forEach(input=>input.disabled=true);
 await answerSaveInFlight.catch(()=>{});
 const answers=questions.flatMap(q=>{const v=document.querySelector('input[name="q_'+q.id+'"]:checked');return v?[{question_id:q.id,selected_option:Number(v.value)}]:[];});
 try{
  const r=await checked(IgbajoBackend.submitExamAttempt(id,answers));
  if(r.status==="expired"){say("alsAttemptMessage","The server has closed this attempt because its time expired.");}
  else if(r.submitted===false){say("alsAttemptMessage",r.message||"The attempt could not be submitted.");attemptSubmissionInFlight=false;b.disabled=false;$("alsQuestions").querySelectorAll("input").forEach(input=>input.disabled=false);return;}
  else say("alsAttemptMessage","Submitted successfully. Score: "+r.score+" / "+r.total_points);
  attemptId=null;attemptSubmissionInFlight=false;if(attemptTimer)clearInterval(attemptTimer);attemptTimer=null;
  show("alsAttemptArea",false);await loadExams();
 }catch(err){attemptSubmissionInFlight=false;say("alsAttemptMessage",(automatic?"Automatic submission could not complete: ":"Submission failed: ")+err.message);b.disabled=false;$("alsQuestions").querySelectorAll("input").forEach(input=>input.disabled=false);}
}
function startAttemptTimer(expiresAt){
 if(attemptTimer)clearInterval(attemptTimer);
 let expiryHandled=false;
 const tick=()=>{const left=Math.max(0,expiresAt-Date.now()),mins=Math.floor(left/60000),secs=Math.floor((left%60000)/1000);say("alsAttemptExpiry","Time remaining · "+String(mins).padStart(2,"0")+":"+String(secs).padStart(2,"0"));if(left===0&&!expiryHandled){expiryHandled=true;clearInterval(attemptTimer);attemptTimer=null;say("alsAttemptMessage","Time is up. Submitting your saved answers…");submitActiveAttempt(true);}};
 tick();if(!expiryHandled)attemptTimer=setInterval(tick,1000);
}
window.addEventListener("beforeunload",e=>{if(attemptId){e.preventDefault();e.returnValue="An examination attempt is in progress.";}});
$("alsAttemptForm").addEventListener("submit",async e=>{e.preventDefault();await submitActiveAttempt(false);});
$("alsExamCreate").addEventListener("submit",async e=>{e.preventDefault();try{const [courseId,sessionId]=$("alsExamCourse").value.split("|");const row=await checked(IgbajoBackend.createExamAssessment({courseId,sessionId,title:$("alsExamTitle").value,instructions:$("alsExamInstructions").value,durationMinutes:$("alsExamDuration").value,attemptLimit:$("alsExamAttempts").value,passMark:$("alsExamPass").value,availableFrom:$("alsExamFrom").value?new Date($("alsExamFrom").value).toISOString():null,availableUntil:$("alsExamUntil").value?new Date($("alsExamUntil").value).toISOString():null,status:"draft"}));say("alsExamCreateMessage","Draft created. Add and review questions, then publish it.");e.target.reset();await loadExams();$("alsManageAssessment").value=row.id;await loadQuestionBank();}catch(err){say("alsExamCreateMessage",err.message);}});
$("alsQuestionForm").addEventListener("submit",async e=>{e.preventDefault();try{const id=$("alsManageAssessment").value;if(!id)throw Error("Choose a draft assessment first.");const opts=$("alsQuestionOptions").value.split("\n").map(x=>x.trim()).filter(Boolean),correct=Number($("alsCorrectOption").value)-1;if(opts.length<2||opts.length>8||correct<0||correct>=opts.length)throw Error("Provide 2–8 options and a valid correct option number.");const payload={prompt:$("alsQuestionPrompt").value,options:opts,correctOption:correct,points:$("alsQuestionPoints").value,explanation:$("alsQuestionExplanation").value};if(editingQuestionId){await checked(IgbajoBackend.updateExamQuestion({...payload,questionId:editingQuestionId}));say("alsQuestionMessage","Question updated.");}else{await checked(IgbajoBackend.addExamQuestion({assessmentId:id,...payload}));say("alsQuestionMessage","Question added.");}editingQuestionId=null;e.target.reset();$("alsSaveQuestion").textContent="Add question";show("alsCancelQuestionEdit",false);await loadQuestionBank();}catch(err){say("alsQuestionMessage",err.message);}});
$("alsCancelQuestionEdit").addEventListener("click",()=>{editingQuestionId=null;$("alsQuestionForm").reset();$("alsSaveQuestion").textContent="Add question";show("alsCancelQuestionEdit",false);});
async function loadQuestionBank(){
 const id=$("alsManageAssessment").value,host=$("alsQuestionBank");host.replaceChildren();if(!id){$("alsQuestionForm").querySelectorAll("input,textarea,button").forEach(x=>{x.disabled=true;});show("alsPublishAssessment",false);return;}
 const assessment=assessmentRows.find(x=>x.id===id),isDraft=assessment?.status==="draft",rows=await checked(IgbajoBackend.listExamQuestions(id));
 $("alsQuestionForm").querySelectorAll("input,textarea,button").forEach(x=>{if(x.id!=="alsCancelQuestionEdit")x.disabled=!isDraft;});
 show("alsPublishAssessment",Boolean(isDraft&&rows.length));$("alsPublishAssessment").disabled=!isDraft||!rows.length;
 rows.forEach((q,index)=>{const item=card("Question "+(index+1),q.prompt+"\nOptions: "+q.options.join(" · ")+"\nCorrect option: "+(q.correct_option+1)+" · Points: "+q.points);if(isDraft){item.append(btn("Edit question",()=>{editingQuestionId=q.id;$("alsQuestionPrompt").value=q.prompt;$("alsQuestionOptions").value=q.options.join("\n");$("alsCorrectOption").value=String(q.correct_option+1);$("alsQuestionPoints").value=q.points;$("alsQuestionExplanation").value=q.explanation||"";$("alsSaveQuestion").textContent="Save question changes";show("alsCancelQuestionEdit",true);$("alsQuestionPrompt").focus();}));item.append(btn("Delete question",async()=>{if(!confirm("Delete this question from the draft assessment?"))return;try{await checked(IgbajoBackend.deleteExamQuestion(q.id));await loadQuestionBank();}catch(err){msg(err.message,"error");}},"secondary"));}host.append(item);});
 if(!rows.length)host.append(el("p","muted","No questions have been added yet."));
}
$("alsPublishAssessment").addEventListener("click",async()=>{const id=$("alsManageAssessment").value;if(!id)return;if(!confirm("Publish this assessment? Students will be able to start it when its availability window opens. Questions will be locked."))return;try{await checked(IgbajoBackend.updateExamAssessmentStatus(id,"published"));say("alsQuestionMessage","Assessment published. Its question set is now locked.");await loadExams();$("alsManageAssessment").value=id;await loadQuestionBank();}catch(err){say("alsQuestionMessage",err.message);}});
$("alsManageAssessment").addEventListener("change",()=>{editingQuestionId=null;$("alsQuestionForm").reset();$("alsSaveQuestion").textContent="Add question";show("alsCancelQuestionEdit",false);loadQuestionBank().catch(e=>msg(e.message,"error"));});
$("alsRefreshResults").addEventListener("click",async()=>{try{const id=$("alsManageAssessment").value;if(!id)throw Error("Choose an assessment.");const rows=await checked(IgbajoBackend.listAssessmentAttempts(id));$("alsAssessmentResults").replaceChildren();show("alsAttemptReview",false);rows.forEach(x=>{const record=x.student_records||{},title=(record.profiles?.full_name||"Student")+" · "+(record.matric_number||"No matric number"),item=card(title,x.status+" · Score "+(x.score??"—")+"/"+(x.total_points??"—")+" · "+(x.submitted_at?new Date(x.submitted_at).toLocaleString():"In progress"));if(x.status==="submitted")item.append(btn("Review answers",()=>reviewAttemptAnswers(x.id)));$("alsAssessmentResults").append(item);});if(!rows.length)$("alsAssessmentResults").append(el("p","muted","No attempts recorded."));}catch(err){say("alsAssessmentResults",err.message);}});
async function reviewAttemptAnswers(attempt){
 try{const rows=await checked(IgbajoBackend.listExamAttemptResponses(attempt)),host=$("alsAttemptReviewList");host.replaceChildren();rows.forEach((r,index)=>{const q=r.exam_questions||{},selected=q.options?.[r.selected_option]??"No answer";host.append(card("Question "+(index+1)+": "+(q.prompt||""),"Student answer: "+selected+"\nCorrect answer: "+(q.options?.[q.correct_option]??"—")+"\nAwarded: "+r.awarded_points+" / "+q.points+" points"));});if(!rows.length)host.append(el("p","muted","No submitted answers are available."));show("alsAttemptReview",true);$("alsAttemptReview").scrollIntoView({behavior:"smooth",block:"start"});}catch(err){msg(err.message,"error");}
}
async function loadDiscussions(){
 const rows=await checked(IgbajoBackend.listCourseDiscussions({includeHidden:moderator(),limit:100})),host=$("alsDiscussionList");host.replaceChildren();
 rows.forEach(d=>{const c=card((d.courses?.code?d.courses.code+" · ":"")+d.title,(d.status!=="published"?"["+d.status.toUpperCase()+"] ":"")+d.body);
  (d.course_discussion_replies||[]).filter(r=>moderator()||r.status==="published").forEach(r=>{const reply=el("div","als-reply",(r.status==="hidden"?"[HIDDEN] ":"")+"Reply: "+r.body);if(moderator())reply.append(btn(r.status==="hidden"?"Restore reply":"Hide reply",async()=>{try{await checked(IgbajoBackend.updateCourseDiscussionReply({replyId:r.id,status:r.status==="hidden"?"published":"hidden"}));await loadDiscussions();}catch(err){msg(err.message,"error");}},"secondary"));c.append(reply);});
  if(d.status==="published"){const f=el("form","als-reply-form"),i=el("input"),b=el("button","","Reply");i.placeholder="Write a reply";i.maxLength=5000;i.required=true;b.type="submit";f.append(i,b);f.addEventListener("submit",async e=>{e.preventDefault();try{await checked(IgbajoBackend.replyToCourseDiscussion({discussionId:d.id,body:i.value}));await loadDiscussions();}catch(err){msg(err.message,"error");}});c.append(f);}
  if(moderator())c.append(btn(d.status==="published"?"Hide thread":"Restore thread",async()=>{try{await checked(IgbajoBackend.updateCourseDiscussion({discussionId:d.id,status:d.status==="published"?"hidden":"published"}));await loadDiscussions();}catch(err){msg(err.message,"error");}},"secondary"));
  host.append(c);
 });
 if(!rows.length)host.append(el("p","muted","No discussions are available for your course access."));
}
$("alsDiscussionCreate").addEventListener("submit",async e=>{e.preventDefault();try{const [courseId,sessionId]=$("alsDiscussionCourse").value.split("|");await checked(IgbajoBackend.createCourseDiscussion({courseId,sessionId,title:$("alsDiscussionTitle").value,body:$("alsDiscussionBody").value}));say("alsDiscussionMessage","Discussion posted to the shared course space.");e.target.reset();await loadDiscussions();}catch(err){say("alsDiscussionMessage",err.message);}});
async function loadLibrary(reset=true){
 const host=$("alsLibraryList");if(reset){libraryOffset=0;host.replaceChildren();}
 const rows=await checked(IgbajoBackend.listLibraryResources({includeDrafts:libraryManager(),queryText:$("alsLibrarySearch").value,category:$("alsLibraryCategory").value||undefined,offset:libraryOffset,limit:50}));
 libraryHasMore=rows.length===50;libraryOffset+=rows.length;
 for(const x of rows){
  const c=card(x.title,(x.courses?.code?x.courses.code+" · ":"")+(x.category||"General")+" · "+x.resource_type+" · "+(x.description||""));
  try{
   let url=x.external_url;
   if(x.storage_path)url=await IgbajoBackend.createSignedLibraryResourceUrl(x.storage_path);
   if(url&&(x.status==="published"||libraryManager())){const a=el("a","","Open resource");a.href=url;a.target="_blank";a.rel="noopener noreferrer";c.append(a);}
  }catch(err){c.append(el("p","muted","The private file could not be opened with your current access."));}
  if(libraryManager()){
   c.append(el("p","als-meta","Publication: "+x.status+" · Visibility: "+x.visibility));
   if(x.status!=="published")c.append(btn("Publish resource",async()=>{try{await checked(IgbajoBackend.updateLibraryResource({resourceId:x.id,status:"published",visibility:x.visibility}));await loadLibrary();}catch(err){msg(err.message,"error");}}));
   if(x.status==="published")c.append(btn("Archive resource",async()=>{try{await checked(IgbajoBackend.updateLibraryResource({resourceId:x.id,status:"archived",visibility:x.visibility}));await loadLibrary();}catch(err){msg(err.message,"error");}},"secondary"));
  }
  host.append(c);
 }
 if(reset&&!host.children.length)host.append(el("p","muted","No resources match this search."));show("alsLibraryLoadMore",libraryHasMore);
}
$("alsLibraryLoadMore").addEventListener("click",()=>loadLibrary(false).catch(e=>msg(e.message,"error")));$("alsRefreshLibrary").addEventListener("click",()=>loadLibrary().catch(e=>msg(e.message,"error")));let librarySearchTimer=null;$("alsLibrarySearch").addEventListener("input",()=>{clearTimeout(librarySearchTimer);librarySearchTimer=setTimeout(()=>loadLibrary().catch(e=>msg(e.message,"error")),300);});$("alsLibraryCategory").addEventListener("change",()=>loadLibrary().catch(e=>msg(e.message,"error")));
$("alsResourceVisibility").addEventListener("change",()=>show("alsResourceCourseWrap",$("alsResourceVisibility").value==="enrolled_course"));
$("alsLibraryCreate").addEventListener("submit",async e=>{e.preventDefault();try{const url=$("alsResourceUrl").value.trim();if(!url||!url.startsWith("https://"))throw Error("Provide a secure HTTPS resource link.");const visibility=$("alsResourceVisibility").value;let courseId=null,sessionId=null;if(visibility==="enrolled_course"){const selected=$("alsResourceCourse").value;if(!selected)throw Error("Choose the course whose enrolled students may access this resource.");[courseId,sessionId]=selected.split("|");}await checked(IgbajoBackend.createLibraryResource({title:$("alsResourceTitle").value,description:$("alsResourceDescription").value,resourceType:$("alsResourceType").value,category:$("alsResourceCategory").value,courseId,sessionId,externalUrl:url,storagePath:null,visibility}));say("alsLibraryMessage","Resource saved as a draft. An authorised manager must publish it.");e.target.reset();show("alsResourceCourseWrap",false);await loadLibrary();}catch(err){say("alsLibraryMessage",err.message);}});
function renderTickets(rows,host,staff){
 host.replaceChildren();
 rows.forEach(t=>{
  const c=card((t.ticket_number||"Ticket")+" · "+t.subject,t.status+" · "+t.priority+" priority · "+t.category+"\n"+t.description);
  if(staff&&t.assigned_to)c.append(el("p","als-meta","Assigned staff account: "+t.assigned_to));
  (t.student_support_messages||[]).filter(m=>staff||!m.internal_note).forEach(m=>c.append(el("p","als-reply",(m.internal_note?"Internal staff note: ":"Message: ")+m.body)));
  if(staff){
   const st=el("select"),pr=el("select"),note=el("input");
   ["open","assigned","in_progress","waiting_for_student","resolved","closed"].forEach(x=>st.add(new Option(x.replaceAll("_"," "),x)));
   ["low","normal","high"].forEach(x=>pr.add(new Option(x,x)));
   st.value=t.status;pr.value=t.priority;note.placeholder="Resolution note (optional)";
   c.append(st,pr,note);
   c.append(btn("Assign to me",async()=>{try{await checked(IgbajoBackend.updateSupportTicket({ticketId:t.id,assignedTo:"self",status:"assigned"}));await loadQueue();}catch(err){msg(err.message,"error");}},"secondary"));
   c.append(btn("Save ticket updates",async()=>{try{await checked(IgbajoBackend.updateSupportTicket({ticketId:t.id,status:st.value,priority:pr.value,resolutionNote:note.value.trim()||undefined}));await loadQueue();}catch(err){msg(err.message,"error");}}));
  }
  const f=el("form","als-reply-form"),i=el("input"),b=el("button","","Send");
  i.placeholder=staff?"Reply to student":"Add a message";i.required=true;b.type="submit";
  let internal=null;
  if(staff){const label=el("label","als-internal-label");internal=el("input");internal.type="checkbox";label.append(internal,el("span","","Internal staff note"));f.append(label);}
  f.append(i,b);
  f.addEventListener("submit",async e=>{e.preventDefault();try{await checked(IgbajoBackend.addSupportTicketMessage({ticketId:t.id,body:i.value,internalNote:Boolean(internal&&internal.checked)}));staff?await loadQueue():await loadSupport();}catch(err){msg(err.message,"error");}});
  c.append(f);host.append(c);
 });
 if(!rows.length)host.append(el("p","muted","No tickets to display."));
}
async function loadQueue(reset=true){
 if(reset){supportQueueOffset=0;supportQueueRows=[];}
 const rows=await checked(IgbajoBackend.listSupportQueue({status:$("alsQueueStatus").value||undefined,queryText:$("alsQueueSearch").value,limit:100,offset:supportQueueOffset}));
 supportQueueRows=supportQueueRows.concat(rows);supportQueueOffset+=rows.length;supportQueueHasMore=rows.length===100;
 renderTickets(supportQueueRows,$("alsSupportQueue"),true);show("alsQueueLoadMore",supportQueueHasMore);
}
async function loadSupport(){
 show("alsStudentSupport",student());show("alsStaffSupport",support());
 if(student())renderTickets(await checked(IgbajoBackend.listMySupportTickets()),$("alsMyTickets"),false);
 if(support())await loadQueue();
}
$("alsTicketCreate").addEventListener("submit",async e=>{e.preventDefault();try{const r=await checked(IgbajoBackend.createSupportTicket({category:$("alsTicketCategory").value,subject:$("alsTicketSubject").value,description:$("alsTicketDescription").value,priority:$("alsTicketPriority").value}));say("alsTicketMessage","Ticket submitted: "+r.ticket_number);e.target.reset();await loadSupport();}catch(err){say("alsTicketMessage",err.message);}});
$("alsRefreshDiscussions").addEventListener("click",()=>loadDiscussions().catch(e=>msg(e.message,"error")));$("alsRefreshQueue").addEventListener("click",()=>loadQueue().catch(e=>msg(e.message,"error")));$("alsQueueLoadMore").addEventListener("click",()=>loadQueue(false).catch(e=>msg(e.message,"error")));$("alsQueueStatus").addEventListener("change",()=>loadQueue().catch(e=>msg(e.message,"error")));$("alsQueueSearch").addEventListener("input",()=>{clearTimeout(supportSearchTimer);supportSearchTimer=setTimeout(()=>loadQueue().catch(e=>msg(e.message,"error")),300);});
document.querySelectorAll(".als-tabs button").forEach(b=>b.addEventListener("click",()=>tab(b.dataset.tab)));
$("alsLogin").addEventListener("submit",async e=>{e.preventDefault();const submit=e.target.querySelector('button[type="submit"]');submit.disabled=true;try{const r=await IgbajoBackend.signIn({email:$("alsEmail").value,password:$("alsPassword").value});if(r.error)throw r.error;await activateWorkspace();}catch(err){msg(err.message,"error");}finally{submit.disabled=false;}});
$("alsSignout").addEventListener("click",async()=>{await IgbajoBackend.signOut();location.reload();});
init().catch(e=>msg(e.message,"error"));
})();
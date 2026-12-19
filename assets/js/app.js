document.addEventListener('DOMContentLoaded',()=>{
  const toggle=document.querySelector('.menu-toggle');
  const nav=document.querySelector('.nav-links');
  const closeMenu=({restoreFocus=false}={})=>{
    if(!toggle||!nav)return;
    nav.classList.remove('open');
    toggle.setAttribute('aria-expanded','false');
    toggle.setAttribute('aria-label','Open navigation');
    if(restoreFocus)toggle.focus();
  };
  if(nav){
    const currentPath=window.location.pathname.endsWith('/')?window.location.pathname+'index.html':window.location.pathname;
    nav.querySelectorAll('a[href]').forEach(link=>{
      const href=link.getAttribute('href');
      if(!href||href.startsWith('#'))return;
      try{
        const target=new URL(href,window.location.href);
        if(target.origin===window.location.origin&&target.pathname===currentPath){
          link.setAttribute('aria-current','page');
        }else{
          link.removeAttribute('aria-current');
        }
      }catch(_error){}
    });
  }
  if(toggle&&nav){
    if(!nav.id)nav.id='primary-navigation';
    toggle.setAttribute('aria-controls',nav.id);
    toggle.addEventListener('click',()=>{
      const open=nav.classList.toggle('open');
      toggle.setAttribute('aria-expanded',String(open));
      toggle.setAttribute('aria-label',open?'Close navigation':'Open navigation');
      if(open&&window.matchMedia('(max-width: 720px)').matches){
        nav.querySelector('a')?.focus({preventScroll:true});
      }
    });
    nav.querySelectorAll('a').forEach(link=>link.addEventListener('click',()=>closeMenu()));
    document.addEventListener('keydown',event=>{
      if(event.key==='Escape'&&nav.classList.contains('open'))closeMenu({restoreFocus:true});
    });
    document.addEventListener('click',event=>{
      if(nav.classList.contains('open')&&!nav.contains(event.target)&&!toggle.contains(event.target))closeMenu();
    });
    window.addEventListener('resize',()=>{
      if(!window.matchMedia('(max-width: 720px)').matches)closeMenu();
    });
  }

  document.querySelectorAll('input[type="password"]').forEach(input=>{
    if(input.dataset.visibilityControl==='ready')return;
    input.dataset.visibilityControl='ready';
    const wrap=document.createElement('div');
    wrap.className='password-field';
    input.parentNode.insertBefore(wrap,input);
    wrap.appendChild(input);
    const button=document.createElement('button');
    button.type='button';
    button.className='password-toggle';
    button.textContent='Show';
    button.setAttribute('aria-label','Show password');
    button.setAttribute('aria-pressed','false');
    button.addEventListener('click',()=>{
      const reveal=input.type==='password';
      input.type=reveal?'text':'password';
      button.textContent=reveal?'Hide':'Show';
      button.setAttribute('aria-label',reveal?'Hide password':'Show password');
      button.setAttribute('aria-pressed',String(reveal));
    });
    wrap.appendChild(button);
  });

  document.querySelectorAll('#status,#state,[role="status"]').forEach(el=>{
    if(!el.hasAttribute('aria-live'))el.setAttribute('aria-live','polite');
    if(!el.hasAttribute('role'))el.setAttribute('role','status');
  });

  document.querySelectorAll('[data-year]').forEach(el=>el.textContent=String(new Date().getFullYear()));

  const search=document.getElementById('programmeSearch');
  const level=document.getElementById('programmeLevel');
  const status=document.getElementById('programmeStatus');
  const list=document.getElementById('programmeList');
  if(search&&level&&status&&list){
    const rows=[...list.querySelectorAll('[data-programme]')];
    const count=document.getElementById('programmeCount');
    const empty=document.getElementById('programmeEmpty');
    const update=()=>{
      const query=search.value.trim().toLocaleLowerCase();
      const selectedLevel=level.value;
      const selectedStatus=status.value;
      let visible=0;
      rows.forEach(row=>{
        const matchesText=row.textContent.toLocaleLowerCase().includes(query);
        const matchesLevel=!selectedLevel||row.dataset.level===selectedLevel;
        const matchesStatus=!selectedStatus||row.dataset.status===selectedStatus;
        const show=matchesText&&matchesLevel&&matchesStatus;
        row.classList.toggle('hidden',!show);
        if(show)visible++;
      });
      if(count)count.textContent='Showing '+visible+' of '+rows.length+' programme records.';
      if(empty)empty.classList.toggle('hidden',visible!==0);
    };
    [search,level,status].forEach(control=>control.addEventListener('input',update));
    update();
  }
  const checklist=document.querySelector('[data-applicant-checklist]');
  if(checklist){
    const items=[...checklist.querySelectorAll('[data-checklist-item]')];
    const progress=checklist.querySelector('[data-checklist-progress]');
    const progressText=checklist.querySelector('#checklistProgressText');
    const refreshChecklist=()=>{
      const complete=items.filter(item=>item.checked).length;
      if(progress)progress.value=complete;
      if(progressText)progressText.textContent=complete+' of '+items.length+' items prepared';
    };
    items.forEach(item=>item.addEventListener('change',refreshChecklist));
    checklist.querySelector('[data-print-checklist]')?.addEventListener('click',()=>window.print());
    refreshChecklist();
  }

});
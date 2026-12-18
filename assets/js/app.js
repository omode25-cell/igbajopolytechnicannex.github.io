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
});
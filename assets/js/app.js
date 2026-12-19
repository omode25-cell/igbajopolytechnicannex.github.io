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

  const heroCarousel=document.querySelector('[data-hero-carousel]');
  if(heroCarousel){
    const slides=[...heroCarousel.querySelectorAll('[data-carousel-slide]')];
    const dots=[...heroCarousel.querySelectorAll('[data-carousel-to]')];
    const previous=heroCarousel.querySelector('[data-carousel-prev]');
    const next=heroCarousel.querySelector('[data-carousel-next]');
    const pause=heroCarousel.querySelector('[data-carousel-pause]');
    const reducedMotion=window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    let active=0;
    let paused=reducedMotion;
    let timer=null;
    const available=()=>slides.map((slide,index)=>({slide,index})).filter(item=>!item.slide.dataset.failed);
    const show=(index)=>{
      const choices=available();
      if(!choices.length){heroCarousel.classList.add('carousel-no-images');return;}
      const chosen=choices.find(item=>item.index===index)??choices[((index%choices.length)+choices.length)%choices.length];
      active=chosen.index;
      slides.forEach((slide,i)=>{
        const selected=i===active;
        slide.classList.toggle('is-active',selected);
        slide.setAttribute('aria-hidden',String(!selected));
        slide.querySelector('img')?.setAttribute('tabindex',selected?'0':'-1');
      });
      dots.forEach((dot,i)=>{
        const failed=Boolean(slides[i]?.dataset.failed);
        dot.hidden=failed;
        dot.setAttribute('aria-current',String(i===active));
      });
      heroCarousel.classList.remove('carousel-no-images');
    };
    slides.forEach((slide,index)=>{
      const img=slide.querySelector('img');
      img?.addEventListener('error',()=>{
        slide.dataset.failed='true';
        if(dots[index])dots[index].hidden=true;
        if(index===active)show(0);
        if(!available().length)heroCarousel.classList.add('carousel-no-images');
      },{once:true});
    });
    const stop=()=>{if(timer!==null){window.clearInterval(timer);timer=null;}};
    const start=()=>{
      stop();
      if(!paused&&slides.length>1)timer=window.setInterval(()=>show(active+1),6500);
      if(pause){pause.textContent=paused?'Play':'Pause';pause.setAttribute('aria-label',paused?'Start automatic image rotation':'Pause automatic image rotation');}
    };
    previous?.addEventListener('click',()=>{show(active-1);start();});
    next?.addEventListener('click',()=>{show(active+1);start();});
    dots.forEach((dot,i)=>dot.addEventListener('click',()=>{show(i);start();}));
    pause?.addEventListener('click',()=>{paused=!paused;start();});
    heroCarousel.addEventListener('mouseenter',stop);
    heroCarousel.addEventListener('mouseleave',start);
    heroCarousel.addEventListener('focusin',stop);
    heroCarousel.addEventListener('focusout',event=>{if(!heroCarousel.contains(event.relatedTarget))start();});
    document.addEventListener('visibilitychange',()=>{if(document.hidden)stop();else start();});
    show(0);
    start();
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
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { createRoot } from 'react-dom/client';
import { ArrowLeft, ArrowUpRight, Bell, BriefcaseBusiness, CarFront, ChevronRight, CircleDollarSign, Crosshair,
  GraduationCap, HeartPulse, History, Layers3, Search, Settings2, Shield, ShieldAlert, Shirt, Footprints, Hand, LogIn, LogOut, MapPin, Square,
  UserPlus, UsersRound, X, type LucideIcon } from 'lucide-react';
import '@fontsource-variable/figtree';
import './style.css';

type Row<T> = T[] | Record<string, T>;
type Guard = {id:number; recruit:number; name:string; role:string; trait:string; state:string; rank:string; level:number;
  salary:number; nextPay:number; xp:number; loyalty:number; active:boolean; eligible:boolean; weaponReady?:boolean; offDuty?:boolean; deceased?:boolean; uniform?:number; female?:boolean;
  recoveryUntil?:number; trainingUntil?:number; unpaidSince?:number; history:Row<{at:number;label:string}>;
  combat:number; awareness:number; driving:number; discipline:number; health?:number; armor?:number};
type Entry = {label:string; at:number; amount?:number; kind?:string};
type Snapshot = {time:number; name:string; level:number; capacity:number; balance:number; reputation:number; active:number;
  reckless?:boolean; prioritizeConvoy?:boolean; driver?:number; convoy:number; status:string; panicAt:number; dispatchAt:number; emergency:boolean; personnel:Row<Guard>; vehicles:Row<{id:number;label:string;condition:number;deployed?:boolean}>;
  ledger:Row<Entry>; reports:Row<Entry>; settings:{motion:boolean; alerts:boolean}; levelPrice?:number; upgrades:Record<string,boolean>;
  upgradeCatalog:Record<string,{label:string;cost:number;min:number}>; formation:number; custom:{width:number;depth:number};
  formations:Row<{id:string;label:string}>; recruits:Row<{name:string;role:string;trait:string;price:number;salary:number;agency?:number}>;
  fleetCatalog:Row<{label:string;price:number;seats:number}>; contracts:Row<{label:string;hold:number;reward:number;minAgency:number}>;
  contract?:{spec:number;accepted:number;progress:number}; nextContract:number; destinations:Row<{label:string}>; saved:Row<{label:string}>;
  uniforms:Row<{label:string;femaleModel?:string}>; specialties:Row<string>; courses:Record<string,string>; depositAmounts:number[]; recoveryPrice:number; trainingPrice:number;
  deploymentFee:number; fleetRepairPrice:number};
type Args = Record<string, string | number | boolean>;
type Response = {ok:boolean;message?:string;data?:Snapshot};
type Page = 'Home'|'Personnel'|'Guard'|'Recruitment'|'Clothing'|'Formations'|'Chauffeur'|'Fleet'|'Agency'|'Training'|'Contracts'|'Recovery'|'Finances'|'Reports'|'Notifications'|'Settings';
const tabs: {page:Page; label:string; icon:LucideIcon}[] = [
  {page:'Home',label:'Orders',icon:Shield},
  {page:'Chauffeur',label:'Transport',icon:CarFront},
  {page:'Personnel',label:'Roster',icon:UsersRound},
  {page:'Clothing',label:'Clothing',icon:Shirt},
  {page:'Agency',label:'Office',icon:BriefcaseBusiness}
];
const parent: Partial<Record<Page,Page>> = {
  Formations:'Home',Fleet:'Chauffeur',
  Guard:'Personnel',Recruitment:'Personnel',Training:'Personnel',Recovery:'Personnel',
  Contracts:'Agency',Finances:'Agency',Reports:'Agency',Notifications:'Agency',Settings:'Agency'
};
const pageName: Partial<Record<Page,string>> = {
  Recruitment:'Hire guards',Finances:'Finances',Formations:'Team formation'
};
const commands = [
  {label:'Follow me',mode:'follow',hint:'Stay close to you',icon:Footprints},
  {label:'Hold position',mode:'hold',hint:'Wait here',icon:Hand},
  {label:'Board my car',mode:'board',hint:'Use available seats',icon:LogIn},
  {label:'Exit vehicles',mode:'leave',hint:'Get out when stopped',icon:LogOut}
];
const advancedOrders = [['Defend','ready'],['Regroup','regroup'],['Stay close','close'],['Keep distance','distance'],
  ['Guard this spot','guard'],['Protect my vehicle','protect']];
const money = (n:number) => new Intl.NumberFormat('en-US',{style:'currency',currency:'USD',maximumFractionDigits:0}).format(n);
const rows = <T,>(value?:Row<T>): T[] => value ? Object.values(value) : [];
const stamp = (time:number) => new Date(time*1000).toLocaleString(undefined,{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'});
const human = (value:string) => ({follow:'Following',board:'Boarding',park:'Parked',escort:'Escorting',seated:'Seated',seatDriver:'Moving to driver seat',navigate:'Navigating',pickup:'Picking you up',leave:'Exiting',hold:'Holding',defend:'Defending'}[value] ?? value);
const resource = () => (window as Window & {GetParentResourceName?:()=>string}).GetParentResourceName?.() ?? 'tby-securityphone';

async function send(endpoint:string, data:unknown):Promise<Response> {
  const result = await fetch(`https://${resource()}/${endpoint}`, {method:'POST',headers:{'Content-Type':'application/json; charset=UTF-8'},body:JSON.stringify(data),signal:AbortSignal.timeout(12000)});
  if (!result.ok) throw new Error('Phone service unavailable.');
  return result.json() as Promise<Response>;
}

function App() {
  const [data,setData] = useState<Snapshot>();
  const [page,setPage] = useState<Page>('Home');
  const [visible,setVisible] = useState(false);
  const [recoveryClock,setRecoveryClock] = useState(0);
  const [busy,setBusy] = useState(false);
  const [message,setMessage] = useState<{text:string;error:boolean}>();
  const [confirmation,setConfirmation] = useState<{text:string;run:()=>void}>();
  const [query,setQuery] = useState('');
  const [selected,setSelected] = useState<number>();
  const [trail,setTrail] = useState<{page:Page;selected?:number}[]>([]);
  const [driverChoice,setDriverChoice] = useState<number>();
  const [form,setForm] = useState('');
  const [width,setWidth] = useState(2);
  const [depth,setDepth] = useState(3);
  const locked = useRef(false);
  const refreshing = useRef<Promise<void>|null>(null);
  const content = useRef<HTMLElement>(null);
  const generation = useRef(0);
  const serverTime = data?.time;

  useEffect(()=>{
    if (!visible || serverTime === undefined) return;
    const receivedAt = performance.now();
    const update = () => setRecoveryClock(serverTime + Math.floor((performance.now()-receivedAt)/1000));
    update();
    const timer = window.setInterval(update,250);
    return () => window.clearInterval(timer);
  },[visible,serverTime]);

  const show = (target:Page, id?:number) => {
    setPage(target);setSelected(id);setQuery('');setForm('');setDriverChoice(undefined);
    content.current?.scrollTo(0,0);
  };
  const go = (target:Page, id?:number) => {
    setTrail(previous=>[...previous,{page,selected}]);
    show(target,id);
  };
  const switchTab = (target:Page) => {setTrail([]);show(target);};
  const back = () => {
    const previous=trail.at(-1);
    if (previous) { setTrail(trail.slice(0,-1));show(previous.page,previous.selected); }
  };
  const close = () => {generation.current++;setVisible(false);setConfirmation(undefined);void send('close',{}).catch(()=>{});};
  useEffect(()=>{
    function onMessage(event:MessageEvent<{type:string;data?:Snapshot}>) {
      if (event.data?.type === 'open' && event.data.data) {
        generation.current++;setData(event.data.data);setVisible(true);setMessage(undefined);setConfirmation(undefined);switchTab('Home');
      } else if (event.data?.type === 'close') {
        generation.current++;setVisible(false);setConfirmation(undefined);
      }
    }
    window.addEventListener('message',onMessage);
    return ()=>window.removeEventListener('message',onMessage);
  },[]);
  useEffect(()=>{
    if (!visible) return;
    const key=(e:KeyboardEvent)=>{if(e.key==='Escape'){if(confirmation)setConfirmation(undefined);else close();}};
    window.addEventListener('keydown',key);
    return ()=>window.removeEventListener('keydown',key);
  },[visible,confirmation]);
  useEffect(()=>{
    if (!visible) return;
    const timer=window.setInterval(()=>{
      if (locked.current || refreshing.current) return;
      const current=generation.current;
      refreshing.current=send('action',{name:'snapshot',args:{}}).then(response=>{
        if (response.ok && response.data && current===generation.current) setData(response.data);
      }).catch(()=>{}).finally(()=>{refreshing.current=null;});
    },3300);
    return ()=>window.clearInterval(timer);
  },[visible]);
  useEffect(()=>{
    if(!message)return;
    const id=window.setTimeout(()=>setMessage(undefined),5000);
    return ()=>window.clearTimeout(id);
  },[message]);

  async function act(name:string,args:Args={}) {
    if (locked.current) return;
    locked.current=true;setBusy(true);
    const current=generation.current;
    try {
      await refreshing.current;
      if (current!==generation.current) return;
      const response=await send('action',{name,args});
      if (current!==generation.current) return;
      if (response.data) setData(response.data);
      if (response.message && (!response.ok || data?.settings.alerts)) setMessage({text:response.message,error:!response.ok});
    } catch { if (current===generation.current) setMessage({text:'Could not reach the agency service.',error:true}); }
    finally { locked.current=false;setBusy(false); }
  }
  const confirm = (text:string,name:string,args:Args={})=>setConfirmation({text,run:()=>void act(name,args)});
  if (!visible || !data) return null;
  const guards=rows(data.personnel), reports=rows(data.reports), fleet=rows(data.vehicles);
  const recoveryLeft = (g:Guard) => Math.max(0,(g.recoveryUntil??0)-Math.max(data.time,recoveryClock));
  const guardStatus = (g:Guard) => {
    if (g.state !== 'Recovering' || g.deceased) return human(g.state);
    const seconds = recoveryLeft(g);
    return seconds > 0 ? `Recovering · ${Math.floor(seconds/60)}:${String(seconds%60).padStart(2,'0')} left` : 'Recovery complete';
  };
  const people=guards.filter(g=>[g.name,g.role,g.rank,g.state].some(v=>v.toLowerCase().includes(query.toLowerCase())));
  const guard=guards.find(g=>g.id===selected);
  const clothingGuard=guard&&!guard.deceased?guard:guards.find(g=>!g.deceased);
  const online=guards.filter(g=>g.active);
  const chauffeur=online.find(g=>g.id===data.driver);
  const candidate=online.find(g=>g.id===driverChoice)??chauffeur??online[0];
  const readyCount=guards.filter(g=>g.eligible&&!g.active).length;
  const armedCount=online.filter(g=>g.weaponReady).length;
  const availableSlots=Math.max(0,data.capacity-data.active);
  const deployCount=Math.min(readyCount,availableSlots);
  const activeTab=parent[page]??page;
  const action=(label:string,name:string,args:Args={},disabled=false)=> <button className="action" disabled={busy||disabled} onClick={()=>void act(name,args)}>{label}</button>;
  const title=(label:string,note?:string)=><div className="section-title"><h2>{label}</h2>{note&&<span>{note}</span>}</div>;
  const empty=(message:string)=><div className="empty">{message}</div>;
  const entry=(label:string,sub:ReactNode,right?:ReactNode,key?:string|number)=><div className="entry" key={key}><div><strong>{label}</strong><small>{sub}</small></div>{right}</div>;
  const history=(list:Entry[])=>list.length ? list.map((r,i)=>entry(r.label,`${r.kind ? r.kind+' · ' : ''}${stamp(r.at)}`,
    r.amount!==undefined?<b className={r.amount>0?'positive':'negative'}>{r.amount>0?'+':''}{money(r.amount)}</b>:undefined,i)) : empty('No entries yet.');
  const search=<label className="search"><Search size={15}/><input placeholder="Search personnel" value={query} onChange={e=>setQuery(e.target.value)}/></label>;
  const link=(page:Page,label:string,description:string,Icon:LucideIcon)=><button className="section-link" onClick={()=>go(page)}>
    <span className="link-icon"><Icon size={17}/></span><span><strong>{label}</strong><small>{description}</small></span><ChevronRight size={15}/>
  </button>;
  const order=(mode:string,id?:number)=>void act('command',id===undefined?{mode}:{mode,guard:id});
  const orderButtons=(id?:number)=><>
    <div className="order-grid">{commands.map(({label,mode,hint,icon:Icon})=><button key={mode} disabled={busy||data.active===0} onClick={()=>order(mode,id)}>
      <Icon size={17}/><span><strong>{label}</strong><small>{hint}</small></span>
    </button>)}</div>
    <details className="disclosure"><summary>More orders</summary><div className="actions">{advancedOrders.map(([label,mode])=>
      <button className="action" key={mode} disabled={busy||data.active===0} onClick={()=>order(mode,id)}>{label}</button>)}</div>
      {id!==undefined&&action('Stand down','command',{mode:'standDown',guard:id})}
      {id===undefined&&link('Formations','Formation','Set team spacing',Layers3)}
    </details>
  </>;
  const weapons=(id?:number)=>{
    const count=id===undefined?armedCount:(guard?.weaponReady?1:0);
    const total=id===undefined?data.active:1;
    return <div className="command-panel">
      <div className="panel-label"><Crosshair size={17}/><div><strong>Pistols</strong><small>{count===0?'Unarmed defense':`${count} of ${total} authorized`}</small></div></div>
      <div className="actions">
        <button className="action" disabled={busy||total===0||count===total} onClick={()=>order('draw',id)}>{id===undefined?'Arm team':'Draw pistol'}</button>
        <button className="action" disabled={busy||count===0} onClick={()=>order('holster',id)}>{id===undefined?'Holster team':'Holster'}</button>
      </div>
    </div>;
  };

  function render() {
    switch(page) {
      case 'Home': return <>
        <div className="team-card">
          <div className="team-heading"><div><h2>Deployment</h2><p>{data!.status}</p></div>
            <div className="team-count"><b>{data!.active}<i> / {data!.capacity}</i></b><small>Deployed</small></div></div>
          <div className="team-actions">
            <button className="primary" disabled={busy||deployCount===0||data!.dispatchAt>data!.time} onClick={()=>void act('deploy')}>
              {deployCount>0?`Deploy ${deployCount} ${deployCount===1?'guard':'guards'}`:'Deploy guards'}
            </button>
            <button className="action" disabled={busy||data!.active===0} onClick={()=>confirm('Recall all deployed guards?','recall')}>Recall all</button>
          </div>
        </div>
        {data!.active>0 ? <>
          {title('Command all guards','F7 opens quick orders')}
          {orderButtons()}
          {weapons()}
          <div className="response-row">
            {action('Stand down','command',{mode:'standDown'})}
            <button className="emergency" disabled={busy||data!.panicAt>data!.time} onClick={()=>void act('panic')}><ShieldAlert size={17}/>Emergency regroup</button>
          </div>
          <details className="disclosure"><summary>Deployed guards <span>{online.length}</span></summary>
            {online.map(g=>entry(g.name,guardStatus(g),<button className="action" onClick={()=>go('Guard',g.id)}>Manage</button>,g.id))}
          </details>
        </> : guards.length===0 ? link('Recruitment','Hire your first guard','Choose personnel to deploy',UserPlus)
          : empty(readyCount>0?'Deploy available guards to start giving orders.':'Your guards are unavailable. Check the roster for their status.')}
      </>;
      case 'Guard': return guard ? <>
        <div className="profile"><div className="avatar">{guard.name.split(' ').map(v=>v[0]).join('')}</div><div><strong>{guard.role}</strong><p>{guard.rank} · {guard.trait}</p></div><span className="pill">{guardStatus(guard)}</span></div>
        <details className="disclosure"><summary>Guard stats</summary><div className="detail-grid">{[['Health',guard.health??'—'],['Armor',guard.armor??'—'],['Level',guard.level],['Experience',guard.xp],['Loyalty',guard.loyalty],['Salary',money(guard.salary)],['Driving',guard.driving],['Discipline',guard.discipline],['Awareness',guard.awareness],['Combat',guard.combat]].map(([k,v])=><div key={k}><small>{k}</small><strong>{v}</strong></div>)}</div></details>
        {guard.active ? <>{title('Individual orders')}{orderButtons(guard.id)}{weapons(guard.id)}<div className="actions">{action(data!.driver===guard.id?'Release chauffeur':'Assign chauffeur','chauffeur',data!.driver===guard.id?{}:{guard:guard.id})}{action('Recall guard','recall',{guard:guard.id})}</div></>
          : <div className="actions">{action('Deploy','deploy',{guard:guard.id},!guard.eligible)}{action(guard.offDuty?'Return to duty':'Off duty','duty',{guard:guard.id},!!guard.deceased)}<button className="danger" disabled={busy} onClick={()=>confirm(`Dismiss ${guard.name}?`,'dismiss',{guard:guard.id})}>Dismiss</button></div>}
        {!guard.deceased&&<button className="section-link" onClick={()=>go('Clothing',guard.id)}>
          <span className="link-icon"><Shirt size={17}/></span><span><strong>Change clothing</strong><small>{rows(data!.uniforms)[(guard.uniform??1)-1]?.label}</small></span><ChevronRight size={15}/>
        </button>}
        {!guard.active&&!guard.deceased&&guard.xp>=90&&<>{title('Specialty')}{rows(data!.specialties).map((name,i)=>entry(name,guard.role===name?'Assigned':'',action('Assign','specialize',{guard:guard.id,choice:i+1},guard.role===name),i))}</>}
        <details className="disclosure"><summary>Employment history</summary>{history(rows(guard.history))}</details>
      </> : empty('This guard is no longer on your roster.');
      case 'Personnel': return <>
        <div className="roster-links">
          {link('Recruitment','Hire guards','Browse recruits',UserPlus)}
          {link('Recovery','Recovery','Check injuries',HeartPulse)}
        </div>
        {title('Your guards')}{guards.length>5&&search}{people.length ? people.map(g=><button className="person" key={g.id} onClick={()=>go('Guard',g.id)}><i className="avatar">{g.name.split(' ').map(v=>v[0]).join('')}</i><span><strong>{g.name}</strong><small>{g.rank} · {g.role}</small></span><em>{guardStatus(g)}</em><ChevronRight size={14}/></button>) : empty(query?'No matching personnel.':'Your roster is empty.')}
        {guards.length>0&&link('Training','Training','Improve a guard’s skills',GraduationCap)}</>;
      case 'Clothing': return clothingGuard ? <>
        <label className="field">Guard<select aria-label="Guard" value={clothingGuard.id} onChange={e=>setSelected(Number(e.target.value))}>
          {guards.filter(g=>!g.deceased).map(g=><option key={g.id} value={g.id}>{g.name}</option>)}
        </select></label>
        {clothingGuard.active&&<p className="inline-hint">Outfit changes apply the next time this guard deploys.</p>}
        {rows(data!.uniforms).map((outfit,i)=>{
          if(clothingGuard.female&&!outfit.femaleModel) return null;
          const selected=(clothingGuard.uniform??1)===i+1;
          return entry(outfit.label,undefined,action(selected?'Selected':'Wear','uniform',{guard:clothingGuard.id,choice:i+1},selected),i);
        })}
      </> : empty('Hire a guard to choose their clothing.');
      case 'Recruitment': return rows(data!.recruits).map((g,i)=>{
        const hired=guards.some(v=>v.recruit===i+1&&!v.deceased), level=g.agency??1;
        return <div className="card" key={g.name}><div className="eyebrow">{g.role}</div><h2>{g.name}</h2><p>{g.trait} · {money(g.salary)} per pay period</p><button className="primary" disabled={busy||hired||data!.level<level||data!.balance<g.price} onClick={()=>confirm(`Recruit ${g.name} for ${money(g.price)}?`,'recruit',{choice:i+1})}>{hired?'Employed':data!.level<level?`Requires agency level ${level}`:`Recruit · ${money(g.price)}`}<ArrowUpRight size={15}/></button></div>;
      });
      case 'Formations': return <>{rows(data!.formations).map((f,i)=>entry(f.label,data!.formation===i+1?'Active':'',action('Apply','formation',{choice:i+1},data!.formation===i+1),f.id))}
        {title('Custom spacing')}{[ ['Width',width,setWidth,1,5], ['Depth',depth,setDepth,2,6] ].map(([label,value,write,min,max])=><label className="field" key={String(label)}>{String(label)}<input type="number" min={Number(min)} max={Number(max)} value={Number(value)} onChange={e=>(write as (n:number)=>void)(Number(e.target.value))}/></label>)}
        {action('Apply custom formation','formation',{choice:rows(data!.formations).length+1,width,depth})}</>;
      case 'Chauffeur': return <>
        <div className="team-card">
          <div className="team-heading"><div><h2>Chauffeur</h2><p>{chauffeur?chauffeur.name:'No driver assigned'}</p></div><CarFront size={25}/></div>
          {candidate?<div className="driver-picker">
            <select aria-label="Chauffeur" value={candidate.id} onChange={e=>setDriverChoice(Number(e.target.value))}>
              {online.map(g=><option key={g.id} value={g.id}>{g.name}</option>)}
            </select>
            {candidate===chauffeur?action('Release driver','chauffeur'):action('Assign driver','chauffeur',{guard:candidate.id})}
          </div>:<button className="action" onClick={()=>switchTab('Home')}>Go to deployment</button>}
          {chauffeur&&<p className="route-status">{data!.status}</p>}
        </div>
        {chauffeur&&<>
          {title('Ride controls')}
          <button className="waypoint" disabled={busy} onClick={()=>void act('drive',{mode:'navigate'})}>
            <MapPin size={20}/><span><strong>Drive to waypoint</strong><small>Set a pin on the GTA map first</small></span>
          </button>
          <div className="order-grid">
            <button disabled={busy} onClick={()=>order('follow',chauffeur.id)}><CarFront size={17}/><strong>Pick me up</strong></button>
            <button disabled={busy} onClick={()=>void act('drive',{mode:'park'})}><Square size={17}/><strong>Stop and wait</strong></button>
          </div>
          <details className="disclosure"><summary>Other routes and stops</summary><div className="actions">{[['Cruise','cruise'],['Follow vehicle ahead','escort'],['Pull over','pullOver'],['Resume route','resume']].map(([label,mode])=><button className="action" key={mode} disabled={busy} onClick={()=>void act('drive',{mode})}>{label}</button>)}</div></details>
          <p className="inline-hint">Leave the driver seat free and ride in a passenger seat.</p>
        </>}
        {data!.emergency&&<div className="actions">{action('Extract to Pillbox','extract',{},!chauffeur)}</div>}
        {title('Escort and fleet')}
        <div className="escort-card">
          {entry('Escort vehicles',`${data!.convoy} following`,action(data!.prioritizeConvoy?'Use standard boarding':'Prioritize convoy','transportSettings',{setting:'prioritizeConvoy',enabled:!data!.prioritizeConvoy},!online.length))}
          {entry('Driving style',data!.reckless?'Reckless · up to 200 mph':'Normal · up to 70 mph',
            action(data!.reckless?'Use normal driving':'Enable reckless driving','transportSettings',{setting:'reckless',enabled:!data!.reckless},!online.length))}
        </div>
        {link('Fleet','Fleet','Buy or manage vehicles',CarFront)}
        <details className="disclosure"><summary>Saved destinations</summary>
          {rows(data!.destinations).map((v,i)=>entry(v.label,'Preset',action('Go','drive',{mode:'preset',choice:i+1},!chauffeur),i))}
          {rows(data!.saved).map((v,i)=>entry(v.label,'Saved location',<div className="actions">{action('Go','drive',{mode:'saved',choice:i+1},!chauffeur)}{action('Remove','removePoint',{choice:i+1})}</div>,i))}
          <label className="field">Current location<input maxLength={36} value={form} onChange={e=>setForm(e.target.value)} placeholder="Location name"/></label>
          {action('Save location','savePoint',{label:form},!form.trim())}
        </details>
      </>;
      case 'Fleet': return <>{title('Agency vehicles')}{fleet.length?fleet.map(v=>entry(v.label,`${v.deployed?'Deployed':'Stored'} · ${Math.round(v.condition/10)}%`,<div className="actions">
        {action(v.deployed?'Store':'Deploy',v.deployed?'storeVehicle':'deployVehicle',{vehicle:v.id},!v.deployed&&v.condition<250)}
        {!v.deployed&&action('Repair','repair',{vehicle:v.id},v.condition>=1000)}</div>,v.id)):empty('No fleet vehicles purchased.')}
        {title('Vehicle catalog')}{rows(data!.fleetCatalog).map((v,i)=>entry(v.label,`${v.seats} passenger seats`,<button className="action" disabled={busy||data!.balance<v.price} onClick={()=>confirm(`Purchase ${v.label} for ${money(v.price)}?`,'buyVehicle',{choice:i+1})}>{money(v.price)}</button>,i))}</>;
      case 'Agency': return <>{entry(data!.name,`Level ${data!.level} · ${data!.reputation} reputation`)}
        {link('Finances','Finances',`${money(data!.balance)} balance · payroll and deposits`,CircleDollarSign)}
        {link('Contracts','Contracts','Accept and track security assignments',BriefcaseBusiness)}
        <details className="disclosure"><summary>More office options</summary>
        {link('Reports','Reports','Review incidents and agency activity',History)}
        {link('Notifications','Notifications','See recent team updates',Bell)}
        {link('Settings','Settings','Adjust motion and notifications',Settings2)}
        </details>
        <details className="disclosure"><summary>Agency name and upgrades</summary><label className="field">Agency name<input value={form} onChange={e=>setForm(e.target.value)} placeholder={data!.name} maxLength={36}/></label>{action('Save name','rename',{name:form},form.trim().length<3)}
        {title('Agency upgrades')}{data!.levelPrice&&entry('Expand agency capacity',`Upgrade to level ${data!.level+1}`,<button className="action" disabled={busy||data!.balance<data!.levelPrice} onClick={()=>confirm(`Upgrade the agency for ${money(data!.levelPrice!)}?`,'upgrade',{upgrade:'agency'})}>{money(data!.levelPrice)}</button>)}
        {Object.entries(data!.upgradeCatalog).map(([key,u])=>entry(u.label,data!.upgrades[key]?'Installed':`Requires agency level ${u.min}`,<button className="action" disabled={busy||data!.upgrades[key]||data!.level<u.min||data!.balance<u.cost} onClick={()=>confirm(`Purchase ${u.label} for ${money(u.cost)}?`,'upgrade',{upgrade:key})}>{money(u.cost)}</button>,key))}</details></>;
      case 'Training': return guards.length?guards.map(g=><div className="card" key={g.id}><h2>{g.name}</h2><p>{g.trainingUntil?`Completes ${stamp(g.trainingUntil)}`:`${human(g.state)} · ${money(data!.trainingPrice)} per course`}</p><div className="actions">{Object.entries(data!.courses).map(([key,label])=><button className="action" key={key} disabled={busy||g.active||!g.eligible} onClick={()=>confirm(`Start ${label} training for ${g.name}?`,'train',{guard:g.id,course:key})}>{label}</button>)}</div></div>):empty('Recruit personnel to assign training.');
      case 'Contracts': return <>{data!.contract && <div className="card"><h2>{rows(data!.contracts)[data!.contract.spec-1]?.label}</h2><p>{data!.contract.progress} seconds secured. Stay at the marked site with a deployed guard.</p>{action('Cancel assignment','cancelContract')}</div>}
        {rows(data!.contracts).map((v,i)=>entry(v.label,`${money(v.reward)} reward · ${v.hold}s on site`,action('Accept','contract',{choice:i+1},!!data!.contract||data!.nextContract>data!.time||data!.active===0||data!.level<v.minAgency||data!.reputation<v.minAgency-1),i))}</>;
      case 'Recovery': {const patients=guards.filter(g=>g.deceased||(g.recoveryUntil??0)>data!.time);return patients.length?patients.map(g=>entry(g.name,guardStatus(g),g.deceased?<button className="action" onClick={()=>go('Recruitment')}>Replace</button>:action('Priority care','recover',{guard:g.id},recoveryLeft(g)===0),g.id)):empty('No personnel in recovery.');}
      case 'Finances': return <><div className="card"><div className="eyebrow">AGENCY BALANCE</div><h2 className="balance">{money(data!.balance)}</h2><div className="actions">{rows(data!.depositAmounts).map((v,i)=><button className="action" disabled={busy} key={v} onClick={()=>confirm(`Deposit ${money(v)} from your Qbox bank balance?`,'deposit',{choice:i+1})}>+ {money(v)}</button>)}</div></div>
        {title('Payroll')}{guards.filter(g=>!g.deceased).map(g=>entry(g.name,g.unpaidSince?`Overdue · ${money(g.salary)}`:`${money(g.salary)} · next due ${stamp(g.nextPay)}`,g.unpaidSince?action('Pay','salary',{guard:g.id}):undefined,g.id))}
        {title('Transactions')}{history(rows(data!.ledger))}</>;
      case 'Reports': return <>{history(reports)}</>;
      case 'Notifications': return <>{entry('Team status',data!.status)}{history(reports.slice(0,12))}</>;
      case 'Settings': return <>{entry('Interface motion','Animate phone transitions',action(data!.settings.motion?'On':'Off','settings',{key:'motion',value:!data!.settings.motion}))}{entry('Action notifications','Show successful action messages',action(data!.settings.alerts?'On':'Off','settings',{key:'alerts',value:!data!.settings.alerts}))}</>;
    }
  }

  const heading=page==='Guard'?guard?.name??'Guard':pageName[page]??tabs.find(tab=>tab.page===page)?.label??page;
  return <div className={`phone ${data.settings.motion?'motion':''}`} role="dialog" aria-label="TBY Security Phone">
    <header className="phone-header">
      <div className="phone-brand"><Shield size={19}/><span>TBY Security</span></div>
      <button aria-label="Close security phone" className="icon-button close" onClick={close}><X size={20}/></button>
    </header>
    <nav aria-label="Security phone">{tabs.map(({page:p,label,icon:Icon})=>
      <button key={p} aria-current={activeTab===p?'page':undefined} className={activeTab===p?'active':''} onClick={()=>switchTab(p)}><Icon size={18}/><span>{label}</span></button>
    )}</nav>
    <section className="phone-content" aria-label={heading}>
      <div className="view-heading">
        {trail.length>0&&<button aria-label="Back" className="icon-button back" onClick={back}><ArrowLeft size={17}/></button>}
        <h1>{heading}</h1>
      </div>
      <main ref={content} key={`${page}:${page==='Guard'?selected:''}`} aria-busy={busy}>{render()}</main>
    </section>
    {message&&<div role={message.error?'alert':'status'} className={`toast ${message.error?'error':''}`}>{message.text}<button aria-label="Dismiss notification" onClick={()=>setMessage(undefined)}><X size={15}/></button></div>}
    {confirmation&&<div className="modal-shade"><div role="alertdialog" aria-label="Confirm action" className="modal"><h2>{confirmation.text}</h2><div className="actions"><button autoFocus className="action" onClick={()=>setConfirmation(undefined)}>Cancel</button><button className="primary" disabled={busy} onClick={()=>{confirmation.run();setConfirmation(undefined);}}>Confirm</button></div></div></div>}
  </div>;
}

createRoot(document.getElementById('root')!).render(<App/>);

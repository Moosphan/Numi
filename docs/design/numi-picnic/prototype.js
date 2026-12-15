const pages=['明细','洞悉','计划','我的'], symbols=['home','insights','plans','my']
const tones=[['柑橘晴天','#ff9c39','#ffebb1'],['青提草地','#81b65f','#d9efbc'],['海盐汽水','#68a7d8','#cbe9ff'],['蜜桃花期','#f18c89','#ffdbd8']]
const sets=['功能扩展','数据管理','外观设置','安全中心','通知管理','AI 实验室']
const descriptions=['设置预算、计划和扣费确认','管理账本、账户与备份','切换主题、明暗模式和语言','设置隐私锁和金额保护','设置订阅和分期提醒','配置智能记账和快捷指令']
const tiles=['feature','data','look','shield','bell','spark'], shades=['','blue','purple','alt','gold','pink']
const destinations=[
 ['计划','计划设置'],
 ['账本管理','分类管理','账户管理','多币种','iCloud 同步','导入与导出','本地备份'],
 ['语言','主题'],
 ['隐私锁','后台自动模糊','隐藏金额'],
 ['订阅提醒','分期提醒'],
 ['AI 服务配置','Siri 快捷指令']
]
const categories=['餐饮','交通','购物','住房','水果','饮品','娱乐','旅行','运动','服饰','数码','学习','宠物','医疗','家居','其他']

const names=categories.concat(['工资','奖金','报销','稿费','利息','其他收入','转账'])
const accounts=['微信支付','支付宝','银行卡','现金']
const seed=[
 [0,38,'12:28',0,'牛油果吐司',0],[1,16.8,'09:15',1,'上班打车',0],[5,22,'08:46',0,'珍珠奶茶',0],
 [2,128.5,'20:03',1,'超市采购',1],[19,800,'15:10',2,'设计稿费',1],[6,56,'13:42',0,'电影票',1],
 [8,45,'18:22',1,'球场费',2],[0,58,'11:30',0,'午餐',2]
]
const settings={theme:0,mode:1,privacy:[false,true,false],horizon:30,confirm:true}
let group=0, screens=[], records=seed.slice(), added=0
const currency=n=>Math.abs(n).toLocaleString('en-US',{minimumFractionDigits:2,maximumFractionDigits:2})
const hidden=()=>settings.privacy[2]
const cash=n=>hidden()?'••••':(n<0?'−':'')+'¥'+currency(n)
const amount=n=>hidden()?'••••':(n<0?'−':'')+'<i>¥</i>'+currency(n).slice(0,-3)+'<em>'+currency(n).slice(-3)+'</em>'
const expense=()=>3286.8+records.slice(0,added).reduce((n,r)=>n+(r[0]<16?r[1]:0),0)
const income=()=>12600+records.slice(0,added).reduce((n,r)=>n+(r[0]>=16&&r[0]<22?r[1]:0),0)
const btn=(action,content,cls='',label='')=>`<button class="${cls}" data-action="${action}" ${label?'aria-label="'+label+'"':''}>${buttonArt(action,cls)}${content}</button>`
function buttonArt(action,cls){
 if(cls==='primary'||cls==='secondary'){
 const glyph={save:'flower',again:'again',changes:'batch',parse:'spark'}[action]
 return paperEdge('action')+(glyph?icon(glyph,23):'')
 }
 if(cls==='pill'||cls==='pill flex')return paperEdge('pill')
 if(cls==='selected'&&!action.startsWith('distribution'))return paperEdge('ring')
 if(cls==='round'&&['previous','back','close'].includes(action))return paperEdge('circle')
 return ''
}
const round=(action,symbol,label)=>btn(action,icon(symbol,25),'round',label)
const info=(title,detail='')=>`<div class="info"><h3>${title}</h3>${detail?'<div class="meta">'+detail+'</div>':''}</div>`
const sym=(name,tint='')=>`<span class="symbol ${tint}">${icon(name,29)}</span>`
const pic=i=>'<span class="typepic">'+(i<22?sticker(i<16?i:[22,23,24,25,26,27][i-16]):icon('repeat',26))+'</span>'
const row=(a,lead,title,detail='',tail=icon('right',16),cls='')=>btn(a,lead+info(title,detail)+tail,'row '+cls)
const checked=(on=true)=>`<span class="check ${on?'':'no'}">${paperEdge('circle')}${on?icon('check',18):''}</span>`
const toggle=on=>`<span class="switch ${on?'yes':''}">${switchArt(on)}</span>`
const section=(title,end='')=>`<div class="section">${title}${end}</div>`
const segment=(titles,idx,key)=>`<div class="segment">${paperEdge("track")}${titles.map((t,i)=>btn(key+i,t,i===idx?'selected':'')).join('')}</div>`
const titlebar=(title,extra='')=>`<div class="toolbar"><h1>${title}</h1>${extra}</div>`
const backBar=title=>`<div class="toolbar">${round('back','back','返回')}<h2>${title}</h2><div style="width:44px"></div></div>`
const sheet=(title,content,back=false)=>`<div class="panel"><div class="sheet">${svgArt('393 30','<path d="M-2 29Q5 2 32 3Q85 2 134 4T235 3Q285 4 361 3Q385 2 395 29" fill="none" stroke="var(--outline)" stroke-width="2.2"/><path d="M172 15Q194 12 220 15" fill="none" stroke="var(--dim)" stroke-width="4.5"/>','sheet-rim')}<div class="toolbar">${back?round('previous','back','返回'):'<div></div>'}<h2>${title}</h2>${round('close','close','关闭')}</div>${content}</div></div>`
const dot=c=>`<span class="colour" style="--sw:${c}">${paperEdge('circle')}</span>`
const escapeText=t=>t.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
function dock(s){
 if(s.batch)return '<div class="finish">'+btn('changes','修改分类 · 已选 '+s.batch.size+' 笔','primary')+'</div>'
 return `<div class="finish"><nav>${pages.map((t,i)=>(i===2?btn('add',plus,'fab','记一笔'):'')+btn('tab'+i,sticker(28+i)+t,i===s.tab?'active':'')).join('')}</nav></div>`
}
function entry(i,s){
 const [cat,n,time,acc,note]=records[i]
 const positive=cat>=16&&cat!==22
 return row(s.batch?'select'+i:'record'+i,(s.batch?checked(s.batch.has(i)):'')+pic(cat),names[cat],time+' · '+accounts[acc]+(note?' · '+escapeText(note):''),`<span class="amt ${positive?'green':''}">${hidden()?'••••':(positive?'+':cat===22?'':'−')+currency(n)}</span>`)
}
function home(s){
 const out=expense(),inc=income()
 const days=['今天','昨天','周六']
 return `<div class="land stub"><div class="toolbar">${btn('ledger',sticker(28)+'日常账本'+icon('down',16,2.6),'large flex')}
 <div class="flex">${s.batch?btn('done','完成','pill'):btn('period','12 月'+icon('down',15),'pill flex')+round('search','search','搜索账单')}</div></div>
 <div class="hero">${meadow(0)}<div class="flex">本月支出 ${btn('hide',icon(hidden()?'hidden':'eye',21),'center','切换金额可见性')}</div>
 <div class="num">${amount(out)}</div></div></div><div class="twins"><div><small>收入</small><b>${cash(inc)}</b></div><div><small>结余</small><b>${cash(inc-out)}</b></div></div>
 ${days.map((d,j)=>{
 const rows=records.map((r,i)=>r[5]===j?i:-1).filter(i=>i>=0)
 const sum=plus=>rows.reduce((v,i)=>v+((plus?records[i][0]>=16&&records[i][0]<22:records[i][0]<16)?records[i][1]:0),0)
 return `<div class="date"><div><mark>${d}</mark><span>12/${14-j}</span></div><small>${sum(1)?'收 '+cash(sum(1))+'　':''}支 ${cash(sum(0))}</small></div><div class="paper">${rows.map(i=>entry(i,s)).join('')}</div>`
 }).join('')}`
}
function insights(s){
 const [out,inc,count,period]=[[expense()-3210,income()-12600,3+added,'12 月 14 日'],[expense()-3210,income()-12600,3+added,'12 月 14–20 日'],[expense(),income(),46+added,'2026 年 12 月'],[12032.7,38800,132,'2026 年第 4 季度'],[50875,156000,558,'2026 年']][s.span]
 const positive=s.distribution===1
 const parts=positive?[82,10,6,2]:s.span<2?[49.48,28.65,21.87]:[36,24,18,13,9]
 const keys=positive?[16,17,19,21]:s.span<2?[0,5,1]:[0,2,1,6,15]
 const total=positive?inc:out
 const days=[141,320,160,240,79,425,189,113,220,194,580.5,364.0,184.5,Math.round((out-3210)*100)/100]
 const peak=Math.max(...days)
 return '<div class="land sky">'+titlebar('洞悉','<div class="flex">'+btn('dates',period+icon('down',14),'pill flex')+round('filters','filter','高级选项')+'</div>')+
 segment(['日','周','月','季','年'],s.span,'span')+
 `<div class="audit">${meadow(1)}<div class="flex">支出合计 <small> / ${count} 笔</small></div><div class="num">${amount(out)}</div>
 </div></div><div class="flex auditSub">收入 ${cash(inc)}　结余 ${cash(inc-out)}</div>
 ${s.span===2&&!hidden()?`<div class="bars">${days.map((d,i)=>`<div class="day ${d===peak?'peak':''}" style="--h:${d/peak*78}px">${d===peak?'<b>'+cash(d)+'</b>':''}<i></i><small>${i+1}</small></div>`).join('')}</div>`:''}
 <div class="paper"><div class="flex subtabs">${['支出分布','收入分布'].map((t,i)=>btn('distribution'+i,t,s.distribution===i?'selected':'')).join('')}</div>
 ${total?keys.map((c,i)=>btn('category'+c,pic(c)+`<div class="info"><div class="between"><h3>${names[c]} <small>${parts[i]}%</small></h3><b class="amt">${cash(parts[i]*total/100)}</b></div><div class="rank"><div style="width:${100*parts[i]/Math.max(...parts)}%"></div></div></div>`,'row ranking')).join(''):'<p class="hint">这段时间暂无收入记录</p>'}</div>`
}
function plans(){
 const out=expense(), percent=Math.min(100,Math.round(out/60))
 const total=settings.horizon===30?424:settings.horizon===90?1272:2688
 return '<div class="land planning">'+titlebar('计划',round('newPlan','add','新增计划'))+
 `<div class="budget">${meadow(2)}<div class="flex">本月${out>6000?'超出':'剩余'}预算 ${btn('budget',icon('pen',20),'muted','编辑预算')}</div>
 <div class="num">${amount(Math.abs(6000-out))}</div>
 <small>月预算 ${cash(6000)}</small></div></div>
 <div class="measure" style="--pct:${hidden()?0:percent}%"><div class="track">${paperEdge('track')}<i></i><span>${sticker(4)}</span></div>
 <div class="between"><small>已用 ${hidden()?'••':percent+'%'}</small><small>日均可用 ${cash(Math.max(0,(6000-out)/18))}</small></div></div>
 ${btn('forecast',`<div class="between"><h2>未来 ${settings.horizon} 天待付</h2><div class="flex"><b>${cash(total)}</b>${icon('right',15)}</div></div>`,'predict')}
 <div class="timeline">${['Apple Music','iCloud+','iPad Air'].map((name,i)=>row(['music','icloud','ipad'][i],'<time>12 / '+[16,22,28][i]+'</time><i></i>',name,['订阅 · 每月','订阅 · 每月','分期 · 第 7 / 12 期'][i],'<b class="amt">'+cash([11,13,400][i])+'</b>')).join('')}</div>
 ${section('其他预算',btn('budgets','查看全部 '+icon('right',13),'tiny flex'))}
 <div class="paper">${row('budget',pic(0),'餐饮预算','已用 '+cash(out*.36),'<b class="amt">'+cash(1800)+'</b>')}</div>
 ${section('订阅与分期')}<div class="paper">${row('music',sym('music'),'Apple Music','每月',cash(11))}${row('icloud',sym('cloud'),'iCloud+','每月',cash(13))}${row('ipad',sym('card'),'iPad Air','分期',cash(400))}</div>`
}
function pass(){
 return meadow(3)+'<b>Numi Pro</b><div class="activePro">'+paperEdge('pill')+icon('check',14,2.7)+' 已激活</div><p class="flex">查看会员权益 '+icon('right',13)+'</p>'
}
function mine(){
 return '<div class="land profile">'+titlebar('我的',round('hide',hidden()?'hidden':'eye','切换金额可见性'))+
 btn('pro',pass(),'member')+'</div>'+
 `<div class="stats">${['记账天数','日均支出','最大支出分类'].map((t,i)=>`<div><b>${['286',cash(177.88),'餐饮'][i]}</b><small>${t}</small></div>`).join('')}</div>
 ${sets.map((t,i)=>row('set'+i,sticker(16+i),t,descriptions[i],icon('right',16),'setting')).join('')}`
}
function subpage(s){
 const page=s.sub
 if(page==='theme'){
 return backBar('主题')+section('外观模式')+segment(['跟随系统','浅色','深色'],settings.mode,'mode')+
 section('主题样式')+`<div class="paper">${tones.map(([name,c,c2],i)=>row('tone'+i,`<div class="choice">${dot(c2)}${dot(c)}</div>`,name,['橘子和奶油黄','嫩绿和浅青色','海蓝和晴空蓝','桃红和樱花粉'][i],(i!==1?'<span class="tag">Pro</span>':'')+checked(settings.theme===i))).join('')}</div>
 ${section('效果预览')}<div class="hero">${meadow(0)}<div class="flex">本月支出</div><div class="num">${amount(expense())}</div><small>日常账本</small></div>`
 }
 if(page==='pref')return backBar('计划设置')+section('待付预测范围')+segment(['30 天','90 天','365 天'],[30,90,365].indexOf(settings.horizon),'days')+section('订阅扣费')+'<div class="paper">'+row('confirm',sym('repeat'),'扣费需要确认','确认后再记入账本',toggle(settings.confirm))+'</div>'
 if(page==='pro')return backBar('会员权益')+`<div class="member standalone">${pass()}</div>`+section('已解锁权益')+'<div class="paper">'+['更多账本与账户','更多订阅与分期','高级主题','加密备份'].map((t,i)=>row('demo',sym(['book','plans','look','shield'][i],shades[i]),t,'',checked())).join('')+'</div>'
 if(page==='search')return backBar('搜索账单')+'<label class="field">'+paperEdge('field')+icon('search',22)+'<input type="search" class="input" placeholder="搜索分类、备注或金额" aria-label="搜索账单"></label>'+section('账单明细')+'<div class="paper results">'+matches(s,'')+'</div>'
 const idx=Number(page.slice(3))
 const links=[['goPlans','pref'],[],['language','theme'],['protect0','protect1','hide'],[],[]]
 const pics=[['plans','filter'],['book','feature','wallet','repeat','cloud','share','shield'],['book','look'],['shield','eye','hidden'],['repeat','card'],['spark','music']]
 return backBar(sets[idx])+section(descriptions[idx])+'<div class="paper">'+destinations[idx].map((t,i)=>{
 const extra=idx===2?(i?tones[settings.theme][0]:'简体中文'):idx===4?'提前 1 天':''
 return row(links[idx][i]||'demo',sym(pics[idx][i],shades[idx]),t,'',idx===3?toggle(settings.privacy[i]):'<small>'+extra+'</small>'+icon('right',15))
 }).join('')+'</div>'
}
function matches(s,q){
 return records.map((r,i)=>(names[r[0]]+r[1]+r[4]).includes(q)?entry(i,s):'').join('')||'<p class="hint">没有匹配的记录</p>'
}
function grid(cats,key){
 return '<div class="grid">'+cats.map(i=>btn(key+i,pic(i)+names[i],'tile')).join('')+'</div>'
}
function overlays(s){
 const p=s.popup
 if(!p)return ''
 if(p==='add')return sheet('记一笔',segment(['支出','收入','转账'],s.kind,'kind')+
 row('ai',bunny(0),'AI 快速记账','用一句话描述这笔收支',icon('right',16),'setting')+
 section(['支出分类','收入分类','账户间转账'][s.kind])+grid(s.kind===0?categories.map((_,i)=>i):s.kind===1?[16,17,18,19,20,21]:[22],'pick'))
 if(p==='edit')return sheet('记一笔',`<div class="paper block" style="margin-top:0">
 <div class="between">${btn('add',pic(s.cat)+'<h3>'+names[s.cat]+'</h3>'+icon('down',14),'flex')}${btn('demo','CNY '+icon('down',14),'pill flex')}</div>
 <div class="num" style="margin:17px 0 10px">¥ <span class="value">${s.value||'0.00'}</span></div>
 <label class="note">${icon("pen",20)}<input maxlength="32" class="input" placeholder="添加备注" aria-label="备注" value="${escapeText(s.note)}"></label>
 </div><div class="flex account-chips">${btn('account',icon('wallet',23)+accounts[s.acc]+icon('down',13),'pill flex')}${btn('demo',icon('plans',23)+'今天','pill flex')}${s.cat===22?btn('target','转入'+accounts[s.to],'pill'):''}</div>
 <div class="keypad">${'123456789.0⌫'.split('').map((x,i)=>btn('key'+x,keyArt(x,i),'',x==='⌫'?'退格':x)).join('')}</div>
 <div class="buttons">${btn('again','保存并再记','secondary')}${btn('save','保存','primary')}</div>`,true)
 if(p==='ai')return sheet('AI 快速记账','<p class="hint">输入一句话，预览解析后的账单。</p><label class="field">'+paperEdge('field')+icon('pen',22)+'<input class="input" value="今天午餐 38 元，微信支付" aria-label="记账描述" readonly></label>'+btn('parse','预览记账结果','primary'),true)
 if(p==='account'||p==='target')return sheet('选择账户','<div class="paper">'+accounts.map((t,i)=>row('acc'+i,sym('wallet'),t,'',checked((p==='target'?s.to:s.acc)===i))).join('')+'</div>')
 if(p==='changes')return sheet('修改支出分类',grid(categories.map((_,i)=>i),'change'))
 if(p==='context'||p==='detail'){
 const r=records[s.current]
 const summary=row('detail',pic(r[0]),names[r[0]],accounts[r[3]]+' · '+escapeText(r[4]),'<b class="amt">'+cash(r[1])+'</b>')
 return sheet(p==='detail'?'账单详情':'账单操作','<div class="paper">'+summary+'</div><div class="paper actions" style="margin-top:12px">'+['编辑','分享','批量编辑','删除'].map((t,i)=>i===2&&p==='detail'?'':btn(i===2?'batch':'demo',icon(['pen','share','batch','trash'][i],26)+t,'row '+(i===3?'danger':''))).join('')+'</div>')
 }
 if(p==='forecast')return sheet('未来 '+settings.horizon+' 天待付',section('最近三笔')+'<div class="paper">'+['Apple Music','iCloud+','iPad Air'].map((t,i)=>row(['music','icloud','ipad'][i],sym(['music','cloud','card'][i],shades[i]),t,'12 月 '+[16,22,28][i]+' 日','<b>'+cash([11,13,400][i])+'</b>')).join('')+'</div>')
 if(p.startsWith('category')){
 const cat=Number(p.slice(8))
 return sheet(names[cat]+'明细','<div class="paper">'+(records.map((r,i)=>r[0]===cat?entry(i,s):'').join('')||'<p class="hint">暂无示例记录</p>')+'</div>')
 }
 const lists={
 period:['统计周期','周','月','季度','年'],ledger:['切换账本','日常账本','旅行账本'],dates:['统计区间','日','周','月','季','年'],
 filters:['高级选项','按账户筛选','自定义区间','调整模块顺序','导出报表'],
 newPlan:['新增计划','新增预算','新增订阅','新增分期'],budget:['编辑预算','预算金额','预算范围','余额顺延'],
 budgets:['预算','月预算','周预算','餐饮预算'],music:['Apple Music','每月 ¥11.00','下次扣费　12 月 16 日','提醒设置'],icloud:['iCloud+','每月 ¥13.00','下次扣费　12 月 22 日','提醒设置'],
 ipad:['iPad Air','已还 6 / 12 期','每期 ¥400.00','下次还款　12 月 28 日'],language:['语言','跟随系统','简体中文','繁體中文','English','日本語']
 }
 const [t,...items]=lists[p]
 return sheet(t,'<div class="paper">'+items.map((x,i)=>row(p==='dates'?'span'+i:'demo','',hidden()?x.replace(/¥[\\d.]+/,'••••'):x,'',p==='dates'?checked(i===s.span):icon('right',15))).join('')+'</div>')
}

const main=document.querySelector('main')
const systemDark=matchMedia('(prefers-color-scheme:dark)')
function resize(){
 document.querySelectorAll('.frame').forEach(f=>{
 const scale=f.clientWidth/393
 f.style.height=scale*852+'px'
 f.firstChild.style.transform='scale('+scale+') translateX(-50%)'
 })
}
function setup(n){
 group=n
 screens=[0,1,2,3].map(key=>({key,tab:n===0?key:n===1?0:3,span:2,distribution:0,kind:0,cat:0,current:0,acc:0,to:2,note:'',value:'',sub:null,popup:null}))
 if(n===1){
 screens[0].popup='add'
 Object.assign(screens[1],{popup:'edit',value:'38.00',note:'午餐'})
 screens[2].popup='context'
 screens[3].batch=new Set([0,1])
 }
 if(n===2){
 screens[0].sub='pref'
 screens[1].sub='set1'
 screens[2].sub='theme'
 screens[3].opposite=true
 }
 main.innerHTML=screens.map((s,i)=>'<div class="frame"><section aria-label="预览 '+(i+1)+'" class="phone"></section></div>').join('')
 render()
}
function render(focused=-1,resetScroll=false){
 const dark=settings.mode===2||settings.mode===0&&systemDark.matches
 document.body.dataset.tone=settings.theme
 document.body.classList.toggle('night',dark)
 document.querySelector('#groups').innerHTML=['主页面','记账与编辑','设置与主题'].map((t,i)=>btn('group'+i,t,group===i?'chosen':'')).join('')
 document.querySelector('footer span').textContent=group===2&&screens[3].opposite?'右侧为反向明暗对照，切换明暗后四屏同步':'点击底部导航切换页面，长按账单打开菜单'
 document.querySelector('#tools').innerHTML=tones.map(([t,c],i)=>`<button data-action="tone${i}" aria-label="${t}" class="dot ${i===settings.theme?'on':''}" style="--sw:${c}"></button>`).join('')+round('dark',dark?'sun':'moon','切换明暗模式')
 screens.forEach((s,k)=>{
 const phone=main.children[k].firstChild
 const pos=phone.querySelector('.scroll')?.scrollTop||0
 phone.classList.toggle('dark',s.opposite?!dark:dark)
 const html=s.sub?subpage(s):[()=>home(s,k),()=>insights(s),plans,()=>mine(k)][s.tab]()
 phone.innerHTML=statusBar+'<div class="scroll" '+(s.popup?'inert':'')+'>'+html+'</div>'+(!s.sub&&!s.popup?dock(s):'')+overlays(s)
 phone.querySelectorAll('.num').forEach(el=>el.classList.toggle('long',el.textContent.length>10))
 if(!resetScroll||k!==focused)phone.querySelector('.scroll').scrollTop=pos
 })
 resize()
}
function toast(k,t){
 const el=document.createElement('div')
 el.className='toast';if(t==='已入账')el.innerHTML=bunny(0)+'<b>'+t+'</b>'
 else el.textContent=t
 el.role='status'
 main.children[k].firstChild.append(el)
 setTimeout(()=>el.remove(),1600)
}
function indexOfFrame(el){return [...main.children].indexOf(el.closest('.frame'))}
function handle(a,k){
 const s=screens[k]
 const n=Number(a.match(/\d+$/)?.[0])
 let fresh=false, message=''
 if(a.startsWith('group'))return setup(n)
 if(a.startsWith('tone'))settings.theme=n
 else if(a.startsWith('mode')){settings.mode=n;screens.forEach(v=>v.opposite=false)}
 else if(a==='dark'){settings.mode=(settings.mode===2||settings.mode===0&&systemDark.matches)?1:2;screens.forEach(v=>v.opposite=false)}
 else if(a==='hide')settings.privacy[2]=!hidden()
 else if(a.startsWith('protect'))settings.privacy[n]=!settings.privacy[n]
 else if(a==='confirm')settings.confirm=!settings.confirm
 else if(a.startsWith('days'))settings.horizon=[30,90,365][n]
 else if(a.startsWith('tab')||a==='goPlans'){
 s.tab=a==='goPlans'?2:n;s.sub=null;s.popup=null;fresh=true
 }
 else if(sets.some((_,i)=>a==='set'+i)||['theme','pref','pro','search'].includes(a)){
 s.sub=a;fresh=true
 }
 else if(a==='back'){s.sub=s.sub==='theme'?'set2':s.sub==='pref'?'set0':null;fresh=true}
 else if(a.startsWith('span')){s.span=n;s.popup=null}
 else if(a.startsWith('distribution'))s.distribution=n
 else if(a==='close'){s.popup=null}
 else if(a==='previous'||a==='add'){s.popup='add';s.value='';s.note=''}
 else if(a.startsWith('kind'))s.kind=n
 else if(a.startsWith('pick')){s.cat=n;s.popup='edit'}
 else if(a==='parse'){s.cat=0;s.value='38.00';s.note='午餐';s.acc=0;s.popup='edit'}
 else if(a.startsWith('key')){
 const x=a.slice(3)
 let v=x==='⌫'?s.value.slice(0,-1):s.value+x
 if(v==='.')v='0.'
 if(/^\d{0,8}(\.\d{0,2})?$/.test(v))s.value=v.replace(/^0(?=\d)/,'')
 main.children[k].querySelector('.value').textContent=s.value||'0.00'
 return
 }
 else if(/^acc\d/.test(a)){if(s.popup==='account')s.acc=n;else s.to=n;s.popup='edit'}
 else if(a==='again'||a==='save'){
 if(!(Number(s.value)>0))return toast(k,'请输入有效金额')
 if(Number(s.value)>99999.99)return toast(k,'预览金额上限为 99,999.99')
 if(s.cat===22&&s.acc===s.to)return toast(k,'请选择不同的转入账户')
 records.unshift([s.cat,Number(s.value),'14:30',s.acc,s.cat===22?'转入'+accounts[s.to]:s.note,0]);added++
 screens.forEach(v=>{v.current++;if(v.batch)v.batch=new Set([...v.batch].map(i=>i+1))})
 s.popup=a==='again'?'add':null;s.sub=null;s.tab=0;s.batch=null;s.note='';s.value='';fresh=true;message='已入账'
 }
 else if(a.startsWith('record')){s.current=n;s.popup='detail'}
 else if(a==='batch'){s.batch=new Set([s.current]);s.popup=null;s.sub=null}
 else if(a.startsWith('select')){if(s.batch.has(n))s.batch.delete(n);else s.batch.add(n)}
 else if(a==='done')s.batch=null
 else if(a==='changes'){
 if(!s.batch.size)return toast(k,'请先选择账单')
 if([...s.batch].some(i=>records[i][0]>=16))return toast(k,'示例仅支持批量修改支出')
 s.popup='changes'
 }
 else if(a.startsWith('change')){
 s.batch.forEach(i=>{records[i]=[n,...records[i].slice(1)]});s.batch=null;s.popup=null;message='已更新示例分类'
 }
 else if(a==='demo')return toast(k,'此处仅展示入口')
 else s.popup=a
 render(k,fresh)
 if(message)toast(k,message)
}
document.addEventListener('input',e=>{
 const k=indexOfFrame(e.target),s=screens[k]
 if(!s)return
 if(s.popup==='edit')s.note=e.target.value
 if(s.sub==='search')main.children[k].querySelector('.results').innerHTML=matches(s,e.target.value)
})
let timer,hold
function cancel(){clearTimeout(timer)}
function menu(el){
 cancel()
 const k=indexOfFrame(el)
 screens[k].current=Number(el.dataset.action.slice(6))
 screens[k].popup='context';hold=Date.now();render(k)
}
document.addEventListener('pointerdown',e=>{
 hold=undefined
 const el=e.target.closest('[data-action^="record"]')
 if(el&&e.button===0)timer=setTimeout(()=>menu(el),500)
})
for(const event of ['pointerup','pointercancel','pointerleave','scroll'])document.addEventListener(event,cancel,true)
document.addEventListener('contextmenu',e=>{
 const el=e.target.closest('[data-action^="record"]')
 if(el){e.preventDefault();menu(el)}
})
document.addEventListener('click',e=>{
 if(Date.now()-hold<250)return
 const b=e.target.closest('button')
 if(b?.id==='reset'){location.reload();return}
 if(e.target.classList.contains('panel'))handle('close',indexOfFrame(e.target))
 if(b?.dataset.action)handle(b.dataset.action,indexOfFrame(b))
})
window.addEventListener('resize',resize)
systemDark.addEventListener('change',()=>render())
setup(({record:1,settings:2})[location.hash.slice(1)]||0)

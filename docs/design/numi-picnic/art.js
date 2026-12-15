// Compact pictograms. Painted areas and the enclosing line are drawn separately.
const drawings={
 search:`<path fill="#bde2ef" d="M10 2C1 2 0 15 8 17S21 3 10 2Z"/><path d="m15 15 2 2"/><path d="M15 18l3-3 4 4q1 2-2 3Z" fill="var(--a,#ff9c39)"/><path d="M6 9q0-2 2-3" stroke="white"/>`,
 eye:`<path fill="#fff9e9" d="M1.4 13Q11-1 22.7 12 13 25 1.4 13Z"/><path fill="#704529" d="M11 9c-4 1-3 8 2 7 4-1 3-8-2-7Z"/><circle cx="13" cy="11" r="1.3" fill="white" stroke="none"/><path d="m6 8-2-2m7 0V3m6 4 2-2"/>`,
 hidden:`<path d="M2 10c6 8 14 8 20-1M6 14l-2 3m8-1v3m5-5 3 3" stroke-width="2.4"/>`,
 filter:`<path d="M2 7q8 .4 20-1M2 17q11-1 20 0"/><path fill="var(--a)" d="M15 3c-4 .5-4 8 .6 7S20 2 15 3Z"/><path fill="#b0ce78" d="M7 13c-5 1-4 8 .4 7.5S12 12 7 13Z"/>`,
 add:`<path d="M10 2q2-.9 4 0l.4 7.5 7-.3q1 1.5.3 4.6l-7.2.4-.1 7.3q-3 1-5 .2L9 14H2q-.6-2 0-4.4l7.5-.1Z" fill="var(--a)"/>`,
 down:`<path d="M5.4 9.5q4.6 3.4 6.6 6.1 3-3.4 6.5-6.7" stroke-width="3.1"/>`,
 right:`<path d="M8.7 5q4.6 3.6 6.5 6.6L8.9 19" stroke-width="3"/>`,
 back:`<path d="M11.3 4.3Q6 9 3 12.7l8.1 6.9m-7-7q7-.7 17-1" stroke-width="2.9"/>`,
 close:`<path d="M5.6 5Q14 14 19 18.7M18.8 4.6Q13 10 5 19.7" stroke-width="3"/>`,
 check:`<path d="M3.8 12.8q2.3 1.7 5.4 5.8Q14 12 20.3 5.5" stroke-width="3.2"/>`,
 erase:`<path d="M9 5Q15 4 21 5Q22 12 21 19L8 20 1.6 12.5Z" fill="#ffcab5"/><path d="m10.5 9 6 6m-.3-6-5.7 6"/>`,
 pen:`<path d="M2 22l2-7L16 2q2-1 6 5L9 20Z" fill="#ffbd55"/><path d="M4 15l5 5-7 2Z" fill="#ffefd4"/><path d="M13 5l3-3q3-1 6 5l-3 3Z" fill="#f99a8f"/>`,
 share:`<path d="M13 4v4Q4 8 2 20q5-6 11-5v5l9-9Z" fill="#acd7e8"/>`,
 batch:`<path d="M8 3q7-.5 12 0l1 15H8Z" fill="#a7c97a"/><path d="M3 6q7 0 14 1l-.2 14-14-.4Z" fill="#fff7dd"/><path d="m6 13 3 3 5-6" stroke="#688e3c" stroke-width="2.5"/>`,
 trash:`<path d="M5 7q0 6 1 14 7 .5 12-.2L19 7Z" fill="#ffa79c"/><path d="M3 7q7-1 18-.5M9 6l.3-3 5-.3.8 3M10 11v6m4-6v6"/>`,
 cloud:`<path fill="#bde3ee" d="M6 19C-1 19 0 9 6 9 6 1 19 2 19 10c6 1 4 9-1 9Z"/><path d="m9 9 1-1" stroke="white"/>`,
 repeat:`<path d="M2.8 11Q2 6 7 6l13-.4M17 2l4 4-4 4M21 13q1 5-4 5l-13 .3m3-4-4 4 4 4" stroke-width="2.5"/>`,
 card:`<path d="M2 6q10-2 20-1l-.3 14-19 .4Z" fill="#a2d5dc"/><path d="m3 10 18-.8M6 15h4"/>`,
 music:`<path d="M9 17 8 6l13-3-.6 12M9 9l11-2"/><path d="M9 15c-8-2-10 8-3 6q4-1 3-6ZM20 13c-8-1-8 7-3 6q5-1 3-6Z" fill="#f9a7a6"/>`,
 moon:`<path d="M20.8 14.2Q10 16 11 2C-1 4 0 20 11 21Q19 21 20.8 14Z" fill="#ffd562"/><path d="M18 3v6m-3-3h6"/>`,
 sun:`<path d="M11 6c-7 .6-7 13 1 12S21 5 11 6Z" fill="#ffd562"/><path d="M12 1v2m0 18v2M1 12h2m18 0h2M4 4l1.5 1.5m13 13L20 20M4 20l1.5-1.5m13-13L20 4"/>`,
 flower:`<path fill="#fffef3" d="M8 7C7-1 17-1 16 7 23 3 26 14 18 14 25 21 15 25 12 18 10 26 0 21 6 14-2 14 1 3 8 7Z"/><path fill="#ffc74d" d="M12 8q4 0 4 4c0 6-9 5-8 0q0-4 4-4Z" stroke-width="1.2"/>`,
 heart:`<path fill="#fa9a90" d="M12 21C-6 9 5-2 12 7 18-2 31 8 12 21Z"/>`,
 again:`<path d="M19 8C14 0 3 4 3 12s12 13 17 3M20 3v6l-6 .2M9 12h6m-3-3v6" stroke-width="2.5"/>`
}
const miniatures={wallet:22,book:28,plans:30,feature:16,shield:19,look:18,bell:20,spark:21,data:17,home:3,my:31,insights:29}
function icon(name,size=20){
 if(name in miniatures)return `<span class="mini" aria-hidden="true" style="--size:${size}px">${sticker(miniatures[name])}</span>`
 return `<svg class="pencil i-${name}" width="${size}" height="${size}" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.95" stroke-linecap="round" stroke-linejoin="round">${drawings[name]}</svg>`
}
const statusBar = `<div class="status">9:41<i></i><svg width="74" height="15" viewBox="0 0 74 15" fill="currentColor"><rect y="9" width="3" height="4" rx="1"/><rect x="4.5" y="7" width="3" height="6" rx="1"/><rect x="9" y="4" width="3" height="9" rx="1"/><rect x="13.5" y="1" width="3" height="12" rx="1"/><path d="M22 5q8-8 17 0l-2 2q-6.5-6-13 0Zm3.3 3.4q5-5 10.4 0l-2 2q-3-3-6.4 0Zm3.1 3.1q2.1-2 4.2 0l-2.1 2.2Z"/><rect x="45" y="1" width="25" height="13" rx="4" stroke="currentColor" opacity=".42" fill="none"/><rect x="46.8" y="2.8" width="21.4" height="9.4" rx="2.5"/><path opacity=".5" d="M71 5q4 2.5 0 5Z"/></svg></div>`


// Each crop is measured in source pixels. Keep the full, transparent artwork intact.
const cells=[
 [40,62,308,318],[327,75,623,309],[646,48,907,317],[932,54,1213,316],
 [44,365,307,638],[358,338,597,643],[619,399,920,625],[954,351,1207,641],
 [46,671,298,921],[317,670,619,909],[628,679,906,909],[921,686,1221,903],
 [29,961,314,1204],[328,957,607,1209],[635,939,898,1215],[926,959,1225,1220],
 [39,94,326,318],[344,56,614,317],[628,67,923,327],[957,53,1202,321],
 [60,352,297,622],[344,354,593,616],[630,363,910,609],[937,349,1216,611],
 [55,648,309,893],[351,643,591,895],[626,646,893,896],[933,654,1210,889],
 [43,932,308,1203],[333,940,599,1188],[614,928,903,1185],[906,912,1234,1192]
]
function sticker(i){
 const [x,y,x2,y2]=cells[i],d=Math.max(x2-x,y2-y)
 return `<span class="sticker" aria-hidden="true"><span style="width:${100*(x2-x)/d}%;height:${100*(y2-y)/d}%;background-image:url(${i<16?'food':'items'}.png);background-size:${125400/(x2-x)}% auto;background-position:${100*x/(1254-x2+x)}% ${100*y/(1254-y2+y)}%"></span></span>`
}
function bunny(i){
 return `<span aria-hidden="true" class="scene" style="background-position:${i%2*100}% ${i>1?100:0}%"></span>`
}
const daisy=(x,y,r,a=0)=>`<g transform="translate(${x} ${y}) rotate(${a}) scale(${r})"><path d="M0 16 Q3 13 0 0M1 12q8-7 9-4-2 5-9 4" stroke="#749558" fill="#95af5a" stroke-width="1.8"/><path d="M-3-4C-6-13 5-13 4-5 11-10 15 1 6 1 14 8 3 12 1 5-2 13-12 7-6 2-14 1-11-9-3-4Z" fill="#fffefa" stroke="#a48c54" stroke-width=".9"/><circle r="3.6" fill="#ffb62b"/></g>`
function meadow(i){
 return `<svg viewBox="0 0 393 99" class="meadow" aria-hidden="true"><g filter="url(#rough)">
 <path fill="var(--field)" d="M-5 54 Q32 43 88 59 T210 57 Q310 27 403 44V99H-5Z"/>
 <path d="M-4 68Q33 55 76 67Q116 75 189 64T301 54T400 49V99H-4Z" fill="var(--grass)"/>
 <g stroke="var(--leaf)" stroke-width="2.5" fill="none" stroke-linecap="round">${[[24,73],[109,77],[178,70],[219,65],[352,68],[387,50],[63,66]].map(([x,y])=>`<path d="M${x} ${y}l-3-4m7 2v-6m5 7l2-4"/>`).join('')}</g>
 ${daisy(12,53,.76,-25)+daisy(142,69,.49,15)+daisy(194,58,.8,-18)+daisy(375,49,1,14)+daisy(363,64,.56,-22)}
 <path d="M-3 82 Q30 80 47 83 T135 82 Q237 77 289 82 T399 79V105H-3Z" fill="var(--page)"/></g></svg>
 <svg class="cloud" aria-hidden="true" viewBox="0 0 103 40"><path d="M22 33Q4 32 9 24Q11 18 21 19C19 10 28 7 35 11C44 -3 64 2 63 15C71 11 81 17 78 23Q94 23 90 30Q88 35 22 33" fill="var(--cloud)" filter="url(#rough)"/></svg>${bunny(i)}`
}
const plus=`<svg width="62" height="64" viewBox="0 0 62 64" aria-hidden="true"><g filter="url(#rough)" stroke="#764323" stroke-width="2.4" stroke-linejoin="round"><path d="M30 13C7 12 3 26 4 38S16 60 32 59 59 52 58 35 45 10 30 13" fill="var(--a)"/><path d="M29 14q-2-9-15-10 2 9 15 10Q43 14 45 2 33 1 29 14" fill="#96bc61"/><path d="M30 25q0 9 1 21m-11-10 22-1" fill="none" stroke-width="4.8" stroke="#fffdf6" stroke-linecap="round"/><path d="M12 31l1-3m3-4 2-1" stroke="#fff1bf" stroke-linecap="round" fill="none"/></g></svg>`
document.body.insertAdjacentHTML('afterbegin',`<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>
 <filter id="rough" x="-10%" y="-20%" width="120%" height="140%"><feTurbulence type="fractalNoise" baseFrequency=".34" numOctaves="3" seed="15" result="grain"/><feDisplacementMap in="SourceGraphic" in2="grain" scale="2.4" xChannelSelector="R" yChannelSelector="G"/></filter>
 <filter id="matte" color-interpolation-filters="sRGB"><feComponentTransfer><feFuncA type="linear" slope="1.55" intercept="-.55"/></feComponentTransfer></filter></defs></svg>`)


// Outlines run independently of the text. Button hit boxes keep their original size.
const numerals={
 '0':'M12 3C4 3 2 24 10 25 20 26 21 4 12 3Z',
 '1':'M5 9l7-6 .4 21M6 25l12-.6',
 '2':'M4 9C7-1 21 2 17 11Q15 16 4 24q7 1 15 0',
 '3':'M4 5C19-2 22 10 10 13 23 12 20 30 4 23',
 '4':'M12 3 3 17q9 0 17-1M15 8v17',
 '5':'M18 4Q11 3 6 4l-1 9C20 6 24 28 5 24',
 '6':'M16 3Q4 7 4 18C4 28 20 27 18 17Q17 10 5 15',
 '7':'M4 4q9-1 15 0-8 12-10 21',
 '8':'M11 3C2 3 3 11 11 14Q19 16 18 21C16 28 1 26 4 19Q5 16 11 14C19 10 20 3 11 3Z',
 '9':'M17 13C5 21 0 7 10 4Q19 1 17 14q-1 8-9 11',
 '.':'M11 23v.6'
}
const svgArt=(box,part,cls)=>`<svg aria-hidden="true" class="${cls}" preserveAspectRatio="none" viewBox="0 0 ${box}" stroke-linejoin="round" stroke-linecap="round">${part}</svg>`
function paperEdge(shape='key',i=0){
 const profiles={key:[115,54,14],action:[174,54,16],pill:[96,36,11],
  ring:[98,38,9],track:[360,42,13],field:[353,52,14],circle:[32,32,14]}
 const [width,height,r]=profiles[shape]
 return svgArt(width+' '+height,`<rect x="2" y="2" width="${width-4}" height="${height-4}" rx="${r}" vector-effect="non-scaling-stroke"/>`,'paper-edge '+shape+'-edge')
}
function keyArt(x,i){
 return paperEdge('key',i)+(x==='⌫'?icon('erase',29):svgArt('22 28',`<path d="${numerals[x]}" stroke="currentColor" stroke-width="${x==='.'?5.6:3.35}" fill="none"/>`,'numeral'))
}
function switchArt(on){
 return svgArt('58 33',`<path d="M16 3Q30 2 43 3C60 3 61 30 42 30Q29 31 15 30C-3 30-3 3 16 3Z" fill="var(--switch-fill)" stroke="var(--outline)" stroke-width="2"/><path d="M${on?'11 16l3 3 5-6':'37 16h8'}" fill="none" stroke="var(--switch-mark)" stroke-width="2.4"/>`,'switch-base')+icon('flower',29)
}
const pencilFilters=`<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>
 <filter id="tooth" x="-12%" y="-25%" width="124%" height="150%" color-interpolation-filters="sRGB">
 <feTurbulence baseFrequency=".42" numOctaves="3" seed="4" result="dust"/>
 <feDisplacementMap in="SourceGraphic" in2="dust" scale="1.15" xChannelSelector="R" yChannelSelector="G" result="paint"/>
 <feColorMatrix in="dust" type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 .40 -.12" result="flecks"/>
 <feComposite in="flecks" in2="paint" operator="atop"/>
 </filter>
 <filter id="nib" x="-20%" y="-20%" width="140%" height="140%"><feTurbulence type="fractalNoise" baseFrequency=".5" numOctaves="3" result="fibers"/><feDisplacementMap in="SourceGraphic" in2="fibers" scale="1.05" xChannelSelector="R" yChannelSelector="G"/></filter>
 </defs></svg>`
document.body.insertAdjacentHTML('afterbegin',pencilFilters)

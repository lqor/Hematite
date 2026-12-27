const captions = {
  live: "Live Preview reveals the Markdown on the line you're editing. Move away and the formatting returns.",
  switcher: "Press ⌘O to jump to a note. Use the arrow keys to browse, Return to open or ⌘Return to open a new tab.",
  source: "See the underlying Markdown, including aliases, links and code fences.",
  graph: "Open the full graph with ⌘G. Use ⇧⌘G to see just the notes connected to the current one.",
  dark: "The native editor follows your Mac’s light or dark appearance."
};
const screenImage = document.querySelector('#screen');
for (const button of document.querySelectorAll('[data-mode]')) {
  button.addEventListener('click', () => {
    const mode = button.dataset.mode;
    document.querySelectorAll('[data-mode]').forEach(item => item.setAttribute('aria-pressed', String(item === button)));
    screenImage.src = 'assets/' + mode + '.webp?v=0.2.0';
    document.querySelector('#full').href = screenImage.src;
    screenImage.alt = 'Hematite on macOS. ' + captions[mode];
    document.querySelector('figure').classList.toggle('dark', mode === 'dark');
    document.querySelector('#caption').textContent = captions[mode];
  });
}

// A small field journal. The website never reads a visitor's own vault.
const notes = [
  ['Hematite',284,241], ['Survey map',157,151], ['The red ridge',380,113],
  ['Station 04',438,276], ['Magnetite',210,382], ['Field notes',105,296],
  ['West pass',246,58], ['First light',489,172], ['Quartz',391,396],
  ['Slate',288,453], ['Photo log',56,210], ['Weather',92,402],
  ['Compass',513,357], ['Packing list',106,64]
];
const links = [[0,1],[0,2],[0,3],[0,4],[0,5],[0,8],[1,2],[1,5],[1,6],[1,10],[1,13],[2,3],[2,6],[2,7],[3,7],[3,8],[3,12],[4,5],[4,8],[4,9],[4,11],[5,10],[5,11],[8,9],[8,12],[10,13]];
const svg = document.querySelector('#web');
function element(name, attrs, parent = svg) {
  const item = document.createElementNS('http://www.w3.org/2000/svg',name);
  Object.entries(attrs).forEach(([key,value]) => item.setAttribute(key,value));
  parent.append(item);
  return item;
}
const edges = links.map(([a,b]) => element('line',{x1:notes[a][1],y1:notes[a][2],x2:notes[b][1],y2:notes[b][2],class:'edge'}));
let selected = 0;
const nodes = notes.map(([label,x,y],i) => {
  const group = element('g',{class:'node',role:'button',tabindex:'0','aria-label':label,transform:'translate('+x+' '+y+')'});
  element('circle',{r:24,class:'ring'},group);
  element('circle',{r:7,class:'dot'},group);
  element('text',{y:35},group).textContent = label;
  group.addEventListener('click',() => focusNote(i));
  group.addEventListener('keydown',event => {
    if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); focusNote(i); }
  });
  return group;
});
function focusNote(index, remember = true) {
  if (remember && selected !== index) historyStack.push(selected);
  selected = index;
  const near = new Set();
  links.forEach(([a,b],i) => {
    const active = a === selected || b === selected;
    if (active) near.add(a === selected ? b : a);
    edges[i].classList.toggle('strong',active);
  });
  nodes.forEach((g,i) => {
    g.setAttribute('aria-pressed',String(i === selected));
    g.classList.toggle('active',i === selected);
    g.classList.toggle('near',near.has(i));
    g.querySelector('.dot').setAttribute('r',i === selected ? 15 : near.has(i) ? 8 : 5);
  });
  const example = document.querySelector('#example');
  example.querySelector('h3').textContent = notes[index][0];
  example.querySelector('p').textContent = entries[index];
  const linksBox = document.querySelector('#neighbors');
  linksBox.replaceChildren();
  near.forEach(id => {
    const link = document.createElement('button');
    link.textContent = '[['+notes[id][0]+']]';
    link.addEventListener('click', () => {
      focusNote(id);
      example.querySelector('h3').focus({preventScroll:true});
    });
    linksBox.append(link);
  });
  document.querySelector('#trail').disabled = historyStack.length === 0;
  document.querySelector('#selection').textContent = notes[index][0]+'  /  '+near.size+' connections';
}
const entries = [
  'The black stone left a rusty red streak on the back of a tile. We wrapped it in paper and marked the location on the map.',
  'The pencil line from camp to the ridge crosses three dry creek beds. Mark the spring before heading back.',
  'We found a narrow red band in the shale just below the footpath. The trail bends north here.',
  'Sample 04 came from the slope above the switchback. Compare it with the first sample in daylight.',
  'The second rock pulled at the compass needle. Keep it in a separate pocket on the walk back.',
  'Each sample gets a number, a location and a photograph before it goes in the bag.',
  'A narrow saddle leads to the other side of the ridge. The return route is easier to see from here.',
  'Light reached the upper ledge at 06:12. The seam was visible for twenty minutes before the clouds rolled in.',
  'A vein of milky white crystals cuts across the darker rock. Look for its continuation on the far bank.',
  'Thin sheets split cleanly along the edge of the path. One held a line of white crystals.',
  'Frame 28 shows the red seam. A ruler in the lower left gives the scale.',
  'Fog until midmorning. Wind picked up after lunch and we stopped taking loose samples.',
  'Take bearings before unwrapping the samples. The magnetic stones can throw off a reading.',
  'Paper envelopes, pencil, compass, ruler, unglazed tile and a spare camera battery.'
];
const historyStack = [];
document.querySelector('#example h3').tabIndex = -1;
document.querySelector('#trail').addEventListener('click',()=> {
  if (historyStack.length) focusNote(historyStack.pop(),false);
});
document.querySelector('#reset').addEventListener('click',()=>{
  historyStack.length = 0;
  focusNote(0,false);
});
focusNote(0);

const narrow = matchMedia('(max-width: 850px)');
const map = document.querySelector('.map');
function placeGraph(){
  if(narrow.matches) document.querySelector('#links').insertBefore(map,document.querySelector('.notebook'));
  else document.querySelector('.hero').append(map);
}
placeGraph();
narrow.addEventListener('change',placeGraph);

const environment = document.querySelector('.environment');
const pilotEnvironment = environment.textContent;
const insights = {
  editing: ['1.05 ms','to switch between cached notes in the 0.2.0 offscreen test.'],
  memory: ['76% less','memory at idle on the same 125-note vault.'],
  typing: ['12.6 ms','median key-to-frame time for Hematite in a six-key test.'],
  startup: ['Early data','from three confirmed launches. Results varied too much for a reliable comparison.'],
  views: ['Upper bounds','for search and graph visibility. Each app used a copy of the same vault.'],
  engine: ['78.8 ms','to index 125 Markdown notes in Hematite, the upper median of ten runs.']
};
for(const group of document.querySelectorAll('[data-group]')) {
  const buttons = [...group.querySelectorAll('button')];
  for(const button of buttons) {
    button.addEventListener('click',()=>{
      for(const item of buttons) {
        item.setAttribute('aria-pressed',String(item===button));
        document.getElementById(item.getAttribute('aria-controls')).hidden = item!==button;
      }
      const key = button.getAttribute('aria-controls');
      if(group.dataset.group==='bench'){
        environment.textContent = key === 'editing' ? 'Offscreen · M2 Pro · 16 GiB · Hematite 0.2.0 only' : pilotEnvironment;
        const [highlight,description] = insights[key];
        const mark = document.createElement('mark');
        mark.textContent=highlight;
        document.querySelector('#insight').replaceChildren(mark,' '+description);
      }else{
        document.querySelector('#install-note').firstChild.textContent = key==='mac'
          ? 'Ad-hoc signed, unnotarized. ' : 'Requires Blood 0.0.22 and Swift 6.3. ';
      }
    });
  }
}
const copy = document.querySelector('#copy');
copy.addEventListener('click',async()=>{
  const text = document.querySelector('#buildcmd');
  try {
    await navigator.clipboard.writeText(text.textContent);
    copy.textContent='copied';
  }catch{
    const range=document.createRange();
    range.selectNodeContents(text);
    window.getSelection().removeAllRanges();
    window.getSelection().addRange(range);
    copy.textContent='select & copy';
  }
  setTimeout(()=>copy.textContent='copy',1800);
});

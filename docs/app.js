const captions = {
  live: "Live Preview reveals the Markdown on the line you're editing. Move away and the formatting returns.",
  source: "See the underlying Markdown, including aliases, links and code fences.",
  graph: "Open the full graph with ⌘G. Use ⇧⌘G to see just the notes connected to the current one.",
  dark: "The native editor follows your Mac’s light or dark appearance."
};
const screenImage = document.querySelector('#screen');
for (const button of document.querySelectorAll('[data-mode]')) {
  button.addEventListener('click', () => {
    const mode = button.dataset.mode;
    document.querySelectorAll('[data-mode]').forEach(item => item.setAttribute('aria-pressed', String(item === button)));
    screenImage.src = 'assets/' + mode + '.webp';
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
function focusNote(index) {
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
  document.querySelector('#selection').textContent = notes[index][0]+'  /  '+near.size+' connections';
}
document.querySelector('#reset').addEventListener('click',()=>focusNote(0));
focusNote(0);

// Keyed patching: preserve existing source/text nodes, controls, keyboard focus and scroll.
function key(n) {
  if(n.nodeType!==1)return null;
  if(n.id)return 'id:'+n.id;
  if(n.dataset.nav)return 'nav:'+n.dataset.nav;
  if(n.dataset.event)return 'event:'+n.dataset.event;
  if(n.dataset.action)return 'action:'+n.dataset.action+':'+(n.dataset.id||'');
  if(n.name)return 'name:'+n.name;
  return null;
}
function compatible(a,b){return a.nodeType===b.nodeType&&(a.nodeType!==1||(a.localName===b.localName&&a.namespaceURI===b.namespaceURI&&(key(a)||key(b)?key(a)===key(b):a.classList[0]===b.classList[0])));}
function patch(a,b,dragging){
  if(a.nodeType!==1){if(a.nodeValue!==b.nodeValue)a.nodeValue=b.nodeValue;return;}
  if(a.isEqualNode(b)&&!a.matches('input,select,textarea')&&!a.querySelector('input,select,textarea'))return;
  const keep=n=>(dragging&&a.id==='atlas-position'&&['value','min','max'].includes(n))||(a.localName==='details'&&n==='open');
  for(const attr of [...a.attributes])if(!keep(attr.name)&&!b.hasAttributeNS(attr.namespaceURI,attr.localName))a.removeAttributeNS(attr.namespaceURI,attr.localName);
  for(const attr of [...b.attributes])if(!keep(attr.name)&&a.getAttributeNS(attr.namespaceURI,attr.localName)!==attr.value)a.setAttributeNS(attr.namespaceURI,attr.name,attr.value);
  children(a,b,dragging);
  if(a.matches('input,textarea,select')&&!(dragging&&a.id==='atlas-position')&&a.value!==b.value)a.value=b.value;
  if(a.matches('input[type=checkbox]'))a.checked=b.checked;
}
function children(a,b,dragging){
  const rest=[...a.childNodes];let cursor=a.firstChild;
  for(const n of b.childNodes){const k=key(n),i=rest.findIndex(x=>key(x)===k&&compatible(x,n));if(i<0){a.insertBefore(n.cloneNode(true),cursor);continue;}const old=rest.splice(i,1)[0];if(old!==cursor)a.insertBefore(old,cursor);patch(old,n,dragging);cursor=old.nextSibling;}
  for(const n of rest)n.remove();
}
export function patchAtlas(root,html,dragging=false){const tpl=document.createElement('template');tpl.innerHTML=html;children(root,tpl.content,dragging);}

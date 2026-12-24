/* Smoke test for the ACE Surgicals order app.
   Run from the repository root:  node tests/smoke.js   (needs: npm i playwright, npx playwright install chromium)
   It serves the folder locally, fakes the live price feed, and fails (exit 1) if any check fails. */
const {chromium}=require('playwright');const http=require('http'),fs=require('fs'),path=require('path');
const root=path.resolve(__dirname,'..');const PORT=8790;
const types={'.html':'text/html','.jpg':'image/jpeg','.png':'image/png','.json':'application/json'};
const srv=http.createServer((q,r)=>{let p=decodeURIComponent(q.url.split('?')[0]);if(p.endsWith('/'))p+='index.html';const f=path.join(root,p);
  if(!f.startsWith(root)||!fs.existsSync(f)){r.statusCode=404;return r.end()}r.setHeader('content-type',types[path.extname(f)]||'application/octet-stream');r.end(fs.readFileSync(f))}).listen(PORT);
const cat=JSON.parse(fs.readFileSync(path.join(root,'source/catalog.json'),'utf8'));
const feed=mut=>{const c=JSON.parse(JSON.stringify(cat));c.updated=new Date().toISOString();if(mut)mut(c);return JSON.stringify({fields:{json:{stringValue:JSON.stringify(c)}}})};
const A=cat.items[0][0],B=cat.items[1][0],C=cat.items[2][0];
let fails=0;const ok=(cond,msg)=>{console.log((cond?'PASS ':'FAIL ')+msg);if(!cond)fails++};
(async()=>{
  const b=await chromium.launch();const errors=[];
  const page=async(handler)=>{const p=await b.newPage({viewport:{width:390,height:844}});
    p.on('pageerror',e=>errors.push(e.message));await p.route(/fonts\.g/,r=>r.abort());await p.route(/firestore/,handler);
    await p.goto(`http://localhost:${PORT}/`);await p.evaluate(()=>localStorage.clear());return p};
  const live=mut=>r=>r.fulfill({status:200,contentType:'application/json',body:feed(mut)});

  // 1. Basic flow: render, search, add, send link, check order
  let p=await page(live());await p.reload();await p.waitForTimeout(600);
  ok(await p.locator('.card:not(.off)').count()===cat.items.length,'all items render');
  await p.fill('#q','autoclave');await p.waitForTimeout(300);
  const n=await p.locator('.card:not(.off)').count();ok(n>0&&n<50,`search filters (${n} autoclave items)`);
  await p.fill('#q','');await p.waitForTimeout(300);
  await p.click(`.card[data-id="${A}"] .add`);await p.click(`.card[data-id="${B}"] .add`);
  await p.click('#openCart');await p.fill('#cname','Test Customer');await p.fill('#cphone','08031234567');
  const msg=decodeURIComponent((await p.getAttribute('#send','href')).split('text=')[1]);
  ok(/Order code: ACE-/.test(msg)&&msg.includes(`(No. ${A})`),'WhatsApp message has code and items');
  ok(!/[^\x00-\x7f]/.test(fs.readFileSync(path.join(root,'index.html'),'utf8')),'index.html is pure ASCII (no broken ₦ on phones)');
  await p.evaluate(()=>closeCart());await p.evaluate(()=>openVerify());await p.fill('#vText',msg);await p.click('#vGo');
  ok(/matches its order code/.test(await p.textContent('.vstat')),'checker accepts untouched message');
  await p.fill('#vText',msg.replace(/= ₦[\d,]+/,'= ₦1'));await p.click('#vGo');
  ok(/does not match/.test(await p.textContent('.vstat')),'checker flags edited line total');
  ok(!/order is genuine|exactly what the customer ordered/i.test(await p.textContent('#vModal')),'checker does not overclaim');
  await p.close();

  // 2. Keyboard focus stays inside the open order sheet
  p=await page(live());await p.reload();await p.waitForTimeout(500);
  await p.click(`.card[data-id="${A}"] .add`);await p.click('#openCart');let escaped=false;
  for(let i=0;i<40;i++){await p.keyboard.press('Tab');if(await p.evaluate(()=>!document.activeElement.closest('#drawer')&&document.activeElement!==document.body)){escaped=true;break}}
  ok(!escaped,'focus stays in open order sheet');
  await p.evaluate(()=>closeCart());await p.focus('#cname').catch(()=>{});
  ok(await p.evaluate(()=>document.activeElement.id!=='cname'),'closed order sheet cannot take focus');
  await p.close();

  // 3. Removed item is not re-added when a slow price feed arrives
  let release;const gate=new Promise(r=>release=r);
  p=await page(async r=>{await gate;r.fulfill({status:200,contentType:'application/json',body:feed()})});
  await p.evaluate(([a,b])=>localStorage.setItem('ace-cart',JSON.stringify([[a,2],[b,1]])),[A,B]);await p.reload();await p.waitForTimeout(300);
  await p.evaluate(b=>setQty(b,0),B);release();await p.waitForTimeout(700);
  ok(await p.evaluate(b=>!cart.has(b),B),'removed item stays removed after live prices load');
  await p.close();

  // 4. Out-of-stock and price change are announced, not silent
  p=await page(live(c=>{c.items.find(x=>x[0]===A)[5]=1;c.items.find(x=>x[0]===C)[4]+=1000}));
  await p.evaluate(([a,c])=>localStorage.setItem('ace-cart',JSON.stringify([[a,1],[c,1]])),[A,C]);await p.reload();await p.waitForTimeout(800);
  const note=await p.evaluate(()=>{const e=document.getElementById('cartNote');return e.hidden?'':e.textContent});
  ok(/removed/.test(note)&&/now ₦/.test(note),'cart change is shown to the customer');
  await p.close();

  // 5. Malformed feed rows are dropped, never run as code
  p=await page(live(c=>{c.items.push(['9"><img src=x onerror=window.__x=1>',0,'Bad','',100,0],[99901,0,'Bad price','','abc',0],[99902,0,'Text price','','5000',0])}));
  await p.reload();await p.waitForTimeout(800);
  ok(await p.evaluate(()=>!window.__x),'feed text cannot run code');
  ok(await p.evaluate(()=>!byId.has(99901)&&byId.get(99902)&&byId.get(99902).p===5000),'bad prices dropped, text prices made numbers');
  await p.close();

  // 6. Feed down: customer is told prices are the saved copy
  p=await page(r=>r.abort());await p.reload();await p.waitForTimeout(800);
  ok(await p.evaluate(()=>!document.getElementById('feedWarn').hidden),'warning shown when live prices fail');
  ok(await p.locator('.card').count()===cat.items.length,'saved price list still works offline');
  const ms=await p.evaluate(()=>{q='a';const s=performance.now();for(let i=0;i<10;i++)renderGrid();q='';renderGrid();return (performance.now()-s)/10});
  ok(ms<25,`search redraw is fast (${ms.toFixed(1)} ms)`);
  await p.close();

  // 7. Order is saved to the Quote Desk once, with the right fields (write is captured here, never sent)
  const posts=[];
  p=await page(r=>{if(r.request().method()==='POST'){posts.push(r.request().postDataJSON());return r.fulfill({status:200,body:'{}'})}return live()(r)});
  await p.reload();await p.waitForTimeout(500);
  await p.click(`.card[data-id="${A}"] .add`);await p.click(`.card[data-id="${B}"] .add`);await p.click('#openCart');
  await p.evaluate(()=>recordOrderInQuoteDesk());ok(posts.length===0,'no order saved before name and phone are filled');
  await p.fill('#cname','Test Customer');await p.fill('#cphone','08031234567');
  await p.evaluate(()=>{recordOrderInQuoteDesk();recordOrderInQuoteDesk()});await p.waitForTimeout(300);
  const f=posts[0]&&posts[0].fields;
  ok(posts.length===1&&f&&f.status.stringValue==='new'&&f.source.stringValue==='order-desk'&&f.phone.stringValue==='08031234567'
     &&f.items.arrayValue.values.length===2&&/Order code: ACE-/.test(f.notes.stringValue),'order saved once with status, items and order code');
  ok(await p.evaluate(()=>!!document.querySelector('#orderMeta .privacy')),'customer is told their details are saved');

  // 8. Toasts never cover the order sheet's buttons
  await p.evaluate(()=>toast('test'));
  ok(await p.evaluate(()=>{const t=document.getElementById('toast').getBoundingClientRect(),s=document.getElementById('send').getBoundingClientRect();return t.bottom<s.top||t.top>s.bottom}),'toast stays clear of the send button');
  await p.close();

  // 9. Photo overrides from the Quote Desk replace a card photo
  const px='data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
  p=await page(r=>{const u=r.request().url();if(u.includes('catalog_photos/'))return r.fulfill({status:200,contentType:'application/json',body:JSON.stringify({fields:{dataUrl:{stringValue:px}}})});
    return live(c=>{c.photoOv={[A]:'v2',[B]:'none'}})(r)});
  await p.reload();await p.waitForTimeout(900);
  ok(await p.evaluate(a=>{const i=document.querySelector(`.card[data-id="${a}"] .pic img`);return !!i&&i.src.startsWith('data:image/png')},A),'photo override is shown on the card');
  ok(await p.evaluate(b=>!document.querySelector(`.card[data-id="${b}"] .pic img`),B),'"none" override removes the photo');
  await p.close();

  // 10. Search copes with everyday words and small typos
  p=await page(live());await p.reload();await p.waitForTimeout(500);
  const count=async s=>{await p.fill('#q',s);await p.waitForTimeout(250);return p.locator('.card:not(.off)').count()};
  const oxy=await count('oxygen'),typo=await count('oxgen');ok(typo>0&&typo<=oxy+5,`typo "oxgen" finds oxygen items (${typo})`);
  const bp=await count('bp machine');ok(bp>0&&bp<20,`"bp machine" finds blood pressure items (${bp})`);
  ok(await count('gloves')>0&&await count('sugar machine')>0,'plurals and everyday words match');
  ok(await count('zzzzqqq')===0,'nonsense still shows "no items"');
  await p.close();

  // 11. Desktop (1,200 px, 5 per row): a ₦1m+ item's price and stepper stay inside the card; chat sits in the top bar
  p=await page(live());await p.setViewportSize({width:1200,height:800});await p.reload();await p.waitForTimeout(500);
  const big=await p.evaluate(()=>{const c=[...document.querySelectorAll('.card')].find(k=>/[0-9],[0-9]{3},[0-9]{3}/.test(k.querySelector('.price')?.textContent||''));return c&&c.dataset.id});
  await p.click(`.card[data-id="${big}"] .add`);await p.waitForTimeout(200);
  ok(await p.evaluate(()=>[...document.querySelectorAll('.card')].every(c=>{const r=c.getBoundingClientRect();return [...c.querySelectorAll('.foot *')].every(e=>{const q=e.getBoundingClientRect();return !q.width||q.right<=r.right+0.5})})),'price, Add and stepper stay inside every card at 1,200 px');
  ok(await p.evaluate(()=>getComputedStyle(document.getElementById('chat')).display==='none'&&getComputedStyle(document.querySelector('.hchat')).display!=='none'),'desktop chat button is in the top bar, not floating over cards');
  await p.close();

  // 12. The live list's order wins: categories and "Catalogue order" follow the Quote Desk's row order
  p=await page(live(c=>{c.updated='2099-01-01T00:00:00Z';c.items.reverse();const n=c.cats.length;const map=c.cats.map((_,i)=>n-1-i);c.cats.reverse();c.items.forEach(r=>{r[1]=map[r[1]]})}));
  await p.reload();await p.waitForTimeout(800);
  const ord=await p.evaluate(()=>[[...document.querySelectorAll('.chip')][1].dataset.c,[...document.querySelectorAll('.card:not(.off)')][0].dataset.id]);
  const last=cat.items[cat.items.length-1];
  ok(ord[0]===cat.cats[cat.cats.length-1]&&ord[1]===String(last[0]),'categories and items follow the live list order');
  await p.close();

  ok(errors.length===0,'no script errors'+(errors.length?': '+errors.join(' | '):''));
  await b.close();srv.close();
  console.log(fails?`\n${fails} check(s) failed`:'\nAll checks passed');process.exit(fails?1:0);
})().catch(e=>{console.error(e);process.exit(1)});

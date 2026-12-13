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

  ok(errors.length===0,'no script errors'+(errors.length?': '+errors.join(' | '):''));
  await b.close();srv.close();
  console.log(fails?`\n${fails} check(s) failed`:'\nAll checks passed');process.exit(fails?1:0);
})().catch(e=>{console.error(e);process.exit(1)});

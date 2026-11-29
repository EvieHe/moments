// Browser-only behavior smoke: no real iOS, security or radio tests.
// Run: npm install --no-save jsdom@26 && node moments-local/prototypes/m3-v7/smoke.mjs
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import assert from "node:assert/strict";
import { JSDOM, VirtualConsole } from "jsdom";
const here=path.dirname(fileURLToPath(import.meta.url));
const html=fs.readFileSync(path.join(here,"index.html"),"utf8");
const errors=[];
const virtualConsole=new VirtualConsole();
virtualConsole.on("jsdomError",e=>errors.push(e.message));
virtualConsole.on("error",e=>errors.push(String(e)));
const browser=new JSDOM(html,{url:"https://moments.test/",runScripts:"dangerously",pretendToBeVisual:true,virtualConsole});
const w=browser.window,d=w.document;
const text=()=>d.getElementById("screen").textContent;
const click=(a,extra="")=>{
  const el=d.querySelector('[data-a="'+a+'"]'+extra);
  assert.ok(el,"Expected "+a+" "+extra+" on screen "+text().slice(0,210));
  el.click();
};
const set=(id,value)=>{
  const el=d.getElementById(id);
  assert.ok(el,"Expected #"+id);
  el.value=value;
  el.dispatchEvent(new w.Event("input",{bubbles:true}));
};
const has=(value)=>assert.ok(text().includes(value),"Expected "+value+" in "+text().slice(0,450));
try {
  has("记录第一刻");
  click("newEntry");set("entryText","第一次记录我们相处的这一刻");click("saveEntry");
  click("tab",'[data-val="gift"]');
  click("giftTab",'[data-val="prepared"]');
  click("newVoucher");set("voucherTitle","一起看一场电影");set("voucherDesc","明天我来准备");click("saveVoucher");
  has("一起看一场电影");click("poolVoucher");click("commitSend");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("首次连接 TA"));
  click("completePair");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("等待 TA 确认"));
  w.role("B");click("tab",'[data-val="gift"]');
  has("惊喜奖池 · 0 张");
  click("settings");click("incoming");has("奖池封套");click("accept");click("close");click("close");
  has("惊喜奖池 · 1 张");has("剩余抽奖机会 0 次");
  assert.equal(d.querySelectorAll('[data-a="draw"]').length,0,"Voucher without chance must not be drawable");
  w.role("A");click("tab",'[data-val="gift"]');click("giftTab",'[data-val="prepared"]');
  click("newChance");click("sendChance");
  w.role("B");click("tab",'[data-val="gift"]');click("settings");click("incoming");has("1 次抽奖机会");click("accept");click("close");click("close");
  has("剩余抽奖机会 1 次");
  assert.equal(d.querySelectorAll('[data-a="draw"]').length,1);
  click("draw");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("机会 −1"),"Draw must consume chance, not points");
  click("seeDrawn");has("一起看一场电影");click("redeem");
  w.role("A");click("tab",'[data-val="gift"]');click("settings");click("incoming");has("请求核销");click("accept");
  w.role("B");click("tab",'[data-val="gift"]');has("已兑现");click("settings");click("ledger");has("0");
  w.resetDemo();w.role("A");
  click("tab",'[data-val="gift"]');click("giftTab",'[data-val="prepared"]');click("newChance");click("sendChance");click("completePair");
  w.role("B");click("tab",'[data-val="gift"]');click("settings");click("incoming");click("accept");click("close");click("close");
  has("剩余抽奖机会 1 次");has("奖池暂时是空的");
  assert.equal(d.querySelectorAll('[data-a="draw"]').length,0,"Chance without pool must not be drawable");
  w.resetDemo();w.role("A");click("tab",'[data-val="gift"]');click("giftTab",'[data-val="prepared"]');click("newChance");click("sendChance");click("completePair");
  w.role("B");click("settings");click("incoming");click("accept");
  w.role("A");click("tab",'[data-val="gift"]');click("giftTab",'[data-val="prepared"]');
  w.simulateFailure();click("newChance");click("sendChance");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("传输中断"));
  click("dismiss");click("close");
  has("待继续交付");
  click("resumeGrant");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("传输中断"));
  click("retry");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("等待 TA 确认"));
  w.role("B");click("tab",'[data-val="gift"]');click("settings");click("incoming");
  click("accept");click("close");click("close");
  has("剩余抽奖机会 2 次");
  // Explicit wish editing, completion through journal, sharing a single item.
  w.resetDemo();w.role("A");
  click("tab",'[data-val="wish"]');click("newWish");
  set("wishTitle","去山顶看日出");set("wishCity","深圳");set("wishTags","纪念日,周末");
  click("saveWish");has("去山顶看日出");
  click("editWish");set("wishTitle","一起去山顶看日出");click("saveWish");has("一起去山顶看日出");
  click("recordWish");set("entryText","终于一起看到了日出");click("saveEntry");has("恢复想做");
  click("shareWish");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("首次连接 TA"));
  click("completePair");
  w.role("B");click("tab",'[data-val="wish"]');click("settings");click("incoming");has("分享了一个约会心愿");click("accept");
  click("close");click("close");has("一起去山顶看日出");
  click("wish");has("只读心愿");

  // Bundled deposit + explicit opportunity opt-in; never grants chances automatically.
  w.resetDemo();w.role("A");
  click("tab",'[data-val="gift"]');click("giftTab",'[data-val="prepared"]');
  click("newVoucher");set("voucherTitle","一个午后惊喜");click("saveVoucher");
  click("poolVoucher");
  const opt=d.getElementById("withChance");
  assert.ok(opt);
  assert.equal(opt.checked,false,"Bundle opportunity opt-in must default off");
  opt.checked=true;
  click("commitSend");click("completePair");
  w.role("B");click("tab",'[data-val="gift"]');click("settings");click("incoming");has("包含1张封套及1次机会");
  click("accept");click("close");click("close");
  has("惊喜奖池 · 1 张");has("剩余抽奖机会 1 次");
  click("draw");assert.ok(d.getElementById("modalLayer")?.textContent.includes("积分不变"));
  // Voucher template → editable draft → intentional draft deletion.
  w.resetDemo();w.role("A");click("tab",'[data-val="gift"]');click("giftTab",'[data-val="prepared"]');
  click("newVoucher");click("voucherTemplate",'[data-val="breakfast"]');
  assert.equal(d.getElementById("voucherTitle").value,"一顿早餐");
  click("saveVoucher");click("editVoucher");
  set("voucherTitle","特别准备的早餐");click("saveVoucher");
  has("特别准备的早餐");click("deleteVoucher");click("confirmDeleteVoucher");
  has("想准备一份惊喜时，再来做一张");
  
  // Random wish opens a result layer rather than silently navigating to a random page.
  w.resetDemo();w.role("A");click("tab",'[data-val="wish"]');
  click("newWish");set("wishTitle","看日落");click("saveWish");click("close");
  click("randomWish");
  assert.ok(d.getElementById("modalLayer")?.textContent.includes("这次去做什么"));
  click("seeRandomWish");has("看日落");
  assert.deepEqual(errors,[],"Browser errors detected");
  console.log("PASS: memory, pairing, pool without chance, gifting chance, drawing, redemption, chance-only and retry.");
}finally{w.close()}

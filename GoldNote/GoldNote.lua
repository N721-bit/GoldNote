local bus=CreateFrame("Frame")
local db,who,last,window,refresh
local hints,changes={},{}
local ah,merchant,trade,mail,quote,cache=false,false,false,false,nil,{}
local function positive(x) return type(x)=="number" and x>0 end
local cfg,mini,setupMini
local function snapshot()
 db.wallets[who]={time=time(),cash=last}
end
local function prune()
 local cut=cfg.days>0 and time()-cfg.days*86400 or 0
 local n=0
 while n<#db and (n<#db-cfg.limit or db[n+1].time<cut) do n=n+1 end
 if n>0 then
  local total=#db
  for i=1,total do db[i]=db[i+n] end
 end
end
local function comma(n)
 local s=string.format("%.0f",n)
 return (s:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
local function coin(kind)
 return "|TInterface\\MoneyFrame\\UI-"..kind.."Icon:13:13|t"
end
local gold,silver,copper=coin("Gold"),coin("Silver"),coin("Copper")
local function money(x)
 if not x then return "-" end
 local n=math.floor(math.abs(x)+0.5)
 return (x<0 and "-" or "")..comma(math.floor(n/10000))..gold..string.format(" %02d",math.floor(n/100)%100)..silver..string.format(" %02d",n%100)..copper
end
local function item(id)
 return id and (C_Item.GetItemNameByID(id) or ("#"..id))
end
local function sync()
 if window and window:IsShown() then refresh() end
end
local session=setmetatable({}, {__mode="k"})
local bank=false
local function drop(scope)
 for _,queue in ipairs({hints,changes}) do
  for i=#queue,1,-1 do
   if queue[i].scope==scope then table.remove(queue,i) end
  end
 end
end

-- Never manufacture money from a hook. Replace one observed delta only
-- when its signed amount is conserved by the complete group.
local function match(r)
 local candidates,total,exact,smaller={},0,0,0
 for j,h in ipairs(hints) do
  if h.scope==r.scope and (h.amount>0)==(r.amount>0) then
   candidates[#candidates+1]=j
   total=total+h.amount
   if h.amount==r.amount then exact=exact+1
   elseif math.abs(h.amount)<math.abs(r.amount) then smaller=smaller+math.abs(h.amount) end
  end
 end
 if #candidates==0 then return false end
 local split=#candidates>1 and total==r.amount and r.amount>0
  and (r.scope=="우편" or r.scope=="상점")
 if not split and (exact~=1 or smaller>=math.abs(r.amount)) then
  if exact>0 then
   r.source=r.scope.." (중복 후보)"
   for k=#candidates,1,-1 do
    local j=candidates[k]
    if math.abs(hints[j].amount)<=math.abs(r.amount) then table.remove(hints,j) end
   end
   return true
  end
  return false
 end
 local pos=#db
 while pos>0 and db[pos]~=r do pos=pos-1 end
 if pos==0 then return true end
 local records={}
 for k=#candidates,1,-1 do
  local j=candidates[k]
  if split or hints[j].amount==r.amount then
   local h=table.remove(hints,j)
   h.char,h.time,h.batch=r.char,r.time,split and #candidates or nil
   session[h]=true
   records[#records+1]=h
  end
 end
 table.remove(db,pos)
 for _,h in ipairs(records) do table.insert(db,pos,h) end
 prune()
 return true
end
local function reconcile()
 local now=GetTime()
 for _,queue in ipairs({hints,changes}) do
  for i=#queue,1,-1 do
   if now-queue[i].at>6 then table.remove(queue,i) end
  end
 end
 for i=#changes,1,-1 do
  if match(changes[i]) then table.remove(changes,i) end
 end
 sync()
end
local queued=false
local function schedule()
 if not C_Timer or not C_Timer.After then reconcile() return end
 if queued then return end
 queued=true
 C_Timer.After(0.18,function() queued=false reconcile() end)
end
local function hint(scope,amount,source,name,count,gross,fee,deposit,id,link)
 if not amount or amount==0 then return end
 hints[#hints+1]={scope=scope,amount=amount,source=source,name=name,count=positive(count) and count or nil,gross=gross,fee=fee,deposit=deposit,id=id,link=link,at=GetTime()}
 schedule()
end
local function ownCharacter(name)
 if not name or name=="" then return false end
 if not name:find("-",1,true) then name=name.."-"..GetRealmName() end
 local key=name:gsub("%s",""):lower()
 for char in pairs(db.wallets) do
  if char~=who and char:gsub("%s",""):lower()==key then return true end
 end
 return false
end
local selected
local function balance()
 local current=GetMoney()
 if issecretvalue and issecretvalue(current) then return end
 local diff=current-(last or current)
 last=current snapshot()
 if diff==0 then return end
 local scope=bank and "은행" or ah and "경매장" or mail and "우편" or merchant and "상점" or trade and "거래" or "기타"
 local r={time=time(),char=who,amount=diff,scope=scope,source=scope=="기타" and "미분류" or scope.." (추정)",at=GetTime()}
 session[r]=true
 db[#db+1]=r
 prune()
 changes[#changes+1]=r
 schedule()
end
local function scan()
 local t={}
 for i=1,GetInboxNumItems() do
  local _,_,sender,subject,cash=GetInboxHeaderInfo(i)
  if positive(cash) then
   local kind,name,_,bid,buyout,dep,fee,_,_,_,qty=GetInboxInvoiceInfo(i)
   t[i]={cash=cash,kind=kind,name=name or subject,sender=sender,qty=qty,dep=dep,fee=fee,bid=bid}
  end
 end
 cache=t
end
local function take(i)
 local m=cache[i]
 if not m then return end
 cache[i]=nil
 if m.kind=="seller" then
  local gross=m.fee and m.dep and m.cash+m.fee-m.dep or m.bid
  hint("우편",m.cash,"경매장 판매",m.name,m.qty,positive(gross) and gross or nil,m.fee,m.dep)
 else
  hint("우편",m.cash,ownCharacter(m.sender) and "부캐 수령" or "우편 수령",m.sender)
 end
end
local stock={}
local function buybacks(update)
 local fresh={}
 for i=1,GetNumBuybackItems() do
  local name,_,price,n=GetBuybackItemInfo(i)
  if name and positive(price) then
   local link=GetBuybackItemLink(i)
   local key=(link or name)..":"..price..":"..(n or 1)
   fresh[key]=(fresh[key] or 0)+1
   if update and fresh[key]>(stock[key] or 0) then
    hint("상점",price,"NPC 판매",name,n or 1,price,nil,nil,link and tonumber(link:match("item:(%d+)")),link)
   end
  end
 end
 stock=fresh
end
local function extra(A)
 if C_Bank and Enum and Enum.BankType and Enum.BankType.Account then
  local function bankHook(sign,label)
   return function(kind,amount)
    if kind==Enum.BankType.Account and positive(amount) then
     hint(bank and "은행" or "기타",amount*sign,label,"전투부대 은행")
    end
   end
  end
  if C_Bank.DepositMoney then hooksecurefunc(C_Bank,"DepositMoney",bankHook(-1,"전투부대 입금")) end
  if C_Bank.WithdrawMoney then hooksecurefunc(C_Bank,"WithdrawMoney",bankHook(1,"전투부대 출금")) end
 end
 if SendMail and GetSendMailMoney and GetSendMailPrice then
  hooksecurefunc("SendMail",function(name)
   if not mail then return end
   local cash,postage=GetSendMailMoney(),GetSendMailPrice()
   if positive(cash) and postage then
    hint("우편",-cash-postage,ownCharacter(name) and "부캐 송금" or "우편 송금",name,nil,cash,postage)
   end
  end)
 end

 if BuyMerchantItem then hooksecurefunc("BuyMerchantItem",function(i,n)
  if not merchant then return end
  local m=C_MerchantFrame.GetItemInfo(i)
  if not m or not positive(m.price) then return end
  local stack=positive(m.stackCount) and m.stackCount or 1
  n=positive(n) and n or stack
  local cost=math.floor(m.price*n/stack+0.5)
  local link=GetMerchantItemLink(i)
  hint("상점",-cost,"NPC 구매",m.name,n,cost,nil,nil,link and tonumber(link:match("item:(%d+)")),link)
 end) end
 local function posting(commodity)
  return function(loc,duration,n)
   if not loc or not C_Item.DoesItemExist(loc) then return end
   local id=C_Item.GetItemID(loc)
   local cost
   if commodity then cost=A.CalculateCommodityDeposit(id,duration,n)
   else cost=A.CalculateItemDeposit(loc,duration,n) end
   if positive(cost) then
    hint("경매장",-cost,"등록 보증금",item(id),n,nil,nil,nil,id,C_Item.GetItemLink(loc))
   end
  end
 end
 if A.PostItem then hooksecurefunc(A,"PostItem",posting(false)) end
 if A.PostCommodity then hooksecurefunc(A,"PostCommodity",posting(true)) end
end

local function hooks()
 local A=C_AuctionHouse
 extra(A)
 hooksecurefunc(A,"ConfirmCommoditiesPurchase",function(id,n)
  local cost=quote
  quote=nil
  if positive(cost) then hint("경매장",-cost,"경매장 구매",item(id),n,cost,nil,nil,id) end
 end)
 hooksecurefunc(A,"PlaceBid",function(auction,cost)
  local info=A.GetAuctionInfoByID and A.GetAuctionInfoByID(auction)
  local id=info and info.itemKey and info.itemKey.itemID
  local buy=info and positive(info.buyoutAmount) and cost==info.buyoutAmount
  hint("경매장",-cost,buy and "경매장 구매" or "입찰/즉구",item(id) or ("경매 #"..auction),info and (info.quantity or 1),cost,nil,nil,id)
 end)
 hooksecurefunc("TakeInboxMoney",take)
 if AutoLootMailItem then hooksecurefunc("AutoLootMailItem",take) end
 if RepairAllItems then hooksecurefunc("RepairAllItems",function(guild)
  if not guild then
   local cost=GetRepairAllCost()
   if positive(cost) then hint("상점",-cost,"장비 수리") end
  end
 end) end
end
for _,e in ipairs({"PLAYER_LOGIN","BANKFRAME_OPENED","BANKFRAME_CLOSED","MAIL_FAILED","PLAYER_MONEY","MAIL_SHOW","MAIL_CLOSED","MAIL_INBOX_UPDATE","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","COMMODITY_PRICE_UPDATED","COMMODITY_PURCHASE_FAILED","MERCHANT_SHOW","MERCHANT_UPDATE","MERCHANT_CLOSED","TRADE_SHOW","TRADE_CLOSED","QUEST_TURNED_IN"}) do bus:RegisterEvent(e) end
bus:SetScript("OnEvent",function(_,e,a,b,c)
 if e=="PLAYER_LOGIN" then
  GoldNoteDB=GoldNoteDB or {}
  db=GoldNoteDB
  who=UnitName("player").."-"..GetRealmName()
  last=GetMoney()
  db.wallets=db.wallets or {}
  db.options=db.options or {limit=10000,days=0,scale=100,font=14,angle=210}
  cfg=db.options
  snapshot()
  prune()
  hooks()
  setupMini()
 elseif e=="PLAYER_MONEY" then balance()
 elseif e=="BANKFRAME_OPENED" then bank=true
 elseif e=="BANKFRAME_CLOSED" then reconcile() drop("은행") bank=false
 elseif e=="MAIL_FAILED" then
  for i=#hints,1,-1 do if hints[i].scope=="우편" and hints[i].amount<0 then table.remove(hints,i) break end end
 elseif e=="MAIL_SHOW" then mail=true scan()
 elseif e=="MAIL_INBOX_UPDATE" and mail then scan()
 elseif e=="MAIL_CLOSED" then reconcile() drop("우편") mail=false cache={}
 elseif e=="AUCTION_HOUSE_SHOW" then ah=true quote=nil
 elseif e=="AUCTION_HOUSE_CLOSED" then reconcile() drop("경매장") ah=false quote=nil
 elseif e=="COMMODITY_PRICE_UPDATED" then quote=b
 elseif e=="COMMODITY_PURCHASE_FAILED" then quote=nil
  for i=#hints,1,-1 do if hints[i].source=="경매장 구매" then table.remove(hints,i) break end end
 elseif e=="MERCHANT_SHOW" then merchant=true buybacks(false)
 elseif e=="MERCHANT_UPDATE" and merchant then buybacks(true)
 elseif e=="MERCHANT_CLOSED" then reconcile() drop("상점") merchant=false
 elseif e=="TRADE_SHOW" then trade=true
 elseif e=="TRADE_CLOSED" then trade=false
 elseif e=="QUEST_TURNED_IN" and positive(c) then hint("기타",c,"퀘스트",C_QuestLog.GetTitleForQuestID(a)) end
end)
local green,red,amber="|cff64eac3","|cffff8f85","|cffffd27a"
local function paint(x,c) return (c or (x<0 and red or green))..money(x).."|r" end
local function toggle() SlashCmdList.GOLDNOTE() end
setupMini=function()
 if not Minimap then return end
 local b=CreateFrame("Button","GoldNoteMini",Minimap)
 mini=b
 b:SetSize(30,30)
 b:SetFrameStrata("MEDIUM")
 b:SetFrameLevel(Minimap:GetFrameLevel()+10)
 b:SetNormalTexture("Interface\\Icons\\INV_Misc_Coin_01")
 b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
 local function move()
  local a=math.rad(cfg.angle)
  b:ClearAllPoints()
  b:SetPoint("CENTER",Minimap,"CENTER",math.cos(a)*Minimap:GetWidth()/2,math.sin(a)*Minimap:GetHeight()/2)
 end
 move()
 b:SetShown(not cfg.hidden)
 b:RegisterForDrag("LeftButton")
 b:SetScript("OnDragStart",function()
  b:SetScript("OnUpdate",function()
   local x,y=GetCursorPosition()
   local u,v=Minimap:GetCenter()
   local s=Minimap:GetEffectiveScale()
   if u then cfg.angle=math.deg(math.atan2(y/s-v,x/s-u)) move() end
  end)
 end)
 b:SetScript("OnDragStop",function() b:SetScript("OnUpdate",nil) end)
 b:SetScript("OnClick",toggle)
 b:SetScript("OnEnter",function()
  GameTooltip:SetOwner(b,"ANCHOR_LEFT")
  GameTooltip:AddLine("GoldNote   |   골드 장부")
  GameTooltip:AddLine("클릭하여 열기  ·  드래그로 이동",1,1,1)
  GameTooltip:Show()
 end)
 b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local tab,period,page,all,source,interval=1,1,1,false,"전체 출처",1
local periods={"전체 기간","오늘","최근 7일","최근 30일","최근 90일","이번 접속"}
local units={"일별","주별","월별"}
local function bucket(t)
 if interval==3 then return date("%Y-%m",t) end
 if interval==2 then t=t-((tonumber(date("%w",t))+6)%7)*86400 end
 return date("%Y-%m-%d",t)
end
local function product(t)
 if t.id then return "id:"..t.id end
 return "name:"..(t.name or "품목 미상")
end
local function quality(id)
 if not id or not C_TradeSkillUI then return end
 if C_TradeSkillUI.GetItemReagentQualityInfo then
  local info=C_TradeSkillUI.GetItemReagentQualityInfo(id)
  if info and positive(info.qualityTier) then return info.qualityTier end
 end
 if C_TradeSkillUI.GetItemReagentQualityByItemInfo then
  local tier=C_TradeSkillUI.GetItemReagentQualityByItemInfo(id)
  if positive(tier) then return tier end
 end
end
local function collect(q)
 local now=time()
 local dt=date("*t",now)
 dt.hour,dt.min,dt.sec=0,0,0
 local start=({0,time(dt),now-604800,now-2592000,now-7776000,0})[period]
 local list,groups,inc,out,peak={}, {},0,0,1
 if tab==6 then
  for k,v in pairs(db.wallets) do
   if k:lower():find(q,1,true) then
    list[#list+1]={char=k,cash=v.cash,time=v.time}
    inc=inc+v.cash
   end
  end
  table.sort(list,function(a,b) return a.cash>b.cash end)
  return list,inc,out,peak
 end
 for i=#db,1,-1 do
  local t=db[i]
  if (period~=6 or session[t]) and (not selected or product(t)==selected.code) and t.time>=start and (all or t.char==who) and (source=="전체 출처" or source==t.source)
    and (q=="" or (t.source.." "..(t.name or "").." "..t.char):lower():find(q,1,true)) then
   local v=t.amount
   local buy=t.source=="경매장 구매" or t.source=="NPC 구매"
   local sell=t.source=="경매장 판매" or t.source=="NPC 판매"
   if tab~=5 or buy or sell then
    if v>0 then inc=inc+v else out=out-v end
    if tab<=2 then
     if (tab==1)==(v>0) then list[#list+1]=t end
    else
     local key=t.source
     if tab==4 then key=bucket(t.time) elseif tab==5 then key=product(t) end
     local g=groups[key]
     if not g then
      g={key=tab==5 and (t.name or item(t.id) or "품목 미상") or key,code=key,n=0,inc=0,out=0,buy=0,sell=0,total=0}
      groups[key]=g list[#list+1]=g
     end
     g.n=g.n+1
     g.inc=g.inc+math.max(0,v)
     g.out=g.out+math.max(0,-v)
     peak=math.max(peak,g.inc,g.out)
     if tab==5 then
      g.id=g.id or t.id
      g.link=g.link or t.link
      if buy then g.buy=g.buy+(t.count or 0) g.noBuy=g.noBuy or not t.count
      else
       g.sell=g.sell+(t.count or 0)
       g.total=g.total+(t.gross or 0)
       g.noSell=g.noSell or not t.count
       g.noGross=g.noGross or not t.gross
      end
     end
    end
   end
  end
 end
 if tab==4 then table.sort(list,function(a,b) return a.key>b.key end)
 elseif tab>=3 then table.sort(list,function(a,b)
  local x,y=a.inc+a.out,b.inc+b.out
  if x==y then return a.key<b.key end
  return x>y
 end) end
 return list,inc,out,peak
end
local function details(t)
 return t.link or t.id
end
local function decorated(name,id,record)
 if not id then
  if record.source=="경매장 판매" or record.code then return "[?] "..(name or "-") end
  return name or "-"
 end
 local tier=quality(record.id)
 local mark=tier and ("["..tier.."품] ") or ""
 local cached,_,quality,_,_,_,_,_,_,icon=C_Item.GetItemInfo(id)
 local color=quality and ITEM_QUALITY_COLORS[quality]
 local prefix=color and color.hex or "|cffe2edf6"
 if prefix:sub(1,2)~="|c" then prefix="|c"..prefix end
 return "|T"..(icon or (type(id)=="number" and C_Item.GetItemIconByID(id)) or 134400)..":19:19|t "..prefix..mark..(cached or name or "-").."|r"
end
local function tip(row)
 local t=row.data
 if not t then return end
 GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
 if row.ref then
  if type(row.ref)=="number" then GameTooltip:SetItemByID(row.ref)
  else GameTooltip:SetHyperlink(row.ref) end
 else GameTooltip:AddLine(t.name or t.key or t.char or t.source) end
 if t.id then GameTooltip:AddLine("아이템 ID  "..t.id)
 elseif t.source=="경매장 판매" or t.buy then GameTooltip:AddLine("아이템 ID 미확인 · 이름으로만 집계") end
 if t.amount then
  GameTooltip:AddLine(t.char.."  "..date("%Y-%m-%d %H:%M:%S",t.time),1,1,1)
  GameTooltip:AddLine(t.source.."   "..(t.count and comma(t.count).."개" or ""))
  if t.gross then GameTooltip:AddLine("거래액   "..money(t.gross)) end
  if t.fee then GameTooltip:AddLine((t.amount<0 and "우편료   " or "수수료   ")..money(t.fee)) end
  if t.batch then GameTooltip:AddLine("일괄 처리 "..t.batch.."건 · 합계 대조") end
  if t.deposit then GameTooltip:AddLine("반환 보증금   "..money(t.deposit)) end
  GameTooltip:AddLine("잔액 변동   "..paint(t.amount))
 elseif t.buy then
  GameTooltip:AddLine("구매 지출   "..paint(t.out,red))
  GameTooltip:AddLine("판매 총액   "..money(not t.noGross and t.total))
  GameTooltip:AddLine("실제 수령   "..paint(t.inc))
  GameTooltip:AddLine("거래 차액   "..paint(t.inc-t.out))
 elseif t.cash then GameTooltip:AddLine(money(t.cash))
 else GameTooltip:AddLine("총 "..comma(t.n).."건   "..paint(t.inc-t.out)) end
 GameTooltip:Show()
end
local function build()
 local f=CreateFrame("Frame","GoldNoteWindow",UIParent,"BackdropTemplate")
 window=f
 f:SetSize(1080,620)
 f:SetPoint("CENTER")
 f:SetFrameStrata("DIALOG")
 f:SetClampedToScreen(true)
 f:SetMovable(true)
 f:EnableMouse(true)
 f:RegisterForDrag("LeftButton")
 f:SetScript("OnDragStart",f.StartMoving)
 f:SetScript("OnDragStop",f.StopMovingOrSizing)
 f:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8",edgeFile="Interface/Buttons/WHITE8X8",edgeSize=1})
 f:SetBackdropColor(.033,.049,.075,.99)
 f:SetBackdropBorderColor(.29,.37,.43)
 table.insert(UISpecialFrames,"GoldNoteWindow")
 CreateFrame("Button",nil,f,"UIPanelCloseButton"):SetPoint("TOPRIGHT",-4,-4)
 local fonts={}
 local function label(parent,x,y,w,val,delta)
  local l=parent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
  l:SetPoint("TOPLEFT",x,-y)
  l:SetWidth(w)
  l:SetJustifyH("LEFT")
  l:SetWordWrap(false)
  l:SetText(val or "")
  fonts[l]=delta or 0
  return l
 end
 local function rect(p,r,g,b,a)
  local t=p:CreateTexture(nil,"BACKGROUND")
  t:SetAllPoints()
  t:SetColorTexture(r,g,b,a or 1)
  return t
 end
 local function button(x,y,w,title,fn)
  local b=CreateFrame("Button",nil,f)
  b:SetPoint("TOPLEFT",x,-y)
  b:SetSize(w,30)
  b.bg=rect(b,.085,.13,.18)
  b.txt=label(b,0,6,w,title)
  b.txt:SetJustifyH("CENTER")
  b:SetHighlightTexture("Interface/Buttons/ButtonHilight-Square")
  b:SetScript("OnClick",fn)
  return b
 end
 label(f,20,16,215,amber.."GoldNote   |   골드 장부|r",3)
 local sum=label(f,234,18,807)
 local tabs,rows,headers,settings={},{},{},{}
 local function reset() page=1 refresh() end
 local pendingDays,pendingLimit,confirm=cfg.days,cfg.limit,false
 for i,title in ipairs({"획득","소모","출처 통계","그래프","품목 통계","보유 골드","설정"}) do
  tabs[i]=button(18+(i-1)*150,53,144,title,function() tab=i if i>2 then selected=nil end confirm=false reset() end)
 end
 local range=button(18,98,135,"",function() period=period%#periods+1 reset() end)
 local chars=button(159,98,155,"",function() all=not all reset() end)
 local src=button(320,98,190,"",function()
  local seen,opts={},{}
  for _,t in ipairs(db) do if not seen[t.source] then seen[t.source]=true opts[#opts+1]=t.source end end
  table.sort(opts)
  table.insert(opts,1,"전체 출처")
  for i,v in ipairs(opts) do if source==v then source=opts[i%#opts+1] reset() return end end
  source=opts[1] reset()
 end)
 src:RegisterForClicks("LeftButtonUp","RightButtonUp")
 src:HookScript("OnClick",function(_,key) if key=="RightButton" then source="전체 출처" reset() end end)
 local unit=button(516,98,139,"",function() interval=interval%3+1 reset() end)
 local clear=button(516,98,168,"품목 필터 해제",function() selected=nil reset() end)
 local find=label(f,700,105,62,"검색")
 local search=CreateFrame("EditBox",nil,f,"InputBoxTemplate")
 search:SetSize(281,26)
 search:SetPoint("TOPLEFT",766,-99)
 search:SetAutoFocus(false)
 search:SetScript("OnEscapePressed",function(s) s:SetText("") s:ClearFocus() end)
 search:SetScript("OnEnterPressed",search.ClearFocus)
 local cols={
 {0,121,269,532,609,825,1040},
 {0,230,335,559,782,1040},
 {0,131,364,584,807,1040},
 {0,254,336,526,610,812,1040},
 {0,370,684,1040}}
 local names={
 {"일시","출처","품목 / 내용","수량","평균 단가","실제 금액"},
 {"출처","건수","획득","소모","차액"},
 {"기간","획득 / 소모","획득","소모","차액"},
 {"품목","구매량","구매 평균가","판매량","판매 평균가","실제 수령"},
 {"캐릭터","보유 골드","마지막 확인"}}
 for j=1,6 do headers[j]=label(f,0,0,50) end
 for i=1,12 do
  local r=CreateFrame("Frame",nil,f)
  rows[i]=r
  r:SetPoint("TOPLEFT",18,-172-(i-1)*33)
  r:SetSize(1044,32)
  r.bg=rect(r,.14,.23,.30,i%2==1 and .45 or .16)
  r.cells={}
  r.bars={}
  for j=1,6 do r.cells[j]=label(r,0,0,50) end
  for j=1,2 do
   local bar=r:CreateTexture(nil,"ARTWORK")
   bar:SetPoint("TOPLEFT",136,-6-(j-1)*11)
   bar:SetHeight(8)
   if j==1 then bar:SetColorTexture(.33,.88,.72) else bar:SetColorTexture(.98,.43,.39) end
   r.bars[j]=bar
  end
  r:EnableMouse(true)
  r:SetScript("OnEnter",function(self) self.bg:SetColorTexture(.13,.26,.33,.95) tip(self) end)
  r:SetScript("OnMouseUp",function(self,key)
   if tab~=5 or not self.data then return end
   local t=self.data
   selected=t
   tab=key=="RightButton" and 1 or 2
   GameTooltip:Hide()
   reset()
  end)
  r:SetScript("OnLeave",function(self) self.bg:SetColorTexture(.14,.23,.30,i%2==1 and .45 or .16) GameTooltip:Hide() end)
 end
 local foot=label(f,20,584,801,nil,-1)
 local prev=button(835,578,108,"이전",function() page=page-1 refresh() end)
 local nxt=button(950,578,108,"다음",function() page=page+1 refresh() end)
 local function option(y,fn)
  local b=button(40,y,345,"",fn)
  settings[#settings+1]=b
  return b
 end
 local function cycle(x,values)
  for i,v in ipairs(values) do if x==v then return values[i%#values+1] end end
  return values[1]
 end
 local scale=option(145,function() cfg.scale=cycle(cfg.scale,{75,85,90,100,110,120,130}) refresh() end)
 local font=option(197,function() cfg.font=cycle(cfg.font,{12,13,14,15,16,17}) refresh() end)
 local map=option(249,function() cfg.hidden=not cfg.hidden if mini then mini:SetShown(not cfg.hidden) end refresh() end)
 local limit=option(332,function() pendingLimit=cycle(pendingLimit,{1000,5000,10000,20000,50000}) confirm=false refresh() end)
 local days=option(384,function() pendingDays=cycle(pendingDays,{0,7,30,90,180,365}) confirm=false refresh() end)
 local function removed()
  local cut=pendingDays>0 and time()-pendingDays*86400 or 0
  local n=0
  while n<#db and (n<#db-pendingLimit or db[n+1].time<cut) do n=n+1 end
  return n
 end
 local save=option(457,function()
  local n=removed()
  if n>0 and confirm~=n then confirm=n refresh() return end
  cfg.limit,cfg.days=pendingLimit,pendingDays
  confirm=false prune() refresh()
 end)
 local function note(y,msg)
  settings[#settings+1]=label(f,415,y,630,msg)
 end
 note(151,"창 배율    ·    화면을 벗어나지 않도록 최대 크기를 제한합니다.")
 note(203,"글자 크기    ·    금액이 잘리면 글자를 줄여 주세요.")
 note(255,"미니맵 버튼을 드래그해서 위치를 바꿀 수 있습니다.")
 note(338,"전체 캐릭터 합산 기준으로 최근 거래부터 보관합니다.")
 note(390,"기간과 건수 중 먼저 도달하는 제한을 적용합니다.")
 note(463,"삭제된 내역은 복구할 수 없습니다. 적용 전에 기록을 백업하세요.")
 local status=label(f,40,520,978)
 settings[#settings+1]=status
 local function layout(s,p,j,y,idx)
  local x=cols[idx]
  s:ClearAllPoints()
  s:SetPoint("TOPLEFT",p,"TOPLEFT",x[j]+5,-y)
  s:SetWidth(x[j+1]-x[j]-9)
 end
 local lastFont
 refresh=function()
  f:SetScale(math.min(cfg.scale/100,UIParent:GetWidth()/1090,UIParent:GetHeight()/635))
  if cfg.font~=lastFont then
   local path,_,flags=GameFontHighlight:GetFont()
   for l,delta in pairs(fonts) do l:SetFont(path,cfg.font+delta,flags or "") end
   lastFont=cfg.font
  end
  for i,b in ipairs(tabs) do
   if i==tab then b.bg:SetColorTexture(.89,.69,.32) b.txt:SetTextColor(.06,.07,.1)
   else b.bg:SetColorTexture(.085,.13,.18) b.txt:SetTextColor(.83,.89,.96) end
  end
  for _,b in ipairs(settings) do b:SetShown(tab==7) end
  range:SetShown(tab<6) chars:SetShown(tab<6) src:SetShown(tab<6)
  clear:SetShown(selected~=nil and tab<=2)
  unit:SetShown(tab==4) search:SetShown(tab~=7) find:SetShown(tab~=7)
  range.txt:SetText(periods[period])
  chars.txt:SetText(all and "전체 캐릭터" or "현재 캐릭터")
  src.txt:SetText(source)
  unit.txt:SetText(amber..units[interval].."|r")
  if tab==7 then
   for _,h in ipairs(headers) do h:Hide() end
   for _,r in ipairs(rows) do r:Hide() end
   prev:Hide() nxt:Hide()
   sum:SetText("v0.4.0-alpha.1    /    표시 설정은 즉시 적용됩니다.")
   scale.txt:SetText("창 크기    "..cfg.scale.."%")
   font.txt:SetText("글자 크기    "..cfg.font)
   map.txt:SetText("미니맵 버튼    "..(cfg.hidden and "숨김" or "표시"))
   limit.txt:SetText("보관 건수    "..comma(pendingLimit))
   days.txt:SetText("보관 기간    "..(pendingDays==0 and "무제한" or pendingDays.."일"))
   save.txt:SetText(confirm and red..comma(confirm).."건 삭제 확정|r" or "보관 설정 적용")
   status:SetText("현재 "..comma(#db).."건    /    적용 중 "..comma(cfg.limit).."건 · "..(cfg.days==0 and "기간 무제한" or cfg.days.."일").."    /    "..red.."삭제 예정 "..comma(removed()).."건|r")
   foot:SetText("버튼을 클릭하면 다음 설정값으로 바뀝니다.")
   return
  end
  for _,t in ipairs(db) do
   if t.id and (not t.name or t.name:sub(1,1)=="#") then t.name=item(t.id) end
  end
  local list,inc,out,peak=collect(search:GetText():lower())
  if tab==6 then sum:SetText("조회한 캐릭터 합계    "..paint(inc))
  else sum:SetText("획득  "..paint(inc).."     소모  "..paint(out,red).."     차액  "..paint(inc-out)) end
  local idx=math.max(1,tab-1)
  local titles=names[idx]
  titles[1]=idx==3 and (interval==2 and "주 시작일" or "기간") or titles[1]
  if idx==1 then titles[6]=tab==1 and "실제 획득" or "실제 소모" end
  for j,h in ipairs(headers) do
   h:SetShown(j<=#titles)
   if j<=#titles then
    layout(h,f,j,142,idx)
    h:SetPoint("TOPLEFT",f,"TOPLEFT",cols[idx][j]+23,-142)
    h:SetText(amber..titles[j].."|r")
   end
  end
  local pages=math.max(1,math.ceil(#list/12))
  page=math.max(1,math.min(page,pages))
  prev:SetShown(page>1) nxt:SetShown(page<pages)
  local msg=tab==4 and "초록 획득 · 빨강 소모    /    거래가 있는 기간만 표시" or tab==5 and "아이템 ID별 합산 · 좌클릭 소모 / 우클릭 획득" or tab==6 and "접속한 캐릭터의 마지막 잔액 · 전투부대 은행 제외" or "출처 우클릭으로 필터 초기화 · 휠로 페이지 이동"
  if selected then msg="품목  "..selected.key end
  foot:SetText((#list==0 and "해당 내역 없음" or comma(#list).."건").."    |    "..page.." / "..pages.."    |    "..msg)
  for i,r in ipairs(rows) do
   local t=list[(page-1)*12+i]
   r:SetShown(t~=nil)
   r.data=t r.ref=nil
   for _,bar in ipairs(r.bars) do bar:Hide() end
   if t then
    local cells
    if tab<=2 then
     r.ref=details(t)
     cells={date("%m/%d %H:%M",t.time),t.source,decorated(t.name,r.ref,t),t.count and comma(t.count) or "-",money(t.gross and t.count and t.gross/t.count),paint(math.abs(t.amount),tab==1 and green or red)}
    elseif tab<=4 then
     cells={t.key,tab==3 and comma(t.n) or "",paint(t.inc),paint(t.out,red),paint(t.inc-t.out)}
     if tab==4 then
      for j,v in ipairs({t.inc,t.out}) do
       if v>0 then r.bars[j]:SetWidth(math.max(1,205*v/peak)) r.bars[j]:Show() end
      end
     end
    elseif tab==5 then
     r.ref=t.link or t.id
     cells={decorated(t.key,r.ref,t),t.noBuy and "?" or comma(t.buy),money(not t.noBuy and t.buy>0 and t.out/t.buy),t.noSell and "?" or comma(t.sell),money(not t.noSell and not t.noGross and t.sell>0 and t.total/t.sell),paint(t.inc)}
    else cells={t.char,paint(t.cash),date("%Y-%m-%d %H:%M",t.time)} end
    for j,s in ipairs(r.cells) do
     s:SetShown(j<=#titles)
     if j<=#titles then layout(s,r,j,7,idx) s:SetText(cells[j]) end
    end
   end
  end
 end
 search:SetScript("OnTextChanged",reset)
 f:EnableMouseWheel(true)
 f:SetScript("OnMouseWheel",function(_,d) page=page-(d>0 and 1 or -1) refresh() end)
 f:SetScript("OnShow",refresh)
 f:SetScript("OnHide",function() confirm=false end)
 refresh()
end
SLASH_GOLDNOTE1="/goldnote"
SLASH_GOLDNOTE2="/골드장부"
SlashCmdList.GOLDNOTE=function()
 if not window then build() else window:SetShown(not window:IsShown()) end
end

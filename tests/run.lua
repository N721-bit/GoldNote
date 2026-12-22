time=os.time date=os.date GetTime=os.clock
local hooks,buttons,rows={},{},{}
function hooksecurefunc(a,b,c) hooks[c and b or a]=c or b end
function UnitName() return "본캐" end
function GetRealmName() return "서버" end
local cash=200000000
function GetMoney() return cash end
function GetInboxNumItems() return 1 end
function GetInboxHeaderInfo() return nil,nil,"경매장","판매",1910000 end
function GetInboxInvoiceInfo() return "seller","광석",nil,2000000,2000000,10000,100000,nil,nil,nil,1 end
C_Item={GetItemNameByID=function() return "약초" end}
C_AuctionHouse={}
SlashCmdList={} UISpecialFrames={}
local api={SetScript=function(self,k,v) self[k]=v end,GetWidth=function()return 1200 end,GetHeight=function()return 800 end,GetText=function()return "" end,IsShown=function() return true end,SetText=function(self,v) self.label=v end}
function CreateFrame(kind)
 local f=setmetatable({},{__index=function(_,k)return api[k] or function()end end})
 if kind=="Frame" then table.insert(rows,f) end
 if kind=="Button" then table.insert(buttons,f) end
 if not bus then bus=f end
 return f
end
api.CreateFontString=CreateFrame api.CreateTexture=CreateFrame
UIParent=CreateFrame() bus=nil
GameFontHighlight=CreateFrame()
api.GetFont=function()return "font",14,"" end
api.GetFrameLevel=function()return 1 end
api.GetText=function()return "" end
Minimap=CreateFrame()
GameTooltip=CreateFrame()
C_Item.GetItemInfoInstant=function()return 2 end
C_Item.GetItemInfo=function()return "광석",nil,1,nil,nil,nil,nil,nil,nil,123 end
ITEM_QUALITY_COLORS={[1]={hex="ffffffff"}}
C_Item.GetItemID=function()return 2 end
C_Item.GetItemLink=function()return "item:2" end
C_Item.DoesItemExist=function()return true end
C_AuctionHouse.PostCommodity=true
C_AuctionHouse.CalculateCommodityDeposit=function()return 10000 end
BuyMerchantItem=true
C_MerchantFrame={GetItemInfo=function()return {name="빵",price=100,stackCount=5} end}
GetMerchantItemLink=function()return "item:44" end
local count=0
GetNumBuybackItems=function()return count end
GetBuybackItemInfo=function()return "빵",nil,25,5 end
GetBuybackItemLink=GetMerchantItemLink
GoldNoteDB={{amount=-25000000,time=time()-8640000,char="본캐-서버",source="경매장 구매",name="장비",count=1,gross=25000000,id=3}}
bus=nil
Enum={BankType={Account=2}}
C_Bank={DepositMoney=true,WithdrawMoney=true}
SendMail=true
GetSendMailMoney=function() return 500 end
GetSendMailPrice=function() return 30 end
dofile("GoldNote/GoldNote.lua")
local e=function(...) bus:OnEvent(...) end
e("PLAYER_LOGIN")
e("AUCTION_HOUSE_SHOW")
e("COMMODITY_PRICE_UPDATED",2000000,100000000)
hooks.ConfirmCommoditiesPurchase(1,50)
cash=cash-100000000 e("PLAYER_MONEY") e("PLAYER_MONEY")
local d=GoldNoteDB
assert(#d==2 and d[2].gross/d[2].count==2000000 and d[2].amount==-100000000)
e("AUCTION_HOUSE_CLOSED") e("MAIL_SHOW")
hooks.TakeInboxMoney(1)
cash=cash+1910000 e("PLAYER_MONEY") e("MAIL_INBOX_UPDATE")
assert(#d==3 and d[3].gross/d[3].count==2000000 and d[3].amount==1910000)
assert(d[1].amount+d[2].amount+d[3].amount==-123090000)
e("MAIL_CLOSED")
e("MERCHANT_SHOW")
hooks.BuyMerchantItem(1,10)
cash=cash-200 e("PLAYER_MONEY")
assert(d[4].count==10 and d[4].source=="NPC 구매")
cash=cash+25 e("PLAYER_MONEY") count=1 e("MERCHANT_UPDATE")
assert(d[5].source=="NPC 판매")
e("MERCHANT_CLOSED") e("AUCTION_HOUSE_SHOW")
hooks.PostCommodity({},1,1)
cash=cash-10000 e("PLAYER_MONEY")
assert(d[6].source=="등록 보증금")
assert(d.wallets["본캐-서버"].cash==cash)
SlashCmdList.GOLDNOTE()
local function click(v)
 for _,b in ipairs(buttons) do
 if rawget(b,"txt") and b.txt.label:find(v,1,true) then b:OnClick() return end
 end
 error(v)
end
local function visibleCount()
 local n=0
 for _,r in ipairs(rows) do if rawget(r,"data") then n=n+1 end end
 return n
end
click("소모")
assert(visibleCount()==4)
for _,v in ipairs({"전체 기간","오늘","최근 7일","최근 30일","최근 90일"}) do click(v) end
assert(visibleCount()==3)
click("이번 접속")
local function drill(key)
 click("품목 통계")
 for _,r in ipairs(rows) do
  if rawget(r,"data") and r.data.key=="빵" then
   r:OnMouseUp(key)
   assert(visibleCount()==1)
   click("품목 필터 해제")
   return
  end
 end
 error("missing item")
end
drill("LeftButton")
drill("RightButton")
for _,name in ipairs({"획득","소모","출처 통계","그래프","일별","주별","월별","품목 통계","보유 골드","설정","창 크기","글자 크기","미니맵 버튼","보관 기간","보관 설정 적용"}) do click(name) end
assert(#d==6)
click("삭제 확정")
assert(#d==5)
-- Simulate the client timer, including hooks arriving after PLAYER_MONEY.
local pending
C_Timer={After=function(_,fn) assert(not pending) pending=fn end}
local function flush()
 local fn=pending
 pending=nil
 if fn then fn() end
end
local function delta(v)
 cash=cash+v
 e("PLAYER_MONEY")
end
local startCash,first=cash,#d+1
e("AUCTION_HOUSE_CLOSED")
e("BANKFRAME_OPENED")
hooks.DepositMoney(2,600)
delta(-600)
flush()
assert(d[#d].source=="전투부대 입금")
delta(300)
hooks.WithdrawMoney(2,300)
flush()
assert(d[#d].source=="전투부대 출금")
e("BANKFRAME_CLOSED")
d.wallets["부캐-서버"]={cash=0,time=time()}
local amounts={100,200}
GetInboxNumItems=function() return #amounts end
GetInboxHeaderInfo=function(i) return nil,nil,"부캐","우편",amounts[i] end
GetInboxInvoiceInfo=function(i) return "seller","합금"..i,nil,0,0,0,5,nil,nil,nil,i end
e("MAIL_SHOW")
hooks.TakeInboxMoney(1)
hooks.TakeInboxMoney(2)
delta(300)
flush()
assert(d[#d-1].amount==100 and d[#d].gross==205 and d[#d].batch==2)
assert(d[#d].source=="경매장 판매" and d[#d].count==2)
amounts={125,125}
e("MAIL_INBOX_UPDATE")
hooks.TakeInboxMoney(1)
hooks.TakeInboxMoney(2)
delta(125)
flush()
assert(d[#d].source=="우편 (중복 후보)" and not d[#d].name)
e("MAIL_CLOSED")
amounts={500}
GetInboxInvoiceInfo=function() end
e("MAIL_SHOW")
hooks.TakeInboxMoney(1)
delta(500)
flush()
assert(d[#d].source=="부캐 수령")
hooks.SendMail("부캐")
delta(-530)
flush()
assert(d[#d].source=="부캐 송금" and d[#d].fee==30)
e("MAIL_CLOSED")
count=0
e("MERCHANT_SHOW")
count=2
GetBuybackItemInfo=function(i)return "잡동사니"..i,nil,i*41,i end
GetBuybackItemLink=function(i)return "item:"..(100+i) end
delta(123)
e("MERCHANT_UPDATE")
flush()
assert(d[#d].batch==2 and d[#d-1].amount+d[#d].amount==123)
e("MERCHANT_CLOSED")
e("AUCTION_HOUSE_SHOW")
C_TradeSkillUI={GetItemReagentQualityInfo=function(id) return {qualityTier=id==20 and 1 or 2} end}
for i=20,21 do
 e("COMMODITY_PRICE_UPDATED",i,i)
 hooks.ConfirmCommoditiesPurchase(i,1)
 delta(-i)
 flush()
end
click("품목 통계")
local distinct=0
for _,r in ipairs(rows) do
 if rawget(r,"data") and (r.data.id==20 or r.data.id==21) then
  distinct=distinct+1
  assert(r.data.buy==1)
 end
end
assert(distinct==2)
local net=0
for i=first,#d do net=net+d[i].amount end
assert(net==cash-startCash)
print("OK")

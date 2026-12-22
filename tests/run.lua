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
print("OK")

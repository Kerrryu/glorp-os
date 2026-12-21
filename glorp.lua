-- Glorp 2. Stable verifier and local recovery. No raw code from modems or HTTP.
local seed=[========[b8fd1a119348f17dcb43d0a24ee4eb9d3e8361e37f8d7ba68e22895541ce1dfe68fd3f112a049b7d9ed702a38a065f1ab89bbbcb075e4886ae26b4f76710658fd600c955de4589f198df9d3812216de1837eac8f4e2deea848e959d068002ad50fe9668cd6edf902c0773ad6ebf662bfbf480b9eddc935259f1216a40a9aee4fe5fa3c9db5b47c8f8a771924d98c14503b7264cae4edb1ca4e02eec20a07cbd32d1e5ca99f862ad83c0b0909cec21c137fc7f1bdf47d253627482f6f6738ad6d17adbc1fd9f40da92c59a447b66b9a90b1a1a560aa88a58d46c853a021356022e57163b745d32f6e668aea9f0957a487b74a2f43dc97242767e45ef77e085142
GLORP2 os 9
local api,cmd,name,extra=...
local c=colors
local W,H=term.getSize()
local small=W<44
local color=term.isColor()
local ink,paper,canvas,blue,gray=c.black,c.white,c.lightGray,c.blue,c.gray
local function paint(f,b)
  if not color then
    local dark=b~=paper and b~=canvas and b~=c.lightBlue
    f,b=dark and paper or ink,dark and ink or paper
  end
  term.setBackgroundColor(b);term.setTextColor(f)
end
local function clear()
  term.setCursorBlink(false);paint(ink,canvas);term.clear();term.setCursorPos(1,1)
end
local function at(x,y,s,f,b,n)
  if y>H or y<1 or x>W then return end
  local len=math.min(n or #s,W-x+1)
  paint(f or ink,b or canvas);term.setCursorPos(x,y)
  term.write(s:sub(1,len)..string.rep(" ",math.max(0,len-#s)))
end
local function band(y,s,f,b)at(1,y," "..s,f,b,W) end
local function header(title,sub)
  clear();band(1,title,paper,blue)
  if sub then band(3,sub,gray) end
end
local function prompt(title,sub,secret)
  header(title,sub);band(5,"",ink,paper);term.setCursorPos(2,5)
  return read(secret and "*" or nil)
end
local function message(title,s)
  header(title,s);band(H,"Press any key",paper,blue)
  repeat local event=os.pullEvent() until event=="key" or event=="mouse_click"
end
local staff
local function getStaff()
  if staff==nil then
    local img=api.staff();staff=img and img.run() or false
    if staff then staff.version=img.version end
  end
  return staff
end
local function pinHash(x)return api.digest("Glorp2/local/"..x) end
local function authorize(candidate)
  local team=getStaff() or candidate
  if not team then message("Staff only","Run glorp enroll first");return false end
  local now=os.epoch("utc")
  if (tonumber(api.read("until")) or 0)>now then
    message("Locked","Wait up to 60 seconds");return false
  end
  local code=prompt("Glorp  /  Staff","Enter PIN or leave blank",true)
  if code=="" then return false end
  if pinHash(code)==(api.read("pin") or team.pin) then
    api.write("attempts","0");return true
  end
  local attempts=(tonumber(api.read("attempts")) or 0)+1
  if attempts>=3 then api.write("until",tostring(os.epoch("utc")+60000));attempts=0 end
  api.write("attempts",tostring(attempts))
  message("Access denied",attempts==0 and "Locked for 60 seconds" or "Incorrect PIN")
  return false
end
local channel="glorp.os.2"
local function network()
  -- Keep the stockroom cable for peripherals. Radio traffic goes over the top modem.
  if peripheral.hasType("top","modem") then
    if not rednet.isOpen("top") then rednet.open("top") end
    return true
  end
  for _,s in ipairs(peripheral.getNames()) do
    if peripheral.hasType(s,"modem") then
      if not rednet.isOpen(s) then rednet.open(s) end
      return true
    end
  end
end
local function mode()return api.read("updates") or "auto" end
local defaultSource="https://raw.githubusercontent.com/Kerrryu/glorp-os/main/glorp.release"
local function address()return api.read("source") or defaultSource end
local function fetch(url)
  assert(url:match("^https://[%w%.%-]+/[%w%._/%-]+$") and #url<=200,"HTTPS file required")
  assert(http and http.get,"No HTTP")
  local r,e,failed=http.get({url=url,redirect=false,binary=true,timeout=8})
  if failed then failed.close() end
  assert(r,e or "No response")
  local ok,blob=pcall(function()
    assert(r.getResponseCode()==200,"Download error")
    local rows,n={},0
    while true do
      local chunk=r.read(8192)
      if not chunk or chunk=="" then break end
      n=n+#chunk
      assert(n<=98000,"Oversize download")
      rows[#rows+1]=chunk
    end
    return table.concat(rows)
  end)
  r.close();assert(ok,blob);return blob
end
local function importFile(kind)
  local file=kind=="os" and "glorp.release" or "glorp.staff"
  clear()
  print("Glorp / "..kind)
  print("Drop "..file)
  print("Q to cancel")
  while true do
    local event,x=os.pullEvent()
    if event=="char" and x=="q" then return nil end
    if event=="file_transfer" then
      local files=x.getFiles()
      if #files~=1 or files[1].getName()~=file then
        for _,f in ipairs(files) do f.close() end
        error("Drop only "..file,0)
      end
      local f=files[1];local data=f.readAll();f.close()
      return data
    end
  end
end
local function accept(blob)
  if not blob then return "Cancelled" end
  if blob==api.blob then return "Up to date" end
  local ok,changed=pcall(api.stage,blob,"os")
  if not ok then return "Rejected release" end
  return changed and "reload" or "Up to date"
end
local function sync()
  local url=address()
  if url~="" then
    local ok,data=pcall(fetch,url)
    if not ok then return "HTTPS offline" end
    return accept(data)
  end
  if not network() then return "No modem" end
  rednet.broadcast(api.version,channel..".get")
  local stop=os.clock()+3
  local seen=false
  for _=1,4 do
    local timeout=stop-os.clock()
    if timeout<=0 then break end
    local from,msg=rednet.receive(channel..".reply",timeout)
    if not from then break end
    if type(msg)=="string" and #msg<98001 then
      local status=accept(msg)
      if status=="reload" then return status end
      seen=status
    elseif type(msg)=="number" and msg==api.version then return "Hub current" end
  end
  return seen or "Hub offline"
end
local function host()
  assert(network(),"Hub needs a modem")
  local requests,served,stamp={},0,os.clock()
  local msg="Serving public OS + apps"
  local function draw()
    clear()
    print("GLORP  /  UPDATE HUB")
    print("OS 2."..api.version.."   PC "..os.getComputerID())
    print("Sent "..served.." releases")
    print("")
    print(msg)
    print("")
    print("U Upload    Q Exit")
  end
  draw()
  while true do
    local ev,id,m,proto=os.pullEvent()
    if ev=="rednet_message" and proto==channel..".get" and type(m)=="number" and m>=0 then
      if os.clock()-stamp>10 then requests={};stamp=os.clock() end
      if not requests[id] or os.clock()-requests[id]>=3 then
        requests[id]=os.clock()
        if m<api.version then
          rednet.send(id,api.blob,channel..".reply")
          served=served+1;draw()
        else rednet.send(id,api.version,channel..".reply") end
      end
    elseif ev=="char" and id=="q" then return
    elseif ev=="char" and id=="u" then
      local ok,status=pcall(function()
        if authorize() then return accept(importFile("os")) end
        return "Locked"
      end)
      if ok and status=="reload" then return "rehost" end
      msg=ok and status or "Upload rejected";draw()
    end
  end
end

local catalog={
  {"Iron ingots","minecraft:iron_ingot",16},
  {"Copper ingots","minecraft:copper_ingot",16},
  {"Redstone","minecraft:redstone",16},
  {"Torches","minecraft:torch",32},
  {"Baked potatoes","minecraft:baked_potato",8},
  {"Magnetic coils","oritech:magnetic_coil",6},
  {"Motors","oritech:motor",2}
}
local function shoppingList()
  local qty={}
  for i=1,#catalog do qty[i]=tonumber(api.read("lot"..i)) or 0 end
  while true do
    header("Glorper   /   My list","Local list  /  No orders")
    for i,r in ipairs(catalog) do
      band(4+i,("%d %-14s%3d x%d"):format(i,r[1],r[3],qty[i]),qty[i]>0 and blue or ink,paper)
    end
    band(13,"Pick a lot to add it",gray)
    band(14,"9 lots max per item",gray)
    band(H," C  Clear      Q  Back",paper,blue)
    local e,k,x,y=os.pullEvent()
    if e=="mouse_click" then e,k="char",y==H and (x<12 and "c" or "q") or tostring(y-4) end
    if e=="char" then
      if k=="q" then return end
      for i=1,#catalog do
        if k=="c" or k==tostring(i) then
          qty[i]=k=="c" and 0 or math.min(9,qty[i]+1);api.write("lot"..i,tostring(qty[i]))
        end
      end
    end
  end
end
-- Page-sized replies keep the catalog usable on pockets and large networks.
local function cleanPage(r)
  local function num(n,max)return type(n)=="number" and n>=0 and n<=max and n%1==0 end
  local function item(s)return type(s)=="string" and #s<=104 and s:match("^[%w_.-]+:[%w_./-]+$") end
  if type(r)~="table" or r.market~=true or type(r.online)~="boolean" then return end
  if not r.online then return {market=true,online=false} end
  if type(r.rows)~="table" or #r.rows>7 or not num(r.page,100000) or not num(r.pages,100000) or
     r.page<1 or r.page>r.pages or type(r.prime)~="boolean" or type(r.auto)~="boolean" then return end
  for i,v in ipairs(r.rows) do
    if i>7 or type(v)~="table" or not item(v.item) or type(v.title)~="string" or #v.title>40 or v.title:find("%c") or
      not num(v.n,64) or v.n==0 or not num(v.lots,1e9) or not num(v.count,1e9) or type(v.make)~="boolean" then return end
  end
  local t=r.ticket
  if t~=nil and (type(t)~="table" or not num(t.no,1e9) or not item(t.item) or not num(t.n,64) or
    not ({Queued=true,Making=true,Review=true,Done=true,Ready=true,Declined=true})[t.state]) then return end
  if r.error and (type(r.error)~="string" or #r.error>24 or r.error:find("%c")) then return end
  return r
end
local function market(id,first)
  local data,page,query,prime,choice,notice=first,1,"",false,nil,nil
  local protocol="glorper.pickup.1"
  local function fetchPage(row)
    local tag=tostring(math.random(100000,999999))..tostring(math.random(100000,999999))
    local m={op=row and "purchase" or "view",page=page,query=query,tag=tag}
    if row then
      m.key=tag;m.item=row.item;m.qty=row.n;m.make=row.make;m.mode=prime and "prime" or "pickup"
    end
    choice=nil;notice=nil;data=nil
    header("Glorper   /   #"..id,row and "Placing order..." or "Refreshing shelves...")
    if network() and rednet.send(id,m,protocol) then
      local untilTime=os.clock()+5
      for _=1,12 do
        local wait=untilTime-os.clock()
        if wait<=0 then break end
        local pc,r=rednet.receive(protocol..".reply",wait)
        if not pc then break end
        if pc==id and type(r)=="table" and r.tag==tag then data=cleanPage(r);break end
      end
    end
    if not data then notice=row and "Unconfirmed. R to check" or "Offline / R to retry"
    elseif data.online then notice=data.error;page=data.page end
  end
  while true do
    local ok=data and data.online
    local t=ok and data.ticket
    local active=t and t.state~="Done" and t.state~="Declined"
    header("Glorper  /  #"..id.."  "..(prime and "PRIME" or "Pickup"))
    if ok then
      band(2,("[ %d/%d ]  %s"):format(page,data.pages,query~="" and query or (data.auto and "Auto" or "Staff")),blue)
      band(3,small and "  Product       Lot Free" or "  Product                   Lot  Stock    Free",gray)
      for i,v in ipairs(data.rows) do
        local avail=v.make and "Make" or tostring(v.lots)
        local s=small and ("%d %-14s %2d %4s"):format(i,v.title:sub(1,14),v.n,avail) or
          ("%d %-24s %4d %6d %7s"):format(i,v.title:sub(1,24),v.n,v.count,avail)
        band(3+i,s,v.lots>0 and ink or v.make and blue or gray,choice==v and c.lightBlue or paper)
      end
      if #data.rows==0 then band(6,"No matching items",gray) end
    else band(5,"Warehouse offline",c.red) end
    if choice then
      band(11,(choice.make and "Make " or "Order ")..choice.n.." x "..choice.title,blue)
      band(12,choice.item:gsub("^minecraft:",""),gray)
      band(13,prime and "Deliver to paired home" or "Collect at warehouse")
      band(14,"Y Confirm    N Cancel",paper,blue)
    else
      if t then
        band(11,"#"..t.no.."  "..t.state.."  "..(t.prime and "Prime" or "Desk"),blue)
        band(12,t.n.." x "..t.item:gsub("^minecraft:",""):gsub("_"," "))
      end
      local hint=t and ({Making="Manufacturing...",Queued=data.auto and "Waiting for dispatch" or "Waiting for staff",Ready=t.prime and "Collect at home" or "Collect at warehouse",Review="Contact staff",Done="Collected"})[t.state]
      band(13,notice or hint or "1-7 Choose a product",notice and c.red or blue)
      band(14,prime and "P  Switch to pickup" or ok and data.prime and "P  Deliver to home" or "Pickup at warehouse",ink,paper)
      band(15,"[ Prev   ] Next  / Find",ink,paper)
      band(16,"R Refresh    C Connect",ink,paper)
      band(17,"L My shopping list",ink,paper)
    end
    band(H,"Q  Close",paper,blue)
    local timer=not choice and os.startTimer(10)
    local e,k,x,y
    repeat e,k,x,y=os.pullEvent() until e=="char" or e=="mouse_click" or (timer and e=="timer" and k==timer)
    if timer then os.cancelTimer(timer) end
    if e=="timer" then fetchPage()
    else
      if e=="mouse_click" then
        k=y==H and "q" or y==14 and (choice and (x<13 and "y" or "n") or "p") or
          y==15 and (x<10 and "[" or x<18 and "]" or "/") or y==16 and (x<13 and "r" or "c") or
          y==17 and "l" or y>=4 and y<=10 and tostring(y-3) or ""
      end
      if k=="q" then return
      elseif choice then
        if k=="y" then fetchPage(choice) elseif k=="n" then choice=nil end
      elseif k=="c" then return "connect"
      elseif k=="r" then fetchPage()
      elseif k=="l" then shoppingList()
      elseif k=="/" then query=prompt("Find products","Blank shows all"):sub(1,30);page=1;fetchPage()
      elseif k=="[" or k=="]" then page=math.max(1,page+(k=="[" and -1 or 1));fetchPage()
      elseif k=="p" and ok and (data.prime or prime) then prime=not prime
      elseif ok and not active and data.rows[tonumber(k)] then
        local row=data.rows[tonumber(k)]
        if row.lots>0 or row.make then choice=row else notice="Sold out" end
      end
    end
  end
end

-- Public read-only viewer. No controls for orders, no operator bundle.
local function display(target)
  local key="ops-screen"
  if target=="off" then api.write(key,"");return "Display startup off" end
  local id=tonumber(target)
  assert(id and id>=0 and id<=2147483647 and id%1==0 and id~=os.getComputerID(),"glorp display <warehouse ID>")
  local protocol="glorper.pickup.1"
  local mode,page=1,1
  local mon,previousScale,prior,frames=nil,nil,{},{}
  local stats,shelf,last,stale,history=nil,nil,nil,false,{}
  local palette={0xF0F7FF,0xFFB454,0xC59BFF,0x59BDFF,0xFFDB72,0x48E4A4,0xFF8BB8,0x27445C,
    0x9BB4C8,0x32E0DE,0x8975FA,0x2678F4,0x203850,0x123E39,0xFF627B,0x081424}
  local ink,base,card,dim,rail,mint,aqua,sky,gold,red="0","f","c","8","7","5","9","3","4","e"
  local function safe(s,n)return type(s)=="string" and #s<=n and not s:find("%c") end
  local function number(n)return type(n)=="number" and n>=0 and n<1e10 and n%1==0 end
  local function good(s)
    if type(s)~="table" or type(s.auto)~="boolean" or not safe(s.making,104) then return end
    for _,k in ipairs({"units","slots","bins","products","low","open","ready","review","total","done","made"}) do
      if not number(s[k]) then return end
    end
    if s.low>s.products or s.open>8 or s.ready+s.review>s.open or s.done>s.total or type(s.top)~="table" or #s.top>5 then return end
    for i,row in ipairs(s.top) do
      if i>5 or type(row)~="table" or not safe(row[1],40) or not number(row[2]) then return end
    end
    return s
  end
  local function sample(s)
    local t=math.floor(os.epoch("utc")/20000)
    for k in pairs(history) do if k<t-29 or k>t then history[k]=nil end end
    history[t]={units=s.units,made=s.made,done=s.done}
  end
  local function compact(n)
    if n<10000 then return tostring(n) end
    return n<1000000 and math.floor(n/1000).."k" or n<1000000000 and math.floor(n/1000000).."m" or math.floor(n/1000000000).."b"
  end
  -- Blit the changed rows only. Each advanced monitor character holds 2 x 3 subpixels.
  local glyphs={
    ["0"]="0e11131119110e",["1"]="040c040404040e",["2"]="0e11010204081f",
    ["3"]="1e01010e01011e",["4"]="02060a121f0202",["5"]="1f10101e01011e",
    ["6"]="0e10101e11110e",["7"]="1f010204080808",["8"]="0e11110e11110e",["9"]="0e11110f01010e",
    k="101011121c1211",m="00001a15151515",b="10101e1111111e"}
  local function draw(d,wall)
    local w,h=d.getSize()
    local big=wall and w>=54 and h>=23
    local wide=wall and w>=85 and h>=36
    local a,f,b={},{},{}
    for y=1,h do a[y]=(" "):rep(w);f[y]=ink:rep(w);b[y]=base:rep(w) end
    local function splice(s,x,v)return s:sub(1,x-1)..v..s:sub(x+#v) end
    local function put(x,y,s,col,bg)
      if x<1 or x>w or y<1 or y>h then return end
      s=tostring(s):sub(1,w-x+1)
      a[y]=splice(a[y],x,s);f[y]=splice(f[y],x,(col or ink):rep(#s))
      if bg then b[y]=splice(b[y],x,bg:rep(#s)) end
    end
    local function box(x,y,n,r,color)
      for j=y,y+r-1 do put(x,j,(" "):rep(n),ink,color) end
    end
    local function right(x,y,s,col,bg)put(x-#s+1,y,s,col,bg)end
    local function pixels(x,y,width,height,test,fg,bg)
      for j=0,height-1 do for i=0,width-1 do
        local q=0
        for bit=0,5 do if test(2*i+bit%2,3*j+math.floor(bit/2)) then q=q+2^bit end end
        if q>=32 then put(x+i,y+j,string.char(191-q),bg,fg)
        else put(x+i,y+j,string.char(128+q),fg,bg) end
      end end
    end
    local function numeral(x,y,n,col)
      local s=compact(n)
      local scale=wide and #s<=4 and 2 or 1
      pixels(x,y,#s*3*scale,3*scale,function(u,v)
        u,v=math.floor(u/scale),math.floor(v/scale)
        if v==0 or v>7 or u%6==5 then return false end
        local i=math.floor(u/6)+1
        local bits=tonumber(glyphs[s:sub(i,i)]:sub(v*2-1,v*2),16)
        return math.floor(bits/2^(4-u%6))%2==1
      end,col,card)
    end
    local function bar(x,y,n,value,maxi,col)
      local full=math.min(n,math.max(value>0 and 1 or 0,math.floor(n*value/math.max(1,maxi)+0.5)))
      box(x,y,n,1,rail);box(x,y,full,1,col)
    end
    local function chart(x,y,n,rows,k,col)
      local t=math.floor(os.epoch("utc")/20000)
      local lo,hi,first,finish
      for j=t-29,t do
        local v=history[j] and history[j][k]
        if v then lo=math.min(lo or v,v);hi=math.max(hi or v,v);first=first or v;finish=v end
      end
      if not first then return end
      local function level(u)
        local rec=history[t-29+math.floor(30*u/(2*n))]
        if not rec then return end
        return 3*rows-2-math.floor((3*rows-3)*(hi==lo and 0.4 or (rec[k]-lo)/(hi-lo))+0.5)
      end
      pixels(x,y,n,rows,function(u,v)
        local l=level(u)
        if not l then return false end
        local prev=level(math.max(0,u-1)) or l
        return v>=math.min(l,prev) and v<=math.max(l,prev) or v>l and (v+u)%5==0
      end,col,card)
      put(x,y+rows,"-10m",dim);right(x+n-1,y+rows,"now",dim)
      local delta=finish-first
      put(x+math.floor(n/2)-3,y+rows,(delta>=0 and "+" or "")..delta,col)
    end
    local s=stats
    local live=not s and (stale and "OFFLINE" or "LINKING") or stale and "STALE" or "LIVE"
    local accent=stale and red or mint
    box(1,1,w,1,card)
    put(2,1,"///",aqua);put(6,1,"GLORPER",ink)
    if w>=40 then put(15,1,wall and "OPERATIONS" or "DESK CONTROL",dim) end
    right(w-11,1,"#"..id,sky)
    right(w-1,1," "..live.." ",base,accent)
    local function detail(y,k,v,col)
      put(2,y,k,dim);right(w-1,y,tostring(v),col or ink)
    end
    if not s then
      put(2,4,stale and "Warehouse unavailable" or "Connecting to warehouse",stale and red or sky)
      put(2,6,"Waiting for a fresh reply",dim)
      put(2,8,"Check the modem and warehouse PC.",dim)
    elseif w<43 or h<18 then
      detail(3,"Units",s.units,aqua);detail(4,"Orders",s.open);detail(5,"Ready",s.ready,mint)
      detail(6,"Review",s.review,red);detail(7,"Done",s.done);detail(8,"Made",s.made)
    elseif wall and mode==2 then
      put(2,3,"WAREHOUSE STOCK",aqua)
      if shelf then
        right(w-1,3,"PAGE "..shelf.page.." / "..shelf.pages,sky)
        put(2,5,"PRODUCT",dim);right(w-17,5,"LOT",dim);right(w-10,5,"UNITS",dim);right(w-2,5,"FREE",dim)
        if wide then put(31,5,"STOCK  /  4 LOT TARGET",dim) end
        for i,v in ipairs(shelf.rows) do
          local y=wide and 8+(i-1)*4 or 6+(i-1)*(h>=22 and 2 or 1)
          box(2,wide and y-1 or y,w-2,wide and 3 or 1,card)
          if wide then bar(31,y,w-55,v.count,math.max(1,v.n)*4,v.make and gold or sky) end
          put(3,y,v.title:sub(1,w-24),ink);right(w-17,y,tostring(v.n),dim)
          right(w-10,y,compact(v.count),aqua)
          right(w-2,y,v.make and "MAKE" or compact(v.lots),v.lots>0 and mint or gold)
        end
      else put(2,7,"Reading shelves...",dim) end
      put(2,h-2,"<  PREV",sky);right(w-1,h-2,"NEXT  >",sky)
    elseif wall and mode==3 then
      put(2,3,"TOP PRODUCTS  /  COLLECTED LOTS",aqua)
      if #s.top==0 then put(2,5,"No collections yet",dim) end
      for i,v in ipairs(s.top) do
        put(2,4+i,v[1]:sub(1,17));bar(21,4+i,w-29,v[2],s.top[1][2],i==1 and mint or sky)
        right(w-1,4+i,compact(v[2]))
      end
      local n=math.floor((w-3)/2)
      box(2,11,n,h-12,card);box(n+3,11,n,h-12,card)
      put(3,12,"COLLECTED",mint);put(n+4,12,"MADE",gold)
      chart(3,13,n-2,h-16,"done",mint);chart(n+4,13,n-2,h-16,"made",gold)
    elseif big then
      local n=math.floor((w-4)/3)
      local function cardAt(i,label,value,note,col)
        local x=2+i*(n+1)
        box(x,3,n,wide and 8 or 5,card);put(x+1,3,label,col)
        numeral(x+1,4,value,ink);put(x+1,wide and 10 or 7,note:sub(1,n-1),dim)
      end
      cardAt(0,"IN STOCK",s.units,s.bins.." bins",aqua)
      cardAt(1,"OPEN ORDERS",s.open,s.ready.." ready",gold)
      cardAt(2,"COLLECTED",s.done,s.total.." placed",mint)
      local split=math.floor(w*0.59)
      local x=split+2
      if wide then
        box(2,12,split-1,10,card);box(x,12,w-x,10,card)
        put(3,12,"STOCK LEVEL",aqua);right(split-1,12,"UNITS  /  10 MIN",dim)
        chart(3,13,split-3,8,"units",aqua)
        put(x+1,12,"ORDER QUEUE",gold);right(w-2,12,s.open.." / 8",ink)
        local step=math.floor((w-x-1)/8)
        for i=1,8 do
          box(x+1+(i-1)*step,14,step-1,2,i<=s.review and red or i<=s.review+s.ready and mint or i<=s.open and gold or rail)
        end
        for i,v in ipairs({{"In progress",s.open-s.ready-s.review,gold},{"Ready to collect",s.ready,mint},{"For review",s.review,s.review>0 and red or dim}}) do
          put(x+1,15+i*2,v[1],dim);right(w-2,15+i*2,tostring(v[2]),v[3])
        end
        box(2,23,split-1,h-25,card)
        put(3,23,"TOP PRODUCTS",mint);right(split-1,23,"COLLECTED LOTS",dim)
        if #s.top==0 then
          put(3,26,"Waiting for the first pickup",ink)
          put(3,28,"Rankings update when orders are collected.",dim)
        end
        for i,v in ipairs(s.top) do
          local y=23+i*2
          put(3,y,v[1]:sub(1,19));bar(24,y,split-30,v[2],s.top[1][2],i==1 and mint or sky)
          right(split-1,y,compact(v[2]))
        end
        box(x,23,w-x,5,card)
        put(x+1,23,"CATALOG",sky);right(w-2,23,s.products.." SKUs",dim)
        bar(x+1,25,w-x-2,s.products-s.low,s.products,sky)
        put(x+1,27,(s.products-s.low).." available",ink);right(w-2,27,s.low.." out",s.low>0 and gold or dim)
        box(x,29,w-x,h-31,card)
        put(x+1,29,"PRODUCTION",mint);right(w-2,29,s.auto and "AUTO" or "STAFF",dim)
        put(x+1,31,s.making=="-" and "Idle" or s.making:sub(1,w-x-2),s.making=="-" and dim or mint)
        put(x+1,33,compact(s.made).." units made",ink)
      else
      box(2,9,split-1,7,card);box(x,9,w-x,7,card)
      put(3,9,"STOCK LEVEL",aqua);right(split-1,9,"UNITS",dim)
      chart(3,10,split-3,5,"units",aqua)
      put(x+1,9,"ORDER QUEUE",gold);right(w-2,9,s.open.."/8",ink)
      for i=1,8 do box(x+1+(i-1)*2,11,1,1,i<=s.review and red or i<=s.review+s.ready and mint or i<=s.open and gold or rail) end
      for i,v in ipairs({{"In progress",s.open-s.ready-s.review,gold},{"To collect",s.ready,mint},{"Review",s.review,s.review>0 and red or dim}}) do
        put(x+1,12+i,v[1],dim);right(w-2,12+i,tostring(v[2]),v[3])
      end
      box(2,17,split-1,h-18,card);box(x,17,w-x,h-18,card)
      put(3,17,"CATALOG",sky);right(split-1,17,s.products.." SKUs",dim)
      bar(3,19,split-3,s.products-s.low,s.products,sky)
      put(3,21,(s.products-s.low).." available",ink);right(split-1,21,s.low.." out",s.low>0 and gold or dim)
      put(x+1,17,"PRODUCTION",mint);right(w-2,17,s.auto and "AUTO" or "STAFF",dim)
      put(x+1,19,s.making=="-" and "Idle" or s.making:sub(1,w-x-2),s.making=="-" and dim or mint)
      put(x+1,21,compact(s.made).." units made",ink)
      end
    else
      detail(3,"Stock / "..s.bins.." bins",s.units.." units",aqua)
      detail(4,"Products",s.products.." listed  /  "..s.low.." out")
      detail(5,"Orders",s.done.." collected  /  "..s.total.." total",mint)
      detail(6,"Queue",s.open.." open  /  "..s.ready.." ready",gold)
      detail(7,"Review",s.review,s.review>0 and red or dim)
      detail(8,"Production",s.made.." made  /  "..(s.making=="-" and "idle" or s.making:sub(1,18)))
      put(2,10,"TOP PRODUCTS    /    COLLECTED LOTS",sky)
      if #s.top==0 then put(2,12,"Waiting for first collection",dim) end
      for i,v in ipairs(s.top) do
        put(2,i+10,v[1]:sub(1,17));bar(21,i+10,w-29,v[2],s.top[1][2],i==1 and mint or sky)
        right(w-1,i+10,compact(v[2]))
      end
      if not wall then put(2,h-2,mon and "Wall   1 Overview   2 Stock   3 Trends" or "Waiting for monitor",sky) end
    end
    if stale then
      box(1,h,w,1,red);put(2,h,last and ("Last update "..math.floor((os.epoch("utc")-last)/1000).."s ago / reconnecting") or "Retrying link...",base)
    elseif wall then
      local third=math.floor(w/3)
      for i,v in ipairs({"1 Overview","2 Stock","3 Trends"}) do
        local x=1+(i-1)*third;box(x,wide and h-1 or h,i==3 and w-x+1 or third,wide and 2 or 1,i==mode and aqua or rail)
        put(wide and x+math.floor((third-#v)/2) or x+1,h,v:sub(1,math.max(0,third-1)),i==mode and base or ink)
      end
    else
      box(1,h,w,1,rail);put(2,h,"[ ] Pages   R Refresh   Q Exit   /   6s sync",ink)
    end
    local old=frames[d] or {}
    for y=1,h do
      local code=a[y]..f[y]..b[y]
      if old[y]~=code then d.setCursorPos(1,y);d.blit(a[y],f[y],b[y]);old[y]=code end
    end
    frames[d]=old
  end
local function prepare(d)
    local saved={}
    prior[d]=saved
    d.setCursorBlink(false)
    if d.isColor() and d.getPaletteColor and d.setPaletteColor then
      for i,tint in ipairs(palette) do
        local k=2^(i-1)
        saved[k]={d.getPaletteColor(k)}
        d.setPaletteColor(k,tint)
      end
    end
  end
  local function release(d)
    if not d then return end
    pcall(function()
      for k,v in pairs(prior[d] or {}) do d.setPaletteColor(k,table.unpack(v)) end
      d.setBackgroundColor(colors.black);d.setTextColor(colors.white);d.clear();d.setCursorPos(1,1)
      if d==mon and previousScale then d.setTextScale(previousScale) end
    end)
    prior[d]=nil;frames[d]=nil
  end
  local function render()
    if not mon then
      local found=peripheral.find("monitor")
      if found then
        local ok=pcall(function()
          previousScale=found.getTextScale()
          if previousScale~=0.5 then found.setTextScale(0.5) end
          prepare(found)
        end)
        if ok then mon=found end
      end
    end
    if mon and not pcall(draw,mon,true) then
      frames[mon]=nil;prior[mon]=nil;mon=nil
    end
    draw(term,false)
  end
  local function run()
    prepare(term)
    local poll,fetch,timeout,tag,kind
    local function cancel(t)if t then os.cancelTimer(t) end end
    local function query(op)
      cancel(timeout)
      tag=tostring(math.random(100000,999999))..tostring(math.random(100000,999999))
      kind=op
      timeout=os.startTimer(4)
      if network() then rednet.send(id,{op=op,tag=tag,page=page},protocol) end
    end
    local function refresh()
      cancel(poll);cancel(fetch);fetch=nil
      query("stats")
      poll=os.startTimer(6)
    end
    local function browse(n)
      mode=2;page=math.max(1,n);shelf=nil
      cancel(fetch);fetch=os.startTimer(0.35)
    end
    render();refresh()
    while true do
      local e,k,m,p=os.pullEvent()
      local change=true
      if e=="rednet_message" and k==id and p==protocol..".reply" and type(m)=="table" and tag and m.tag==tag then
        cancel(timeout);timeout=nil;tag=nil
        if kind=="stats" then
          local s=m.online==true and good(m.stats)
          stale=not s
          if s then
            stats=s;last=os.epoch("utc");sample(s)
            if mode==2 then cancel(fetch);fetch=os.startTimer(0.35) end
          end
        elseif kind=="view" then
          local r=cleanPage(m)
          if r and r.online and r.page<=r.pages then
            shelf={rows=r.rows,page=r.page,pages=r.pages};page=r.page
          else shelf=nil;stale=true end
        end
      elseif e=="timer" and k==timeout then
        tag=nil;timeout=nil;stale=true
        if kind=="view" then shelf=nil end
      elseif e=="timer" and k==poll then refresh();change=false
      elseif e=="timer" and k==fetch then
        fetch=nil
        if mode==2 then
          if tag then fetch=os.startTimer(0.35) else query("view") end
          cancel(poll);poll=os.startTimer(6)
        end
        change=false
      elseif e=="monitor_resize" or e=="term_resize" or e=="peripheral" or e=="peripheral_detach" then
        frames={}
      elseif e=="char" or e=="monitor_touch" or e=="mouse_click" then
        if e=="monitor_touch" and mon then
          local w,h=mon.getSize()
          if p==h or w>=85 and h>=36 and p==h-1 then k=tostring(math.min(3,math.floor((m-1)/math.max(1,math.floor(w/3)))+1))
          elseif mode==2 and p>=h-3 then k=m<w/2 and "[" or "]"
          else k="" end
        elseif e=="mouse_click" then
          local w,h=term.getSize()
          k=p==h-2 and (m<21 and "1" or m<31 and "2" or "3") or ""
        end
        if k=="q" then cancel(poll);cancel(timeout);cancel(fetch);return
        elseif k=="r" then refresh()
        elseif k=="2" then browse(page)
        elseif k=="1" or k=="3" then mode=tonumber(k)
        elseif mode==2 and (k=="[" or k=="]") then browse(page+(k=="[" and -1 or 1)) end
      else change=false end
      if change then render() end
    end
  end
  api.write(key,tostring(id))
  local ok,why=pcall(run)
  release(mon);release(term)
  if not ok then error(why,0) end
  return "Display closed / glorp display off to disable startup"

end

local pickupProtocol="glorper.pickup.1"
local function requestStore(id,sku,key)
  if not network() then return nil,"Attach a modem" end
  local tag=tostring(math.random(100000,999999))..tostring(math.random(100000,999999))
  local m={op=sku and "order" or "view",sku=sku,tag=tag,key=key}
  if not rednet.send(id,m,pickupProtocol) then return nil,"Check modem" end
  local untilTime=os.clock()+3
  for _=1,10 do
    local wait=untilTime-os.clock()
    if wait<=0 then break end
    local from,r=rednet.receive(pickupProtocol..".reply",wait)
    if not from then break end
    if from==id and type(r)=="table" and r.tag==tag then
      if r.market then return cleanPage(r) end
      if type(r.online)~="boolean" then break end
      if r.online then
        if type(r.count)~="table" or type(r.lots)~="table" then break end
        for i=1,#catalog do
          for _,n in ipairs({r.count[i] or -1,r.lots[i] or -1}) do
            if type(n)~="number" or n<0 or n>99999 or n%1~=0 then return nil,"Bad stock reply" end
          end
        end
      end
      if r.no~=nil then
        if type(r.no)~="number" or r.no<1 or r.no>999999999 or r.no%1~=0 or type(r.sku)~="number" or not catalog[r.sku]
          or not ({Queued=true,Ready=true,Review=true,Done=true,Declined=true})[r.state] then break end
      end
      if r.error and r.error~="Queue full" and r.error~="No full lots" and r.error~="Stock offline" then break end
      return r
    end
  end
  return nil,"Core offline or busy"
end
local function shop()
  local id=tonumber(api.read("store-id"))
  local stock,choose,notice
  local function refresh(sku)
    header("Glorper  /  Pickup 01",sku and "Sending request..." or "Checking stock...")
    local key
    if sku then
      key=tostring(math.random(100000,999999))..tostring(math.random(100000,999999))
    end
    local why
    stock,why=requestStore(id,sku,key)
    choose=nil
    if not stock then notice=sku and "Unconfirmed. R to check" or why;return end
    notice=stock.error or (not stock.online and "Stock offline") or "Select 1-7 for one lot"
    if stock.no then
      if stock.state=="Queued" then notice="Awaiting staff approval"
      elseif stock.state=="Ready" then notice="Collect at Pickup 01"
      elseif stock.state=="Review" then notice="Contact pickup staff" end
    end
  end
  if id then refresh() end
  while true do
    if stock and stock.market then
      if market(id,stock)~="connect" then return end
      id,stock,notice=nil,nil,"Press C to change desk"
    end
    local active=stock and (stock.state=="Queued" or stock.state=="Ready" or stock.state=="Review")
    if not id then
      header("Glorper  /  Connect","Pickup or warehouse")
      band(5,"C  Connect to Core",paper,blue)
      band(7,"L  My shopping list",ink,paper)
      band(10,"Use the desk PC's ID.",gray)
      band(11,"Both PCs need modems.",gray)
      if notice then band(14,notice,c.red) end
    else
      header("Glorper  /  Core #"..id,small and "  Product       Lot Free" or "  Product              Lot    Stock    Free lots")
      for i,r in ipairs(catalog) do
        local online=stock and stock.online
        local available=online and stock.lots[i] or "-"
        local text=small and ("%d %-14s%3d %4s"):format(i,r[1],r[3],available)
          or ("%d %-20s %3d %8s %11s"):format(i,r[1],r[3],online and stock.count[i] or "-",available)
        band(3+i,text,online and stock.lots[i]>0 and ink or gray,i==choose and c.lightBlue or paper)
      end
      if choose then
        band(12,"Get "..catalog[choose][3].." "..catalog[choose][1].."?",blue)
        band(14,"Y  Request    N  Cancel",paper,blue)
      else
        if stock and stock.no then
          band(11,"#"..stock.no.." / "..stock.state,blue)
          band(12,catalog[stock.sku][3].." x "..catalog[stock.sku][1],ink)
        else band(12,"Free = available lots",gray) end
        band(14,notice or "",blue)
        band(16,"R Refresh   C Connect",ink,paper)
        band(17,"L My shopping list",ink,paper)
      end
    end
    band(H,"Q  Back",paper,blue)
    local timer=id and not choose and os.startTimer(12)
    local e,k,x,y
    repeat e,k,x,y=os.pullEvent() until e=="char" or e=="mouse_click" or (timer and e=="timer" and k==timer)
    if timer then os.cancelTimer(timer) end
    if e=="timer" then refresh() end
    if e=="mouse_click" and k==1 then
      e,k="char",""
      if y==H then k="q"
      elseif not id then k=y==5 and "c" or y==7 and "l" or ""
      elseif choose then if y==14 then k=x<=11 and "y" or "n" end
      elseif y==16 then k=x<13 and "r" or "c"
      elseif y==17 then k="l"
      elseif y>=4 and y<=10 then k=tostring(y-3) end
    end
    if e=="char" then
      k=k:lower()
      if k=="q" then return
      elseif choose then
        if k=="y" then refresh(choose) elseif k=="n" then choose=nil end
      elseif k=="l" then shoppingList()
      elseif k=="c" then
        local s=prompt("Connect to Core","Enter pickup PC ID")
        if s~="" then
          local n=tonumber(s)
          if not s:match("^%d+$") or #s>9 or n==os.getComputerID() then notice="Use another PC's ID"
          else
            local old=id;id=n;refresh()
            if stock then api.write("store-id",tostring(id)) else id=old end
          end
        end
      elseif id and k=="r" then refresh()
      elseif id and catalog[tonumber(k)] and not active then
        local i=tonumber(k)
        if not stock or not stock.online then notice="R to refresh"
        elseif stock.lots[i]<1 then notice="No full lots"
        else choose=i end
      end
    end
  end
end

local function stacks()
  while true do
    local n=prompt("Stacks  /  64 per stack","Items? Blank to exit")
    if n=="" then return end
    n=tonumber(n)
    if n and n>=0 and n<100000000 and n==math.floor(n) then
      band(8,"Full stacks   "..math.floor(n/64),ink,paper)
      band(9,"Extra items   "..(n%64),ink,paper)
      band(10,"Slots needed  "..math.ceil(n/64),blue,paper)
    else band(8,"Use a whole number",c.red) end
    band(H,"Any key to continue",paper,blue)
    os.pullEvent("key")
  end
end
local function notes()
  while true do
    header("Notes   /   Shared here","Choose 1-6 to edit")
    for i=1,6 do
      local s=api.read("note"..i) or ""
      band(3+i*2,i.."  "..(s=="" and "+ Add note" or s),s=="" and gray or ink,paper)
    end
    band(H," Q  Back",paper,blue)
    local e,k,x,y=os.pullEvent()
    if e=="mouse_click" then e,k="char",y==H and "q" or tostring((y-3)/2) end
    if e=="char" then
      if k=="q" then return end
      if k:match("^[1-6]$") then
        header("Note "..k,"Blank clears this note")
        band(5,"",ink,paper);term.setCursorPos(2,5)
        api.write("note"..k,read(nil,nil,nil,api.read("note"..k) or ""):sub(1,W-4))
      end
    end
  end
end
local function guide()
  header("Help   /   Glorp OS","Your shortcuts")
  for i,s in ipairs({
    "/   Search apps","1-4 Open a tile","I   My apps / All","P   Pin selected app","M   Manage apps","S   Settings",
    "D   System info","V   Update center","U   Check now","A   Staff access","Q   Return to shell","","Clock uses game time"
  }) do band(i+4,s,ink,paper) end
  band(H," Q  Back",paper,blue)
  repeat local e,k,x,y=os.pullEvent() until (e=="char" and k=="q") or (e=="mouse_click" and y==H)
end
local apps={
  {id="shop",title="Glorper",note="Shop and pickup",icon="G",tint=blue,run=shop},
  {id="stacks",title="Stacks",note="Item calculator",icon="#",tint=c.green,run=stacks},
  {id="notes",title="Notes",note="Shared scratchpad",icon="+",tint=c.red,run=notes},
  {id="help",title="Help",note="Quick start",icon="?",tint=c.orange,run=guide},
}

local function enroll()
  local blob=importFile("staff")
  if not blob then return "Cancelled" end
  local changed=api.stage(blob,"staff",function(img)return authorize(img.run())end)
  staff=nil
  return changed and "Staff tools installed" or "Staff already current"
end
local function boot(id)
  local path="/startup/glorp.lua"
  local function line(p,n,v)
    return "-- Glorp managed boot v"..v..'\nshell.run("'..p..'", "run", "'..n..'")\n'
  end
  assert(id=="menu" or id=="off" or id=="hub" or id=="glorper" or id=="core" or id=="warehouse" or id=="wall","Choose menu/off/hub/core/glorper/warehouse/wall")
  if id=="warehouse" or id=="wall" then assert(getStaff().apps[id],"Update staff bundle") end
  if id=="core" then assert(getStaff().apps.core,"Update staff bundle") end
  if fs.exists(path) then
    local f=assert(fs.open(path,"rb"));local raw=f.readAll() or "";f.close()
    local v,p,n=raw:match('^%-%- Glorp managed boot v([12])\nshell.run%("([^"]+)", "run", "([a-z0-9_]+)"%)\n$')
    assert(v and (p=="/rom/programs/glorp.lua" or p=="/glorp.lua") and raw==line(p,n,v),"Custom startup left alone")
  end
  if id~="off" then
    assert(not fs.exists("/startup.lua") and (not fs.exists("/startup") or fs.isDir("/startup")),"Existing startup left alone")
    if fs.exists("/startup") then
      for _,s in ipairs(fs.list("/startup")) do assert(s=="glorp.lua","Other startup left alone") end
    end
    local p="/"..shell.getRunningProgram():gsub("^/","")
    assert(p=="/rom/programs/glorp.lua" or p=="/glorp.lua","Run from ROM or root")
    fs.makeDir("/startup")
    local f=assert(fs.open(path,"wb"));f.write(line(p,id,2));f.close()
  elseif fs.exists(path) then fs.delete(path) end
  api.write("boot",id)
  if id=="off" then
    local f=assert(fs.open("/.glorp/shell","wb"));f.write("1");f.close()
  end
  return "Next boot / "..id
end
local function source(s)
  if s=="cloud" then s=defaultSource end
  assert(s and (s=="rednet" or (#s<=200 and s:match("^https://[%w%.%-]+/[%w%._/%-]+$"))),"Use rednet or HTTPS file")
  api.write("source",s=="rednet" and "" or s)
  return "Source saved"
end
local function staffApp(id,arg)
  local team=getStaff()
  assert(team and team.apps[id],"Unknown staff app")
  assert(id~="glorper" or (not pocket and not turtle),"Requires PC")
  clear()
  if id=="core" or id=="warehouse" or id=="wall" then
    assert(not pocket and not turtle,"Requires PC")
    return team.apps[id](api,authorize,network,arg,catalog)
  end
  if arg=="check" then team.apps[id](arg);return end
  local function idle()
    local t=os.startTimer(120)
    while true do
      local ev,k=os.pullEvent()
      if ev=="timer" and k==t then return end
      if ev=="mouse_click" or ev=="key" or ev=="char" then
        os.cancelTimer(t);t=os.startTimer(120)
      end
    end
  end
  local which=parallel.waitForAny(team.apps[id],idle)
  if which==2 and id=="glorper" then redstone.setOutput("top",false) end
end
local function admin()
  if not authorize() then return end
  local choices={
    {"1","Pickup desk",function()staffApp("glorper")end},
    {"2","Stock viewer",function()staffApp("stock")end},
    {"3","Build guide",function()staffApp("site")end},
    {"4","Glorper Core",function()
      if not getStaff().apps.core then return "Update glorp.staff" end
      staffApp("core")
    end},
    {"5","Warehouse",function()if not getStaff().apps.warehouse then return "Update glorp.staff" end;staffApp("warehouse")end},
    {"6","Office dashboard",function()if not getStaff().apps.wall then return "Update glorp.staff" end;staffApp("wall")end},
    {"H","Serve updates",host},
    {"U","Import OS",function()return accept(importFile("os"))end},
    {"S","Source / "..(address()=="" and "modem" or "HTTPS"),function()
      local s=prompt("Update source","cloud, rednet or HTTPS")
      if s~="" then return source(s) end
    end},
    {"T","Updates / "..mode(),function()
      api.write("updates",mode()=="auto" and "paused" or "auto");return "Updates / "..mode()
    end},
    {"B","Boot / "..(api.read("boot") or "default"),function()
      local s=prompt("On startup","menu off hub core glorper")
      if s~="" then return boot(s) end
    end},
    {"P","Change local PIN",function()
      local p=prompt("New PIN","4 to 12 digits",true)
      assert(p:match("^%d+$") and #p>=4 and #p<=12,"Choose 4 to 12 digits")
      assert(prompt("Confirm","Repeat new PIN",true)==p,"PIN mismatch")
      api.write("pin",pinHash(p));return "Local PIN changed"
    end},
    {"R","Roll back OS",function()
      if prompt("Pause and roll back?","Type YES to confirm")=="YES" then api.revert();return "reload" end
    end}
  }
  header("Glorp  /  Admin","OS 2."..api.version.."   Staff "..getStaff().version)
  for i,r in ipairs(choices) do band(i+4," "..r[1].."   "..r[2],ink,i%2==1 and paper or c.lightBlue) end
  band(H,"Q  Lock    Idle 60s",paper,blue)
  local t=os.startTimer(60)
  while true do
    local ev,k,x,y=os.pullEvent()
    if ev=="timer" and k==t or ev=="char" and k:lower()=="q" or ev=="mouse_click" and y==H then return end
    for i,r in ipairs(choices) do
      if ev=="char" and k:upper()==r[1] or ev=="mouse_click" and y==i+4 then
        os.cancelTimer(t);return r[3]()
      end
    end
  end
end
local function enabled(a)return api.read("installed-"..a.id)=="1" end
local function install(a)api.write("installed-"..a.id,"1") end
-- All device preferences live alongside the original Glorp 2 data.
local themes={
  {"Sky",0x182742,0xffffff,0xf0f5fc,0x195bc5,0x435673,0xd8e8ff,0xbc3342,0x087455,0xa55600},
  {"Forest",0x13332c,0xffffff,0xe8f5ee,0x096353,0x395e50,0xc0ebda,0xad394a,0x355ea1,0x99521b},
  {"Night",0xe9f0ff,0x18233a,0x101827,0x93c5ff,0xb8cce4,0x254366,0xffa6ad,0x70e3bc,0xffcc87}
}
local shade=tonumber(api.read("theme")) or 1
if not themes[shade] then shade=1 end
local function applyTheme()
  if not color or not term.setPaletteColor then return end
  local row=themes[shade]
  for i,key in ipairs({ink,paper,canvas,blue,gray,c.lightBlue,c.red,c.green,c.orange}) do
    term.setPaletteColor(key,row[i+1])
  end
end
local function device()
  return os.getComputerLabel() or ((pocket and "Pocket" or turtle and "Turtle" or "PC").." #"..os.getComputerID())
end
local function clock()
  local minute=math.floor(os.time("ingame")*60)%1440
  return ("%02d:%02d"):format(math.floor(minute/60),minute%60)
end
local function timestamp()
  return os.date("!%m/%d %H:%M",math.floor(os.epoch("utc")/1000))
end
local function sourceName()
  local addr=address()
  return addr=="" and "Rednet" or addr==defaultSource and "GitHub" or "HTTPS"
end
local function interval()
  local n=tonumber(api.read("minutes"))
  return (n==5 or n==15 or n==30) and n or (address()=="" and 2 or 5)
end
local function pace()
  return mode()=="paused" and "Paused" or interval().." min"
end
local function history()
  local rows={}
  for line in (api.read("versions") or ""):gmatch("[^\n]+") do
    if #rows<6 then rows[#rows+1]=line end
  end
  return rows
end
local function recordBoot()
  if api.rescue then return end
  local rows=history()
  local id="2."..api.version
  if not rows[1] or rows[1]:match("^(%d+%.%d+) ")~=id then
    table.insert(rows,1,id.."   "..timestamp())
    rows[7]=nil
    api.write("versions",table.concat(rows,"\n"))
    return api.version~=api.rom
  end
end
-- A full disk should never prevent launching a verified image.
local recorded,changedBuild=pcall(recordBoot)
local function checked(s)
  local result=s=="reload" and "Updated" or s
  pcall(api.write,"last-check",timestamp().." UTC\n"..sourceName().." / "..result)
  return s
end
local function checkNow()
  header("Update center","Checking "..sourceName().."...")
  return checked(sync())
end
local function pinned(a)return enabled(a) and api.read("pin-"..a.id)=="1" end
local function togglePin(a)
  local old=pinned(a)
  if not old then install(a) end
  api.write("pin-"..a.id,old and "0" or "1")
  return a.title..(old and " unpinned" or " pinned")
end
local function uninstall(a)
  api.write("pin-"..a.id,"0")
  api.write("installed-"..a.id,"0")
  return a.title.." removed"
end
local function action(map)
  while true do
    local ev,k,x,y=os.pullEvent()
    if ev=="char" then return k:lower() end
    if ev=="mouse_click" and k==1 then
      if y==H then return "q" end
      if map[y] then return map[y] end
    end
  end
end
local function option(map,y,k,s,marked)
  map[y]=k
  at(2,y," "..k:upper().."  "..s,marked and blue or ink,marked and c.lightBlue or paper,W-2)
end
local function back()
  band(H," Q  Back",paper,blue)
end
local function manage()
  local detail,notice=nil,nil
  while true do
    local map={}
    if detail then
      local a=detail
      header("Apps  /  "..a.title,a.note)
      option(map,5,"o",enabled(a) and "Open" or "Get and open",true)
      option(map,7,"p",pinned(a) and "Unpin" or "Pin to front")
      if enabled(a) then option(map,9,"x","Uninstall") else option(map,9,"i","Install") end
      band(12,"Your data stays here",gray)
      band(13,"after uninstalling.",gray)
      if notice then band(H-2,notice,blue) end
      back()
      local k=action(map)
      if k=="q" then detail,notice=nil,nil
      elseif k=="p" then notice=togglePin(a)
      elseif k=="i" and not enabled(a) then install(a);notice="Installed"
      elseif k=="x" and enabled(a) then notice=uninstall(a)
      elseif k=="o" then install(a);a.run() end
    else
      header("App manager","Choose an app")
      for i,a in ipairs(apps) do
        local state=pinned(a) and "Pinned" or enabled(a) and "Installed" or "Get"
        option(map,3+i*2,tostring(i),("%-9s%s"):format(a.title,state),pinned(a))
      end
      band(14,"* Pinned apps show first",gray)
      back()
      local k=action(map)
      if k=="q" then return end
      detail=apps[tonumber(k)]
    end
  end
end
local function systemInfo()
  local page=1
  while true do
    local list=peripheral.getNames()
    table.sort(list)
    local cap=H-12
    local pages=math.max(1,math.ceil(#list/cap))
    page=math.max(1,math.min(page,pages))
    header("System  /  #"..os.getComputerID(),device())
    band(4,"OS 2."..api.version.."  /  Base 2."..api.rom,ink,paper)
    band(5,(pocket and "Pocket" or turtle and "Turtle" or "Computer").."  "..W.."x"..H..(color and " Color" or " Mono"),ink,paper)
    local free,total=fs.getFreeSpace("/"),fs.getCapacity("/")
    if type(free)=="number" and type(total)=="number" and total>0 then
      local used=math.max(0,total-free)
      local n=math.floor((W-2)*math.min(1,used/total)+0.5)
      band(7,math.ceil(used/1024).." / "..math.ceil(total/1024).." KiB used",gray)
      at(2,8,"",ink,paper,W-2)
      if n>0 then at(2,8,"",paper,blue,n) end
    else band(7,"Free / "..tostring(free),gray) end
    band(10,"Peripherals "..#list.."   "..page.."/"..pages,blue)
    for i=1,cap do
      local s=list[(page-1)*cap+i]
      if s then
        local typ=peripheral.getType(s) or "detached"
        band(i+10,s.."  "..typ,ink,paper)
      end
    end
    if #list==0 then band(11,"None attached",gray) end
    band(H-1," [ Prev   ] Next   R",blue,paper)
    back()
    local e,k,x,y=os.pullEvent()
    if e=="mouse_click" then
      e,k="char",y==H and "q" or y==H-1 and (x<10 and "[" or x<20 and "]" or "r") or ""
    end
    if e=="char" then
      if k=="q" then return elseif k=="[" then page=page-1 elseif k=="]" then page=page+1 end
    end
  end
end
local function updates()
  local tab="overview"
  while true do
    local map={}
    if tab=="overview" then
      header("Update center","Running 2."..api.version.."  Base 2."..api.rom)
      band(5,sourceName().."  /  "..pace(),ink,paper)
      local when,result=(api.read("last-check") or ""):match("^([^\n]+)\n(.+)$")
      band(6,result or "No check recorded",blue,paper)
      band(7,when or "Use U to check",gray,paper)
      option(map,9,"u","Check now",true)
      option(map,11,"n","Release notes")
      option(map,13,"h","Device history")
      if api.rescue then band(15,"Recovery session",c.red)
      else band(15,"Signed release",c.green) end
    elseif tab=="history" then
      header("Device history","Build   First run (UTC)")
      for i,r in ipairs(history()) do band(3+i*2,r,i==1 and blue or ink,paper) end
      band(H-2,"Last six activations",gray)
    else
      header("Release notes","Glorp OS 2."..api.version)
      for i,s in ipairs({"Glorper / Operations","5 x 3 wall layout","Large counters","Live pickup rankings","glorp display ID","1  Live overview","2  Stock by page","3  Collection trends","[ ]  Browse pages","Q  Close display","glorp display off"}) do band(4+i,s,ink,paper) end
    end
    back()
    local k=action(map)
    if k=="q" then if tab=="overview" then return end;tab="overview"
    elseif k=="h" then tab="history"
    elseif k=="n" then tab="notes"
    elseif k=="u" then
      local s=checkNow()
      if s=="reload" then return s end
      tab="overview"
    end
  end
end
local function settingsPanel()
  local notice
  while true do
    local map={}
    header("Settings",device())
    option(map,5,"t","Theme / "..(color and themes[shade][1] or "Mono"),true)
    option(map,7,"d","Device name")
    option(map,9,"i","System info")
    option(map,11,"f","Checks / "..pace())
    option(map,13,"v","Update center")
    option(map,15,"m","App manager")
    if notice then band(H-2,notice,blue) end
    back()
    local k=action(map)
    notice=nil
    if k=="q" then return
    elseif k=="t" then
      if color then shade=shade%#themes+1;api.write("theme",tostring(shade));applyTheme()
      else notice="Monochrome display" end
    elseif k=="i" then systemInfo()
    elseif k=="v" then local s=updates();if s then return s end
    elseif k=="m" then manage()
    elseif k=="d" or k=="f" then
      if getStaff() and not authorize() then notice="Locked"
      elseif k=="f" then
        if mode()=="paused" then notice="Paused by staff"
        else
          local value=interval()
          api.write("minutes",tostring(value==5 and 15 or value==15 and 30 or 5))
          notice="Check interval saved"
        end
      else
        local s=prompt("Device name","1-20 chars, blank exits")
        if s~="" then
          if #s>20 or s:find("[%c]") or not s:find("%S") then notice="Invalid name"
          else os.setComputerLabel(s);notice="Device renamed" end
        end
      end
    end
  end
end

local bar=small and {{1,"S Set","s"},{7,"M Apps","m"},{14,"V Log","v"},{20,"U","u"},{23,"Q","q"}}
  or {{2,"S Settings","s"},{14,"M Apps","m"},{22,"V Updates","v"},{33,"U Sync","u"},{42,"Q Shell","q"}}
local function home(only)
  local query,page,selected="",1,1
  local status=api.rescue and "Recovery" or mode()=="paused" and "Paused" or recorded and changedBuild and "Updated to 2."..api.version or sourceName().." / "..pace()
  local delay=1+os.getComputerID()%5
  local timer,pending=os.startTimer(delay),nil
  local tick=os.startTimer(1)
  local nextCheck=os.clock()+delay
  local function schedule()
    nextCheck=os.clock()+interval()*60+os.getComputerID()%17
    os.cancelTimer(timer);timer=os.startTimer(nextCheck-os.clock())
  end
  local function draw()
    clear()
    local t,normal={},{}
    for _,a in ipairs(apps) do
      if (not only or enabled(a)) and (a.title.." "..a.note.." "..a.id):lower():find(query,1,true) then
        local list=pinned(a) and t or normal
        list[#list+1]=a
      end
    end
    for _,a in ipairs(normal) do t[#t+1]=a end
    local pages=math.max(1,math.ceil(#t/4))
    page=math.min(page,pages)
    local visible={}
    for i=1,4 do visible[i]=t[(page-1)*4+i] end
    selected=math.max(1,math.min(#visible,selected))
    band(1,"",ink,paper)
    for i,col in ipairs({blue,c.red,c.orange,blue,c.green}) do at(i+1,1,("Glorp"):sub(i,i),col,paper) end
    at(8,1,(small and "" or "OS ").."2."..api.version,gray,paper,small and 4 or 8)
    if not small then at(17,1,device(),gray,paper,W-34) end
    at(W-14,1,clock(),ink,paper)
    at(W-8,1," A Staff ",blue,c.lightBlue)
    at(2,3,query=="" and " /  Search apps" or " /  "..query,query=="" and gray or ink,paper,W-2)
    at(2,5,only and " I  My apps " or " I  All apps ",paper,blue)
    if pages==1 then at(W-9,5," D Device",blue,canvas) end
    if pages>1 then at(W-10,5,"[ "..page.."/"..pages.." ]",ink,paper) end
    if #visible==0 then
      band(8,only and "No installed matches" or "No matches",gray)
      band(10,"I  Show all apps",blue)
    end
    for i,a in ipairs(visible) do
      local x=small and 2 or 2+(i-1)%2*25
      local y=small and (7+(i-1)*3) or (7+math.floor((i-1)/2)*5)
      local width=small and W-2 or 24
      local b=i==selected and c.lightBlue or paper
      local label=enabled(a) and "Open" or "Get"
      for j=0,(small and 1 or 3) do at(x,y+j,"",ink,b,width) end
      at(x,y," "..a.icon.." ",paper,a.tint)
      at(x+3,y,(i==selected and ">" or " ")..i.." "..a.title..(pinned(a) and "*" or ""),ink,b)
      at(x+width-5,y,label,blue,b)
      at(x+(small and 4 or 2),y+(small and 1 or 2),a.note,gray,b)
    end
    if not small then band(H-2," 1-4 Open    P Pin / unpin    Arrows + Enter",gray) end
    band(H-1," "..status,gray)
    band(H,"",paper,blue)
    for _,v in ipairs(bar) do at(v[1],H,v[2],paper,blue) end
    return visible,pages
  end
  local function run(fn)
    local ok,s=pcall(fn)
    if not ok then
      if tostring(s)=="Terminated" then error(s,0) end
      status=tostring(s):gsub("^.-:%d+: ",""):sub(1,W-2)
    elseif s=="reload" or s=="rehost" then return s
    else status=s or "Ready" end
  end
  while true do
    local visible,pages=draw()
    local e,k,x,y
    repeat
      e,k,x,y=os.pullEvent()
      if e=="timer" and k==tick then
        at(W-14,1,clock(),ink,paper)
        tick=os.startTimer(1)
      end
    until e=="char" or e=="key" or e=="mouse_click" or
      (e=="timer" and (k==timer or k==pending)) or
      (e=="rednet_message" and pending and y==channel..".reply")
    local result
    local refresh=e=="timer" and k==timer or e=="rednet_message" and pending
    if e=="timer" and k==timer then
      schedule()
      if mode()=="auto" and not api.rescue then
        if address()~="" then result=run(function()return checked(sync())end)
        elseif network() then
          rednet.broadcast(api.version,channel..".get");pending=os.startTimer(4);status="Checking hub..."
        else status=checked("Offline / local apps") end
      end
    elseif e=="timer" and k==pending then
      pending=nil;status=checked("Hub offline / local apps")
    elseif e=="rednet_message" and y==channel..".reply" and pending then
      os.cancelTimer(pending)
      pending=nil
      if type(x)=="string" then result=run(function()return checked(accept(x)) end)
      elseif x==api.version then status=checked("Up to date")
      else status=checked("Check hub version") end
    elseif e=="key" then
      local step=small and 1 or 2
      if k==keys.enter then e,k="char",tostring(selected)
      elseif k==keys.left then selected=selected-1
      elseif k==keys.right then selected=selected+1
      elseif k==keys.up then selected=selected-step
      elseif k==keys.down then selected=selected+step end
    elseif e=="mouse_click" then
      e,k="char",""
      if y==1 and x>=W-8 then k="a"
      elseif y==1 then k="d"
      elseif y==3 then k="/"
      elseif y==5 and x<16 then k="i"
      elseif y==5 and pages>1 then k=x<W-6 and "[" or "]"
      elseif y==5 and x>=W-9 then k="d"
      elseif y==H then
        for _,v in ipairs(bar) do if x>=v[1] and x<v[1]+#v[2] then k=v[3] end end
      elseif y>=7 and y<=(small and 17 or 15) and x>=2 and x<W then
        if small and (y-7)%3<2 then k=tostring(math.floor((y-7)/3)+1)
        elseif not small and (y-7)%5<4 and x~=26 then k=tostring(math.floor((y-7)/5)*2+(x>26 and 2 or 1)) end
      elseif #visible==0 and y==10 then k="i" end
    end
    if e=="char" then
      k=k:lower()
      if pending then os.cancelTimer(pending);pending=nil;status="Ready" end
      if k=="q" then os.cancelTimer(timer);os.cancelTimer(tick);return
      elseif k=="[" then page=math.max(1,page-1)
      elseif k=="]" then page=math.min(pages,page+1)
      elseif k=="/" then query=prompt("Search","Blank shows all"):lower();selected,page=1,1
      elseif k=="i" then only=not only and #visible>0;query="";page=1;selected=1
      elseif k=="u" then schedule();result=run(checkNow)
      elseif k=="v" then result=run(updates)
      elseif k=="d" then result=run(systemInfo)
      elseif k=="s" then
        local old=interval()
        result=run(settingsPanel)
        if old~=interval() then schedule();status="Checks / "..pace() end
      elseif k=="m" then result=run(manage);selected=1
      elseif k=="p" and visible[selected] then
        local a=visible[selected]
        result=run(function()return togglePin(a)end);selected=1
      elseif k=="a" then pending=nil;result=run(admin)
      elseif visible[tonumber(k)] then
        selected=tonumber(k)
        local a=visible[selected]
        result=run(function()install(a);a.run()end)
      end
    end
    if result then os.cancelTimer(timer);os.cancelTimer(tick);return result end
    if e=="char" or refresh then os.cancelTimer(tick);tick=os.startTimer(1) end
    -- API calls and other screens may have consumed the launcher's timer.
    if e=="char" then
      os.cancelTimer(timer);timer=os.startTimer(math.max(2,nextCheck-os.clock()))
    end
  end
end
local function dispatch()
  if cmd=="display" then return display(name or api.read("ops-screen")) end
  if cmd=="home" and tonumber(api.read("ops-screen")) then return display(api.read("ops-screen")) end
  if cmd=="run" and name=="menu" then cmd="home" end
  if not cmd or cmd=="catalog" or cmd=="home" or cmd=="installed" then return home(cmd=="installed") end
  if cmd=="list" then for _,a in ipairs(apps) do print(a.id.." / "..a.title) end;return end
  if cmd=="version" then print("Glorp OS 2."..api.version.." / base 2."..api.rom);return end
  if cmd=="enroll" then return enroll() end
  if cmd=="sync" or cmd=="update" then return checked(sync()) end
  if cmd=="settings" then return settingsPanel() or "Settings closed" end
  if cmd=="info" then return systemInfo() or "System info closed" end
  if cmd=="updates" then return updates() or "Update center closed" end
  if cmd=="apps" then return manage() or "App manager closed" end
  if cmd=="admin" then return admin() end
  if cmd=="serve" and api.rehosting then return host() end
  if cmd=="run" and name=="hub" and api.read("boot")=="hub" and getStaff() then return host() end
  if cmd=="install" or cmd=="run" then
    for _,a in ipairs(apps) do
      if a.id==name then
        install(a)
        if cmd=="run" then a.run() end
        return "Installed / "..a.title
      end
    end
    if getStaff() and getStaff().apps[name] and authorize() then
      if cmd=="run" then staffApp(name,extra);if extra=="check" then return end end
      return "Staff tools installed"
    end
    error("App unavailable",0)
  end
  if cmd=="host" or cmd=="source" or cmd=="upload" or cmd=="boot" or cmd=="rollback" then
    assert(authorize(),"Staff access denied")
    if cmd=="host" then return host()
    elseif cmd=="source" then return source(name)
    elseif cmd=="boot" then return boot(name)
    elseif cmd=="rollback" then api.revert();return "reload"
    else return accept(importFile("os")) end
  end
  print("glorp catalog | list")
  print("glorp run NAME | sync")
  print("glorp version | rescue")
end
applyTheme()
local result=dispatch()
if result=="reload" or result=="rehost" then return result end
if cmd~="list" and cmd~="version" and extra~="check" and (result or not cmd or cmd=="home" or cmd=="catalog" or cmd=="admin" or cmd=="installed" or cmd=="host" or cmd=="serve" or cmd=="run") then
  term.setBackgroundColor(c.black);term.setTextColor(c.white);term.clear();term.setCursorPos(1,1)
end
if result then print(result) end

]========]
local argv={...}
local root="/.glorp/v2/"
local function get(path)
  path=root..path
  if not fs.exists(path) or fs.isDir(path) then return nil end
  local f=assert(fs.open(path,"rb"));local s=f.readAll() or "";f.close();return s
end
local function readFile(name)
  if not get(name) and get(name..".old") then fs.move(root..name..".old",root..name) end
  return get(name)
end
local function put(name,data)
  fs.makeDir(root)
  if readFile(name)==data then return end
  local p=root..name
  local function del(q)if fs.exists(q) then assert(not fs.isDir(q),"File collision");fs.delete(q) end end
  del(p..".next")
  local f=assert(fs.open(p..".next","wb"));local ok,e=pcall(f.write,data);f.close()
  assert(ok,e);assert(get(name..".next")==data,"Incomplete write")
  del(p..".old")
  if fs.exists(p) then fs.move(p,p..".old") end
  local won,why=pcall(fs.move,p..".next",p)
  if not won then readFile(name);error(why,0) end
end
local function digest(s)
  local band, bx, rot, shr = bit32.band, bit32.bxor, bit32.rrotate, bit32.rshift
  local M = 4294967296
  local h = {0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,
             0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19}
  local k = {
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2}
  local n = #s * 8
  s = s .. "\128" .. string.rep("\0",(55-#s)%64+4)
        .. string.char(shr(n,24),band(shr(n,16),255),band(shr(n,8),255),band(n,255))
  for p=1,#s,64 do
    local w = {}
    for i=1,16 do
      local j = p+4*(i-1)
      local r,t,u,v = s:byte(j,j+3)
      w[i] = ((r*256+t)*256+u)*256+v
    end
    for i=17,64 do
      local x,y = w[i-15],w[i-2]
      w[i] = (w[i-16]+bx(rot(x,7),rot(x,18),shr(x,3))+w[i-7]+bx(rot(y,17),rot(y,19),shr(y,10)))%M
    end
    local A,B,C,D,E,F,G,H = table.unpack(h)
    for i=1,64 do
      local t = H+bx(rot(E,6),rot(E,11),rot(E,25))+bx(band(E,F),band(bit32.bnot(E),G))+k[i]+w[i]
      local u = bx(rot(A,2),rot(A,13),rot(A,22))+bx(band(A,B),band(A,C),band(B,C))
      A,B,C,D,E,F,G,H = (t+u)%M,A,B,C,(D+t)%M,E,F,G
    end
    for i,v in ipairs({A,B,C,D,E,F,G,H}) do h[i]=(h[i]+v)%M end
  end
  local out = ""
  for i=1,8 do out=out..string.format("%04x%04x",shr(h[i],16),band(h[i],65535)) end
  return out
end

-- RSA-2048 / PKCS#1 v1.5 / SHA-256. 86 little-endian 24-bit limbs.
-- Products and carries remain below the exact integer limit of a Lua double.
local function limbs(s)
  local t={}
  s=string.rep("0",516-#s)..s
  for i=1,86 do local j=517-6*i; t[i]=tonumber(s:sub(j,j+5),16) end
  return t
end
local modulus=limbs("bb983a71147100bc8ecae5e5aca1741136d13a79df4687b3f245ae1032bb447494ec3800f51363f0fb982f94d827184931848052fc135df54996832b565aa4f7b01e73fbffd39633b4eb252e256e050d96b9a7f91e74d0691acc5dc644924b4c08919b34db91b3a302af52e1b7784c2a90cb427404fcc9cef92c504520cd52ebffe0fafcb6e01a582d4d2b887d9c54326611ae9d52877701b85e10000a5f398a5c6e82a2f631e88d7269d373c439ddfcc5e2186a28284b9a936f3f9d916d5e3f7d55bf727a349c63b4829853edf2d51a223b26de52dd6b5247227b87014018d48e36e78328c75f0f3618d369f219d04c94c464cd9be422706c9117b127abd613")
local rr=limbs("9679cf8c1b696737558abeebdafc2c51bfbefe489d9d173af4309a677f71cfb7ea7c6b7d49f7dffcac4ec18e5e870f95a4282fb9dedb28026b44f90a67d8742ec4b13fb083af8da1f06956ae24a3eee3b0b8cc0ba3e816feed8d3a7b83d97c947b3b25d3261c6362712311cb211f007bcb01a3c70ec46c80dbc4f97150652f1d89c38da87568f3d6108bef69a8b60a5dfd50b7d40ad819213b74ac25b4198e63fbb871819e6a5eecda1c75867ed8ecb881ae3a1acf4a85f636008d6c1ab038655c0fd4856b3eeccf0acf0c80850b29ef409e82fe2949ac034f6b08c892d709dbfea4250a54d18ee04d310490e7aa30cecec4631aaf2744239cd84b7626a0dd56")
local one=limbs("1")
local radix,negInv=16777216,2399205
local function ge(x,y)
  for i=86,1,-1 do if x[i]~=y[i] then return x[i]>y[i] end end
  return true
end
local function mont(x,y)
  local t={}
  for i=1,87 do t[i]=0 end
  for i=1,86 do
    local c,xi=0,x[i]
    local m=((t[1]+xi*y[1])%radix*negInv)%radix
    for j=1,86 do
      local v=t[j]+xi*y[j]+m*modulus[j]+c
      t[j-1]=v%radix
      c=math.floor(v/radix)
    end
    t[86]=c
  end
  if ge(t,modulus) then
    local borrow=0
    for i=1,86 do
      local v=t[i]-modulus[i]-borrow
      borrow=v<0 and 1 or 0
      t[i]=v%radix
    end
  end
  return t
end
local function checkSignature(sig,body)
  local x=limbs(sig)
  assert(not ge(x,modulus),"Invalid signature")
  local base=mont(x,rr)
  local power=base
  for i=1,16 do
    power=mont(power,power)
    if i%4==0 then sleep(0) end
  end
  local decoded=mont(mont(power,base),one)
  local want=limbs("0001"..string.rep("ff",202).."00".."3031300d060960864801650304020105000420"..digest(body))
  for i=1,86 do assert(decoded[i]==want[i],"Wrong signing key or damaged release") end
end

local function inspect(blob,kind)
  assert(type(blob)=="string" and #blob<=98000,"Bad package size")
  local sig,label,id,offset=blob:match("^(%x+)\nGLORP2 ([a-z]+) (%d+)\n()")
  assert(label==kind and #sig==512 and #id<=8 and tonumber(id)>0,"Wrong package format")
  checkSignature(sig,blob:sub(514))
  local fn=assert(load(blob:sub(offset),"@glorp-"..kind,"t",_ENV))
  return {version=tonumber(id),data=blob,run=fn}
end
local function safe(kind,slot)
  local blob=readFile(kind..slot)
  if blob then local ok,a=pcall(inspect,blob,kind);if ok then return a end end
end
local function main()
  local original=inspect(seed,"os")
  local function current(kind)
    local idx=readFile(kind..".idx")=="b" and "b" or "a"
    local other=idx=="a" and "b" or "a"
    local a=safe(kind,idx)
    if not a then
      a=safe(kind,other)
      if a then idx=other end
    end
    if kind=="os" and (not a or original.version>a.version) then return original,idx end
    return a,idx
  end
  local osImage=current("os")
  local function stage(blob,kind,confirm)
    assert(kind=="os" or kind=="staff")
    local incoming=inspect(blob,kind)
    if kind=="staff" then assert(confirm and confirm(incoming),"Staff access denied") end
    local old,idx=current(kind)
    local high=tonumber(readFile(kind..".high")) or 0
    if old and old.data==incoming.data then return false end
    local other=idx=="a" and "b" or "a"
    assert(incoming.version>(old and old.version or 0) and incoming.version>=high,"Old or conflicting release")
    if kind=="os" and old.data==seed then put("os"..idx,seed) end
    put(kind..other,blob)
    assert(get(kind..other)==blob,"Storage failure")
    put(kind..".idx",other)
    put(kind..".high",tostring(incoming.version))
    return true
  end
  local function revert()
    local active,idx=current("os")
    local other=idx=="a" and "b" or "a"
    local backup=safe("os",other)
    if not backup or backup.version<original.version then backup=original end
    assert(active.version~=backup.version,"No other release")
    put("updates","paused")
    put("os.idx",other)
    return backup.version
  end
  local api={read=readFile,write=put,digest=digest,stage=stage,staff=function()return current("staff")end,
    revert=revert,rom=original.version}
  if argv[1]=="rescue" then
    api.rescue=true
    osImage=original;argv={"home"}
  end
  while true do
    api.version,api.blob=osImage.version,osImage.data
    local result=osImage.run(api,table.unpack(argv))
    if result~="reload" and result~="rehost" then return end
    api.rehosting=result=="rehost"
    osImage=current("os");argv={api.rehosting and "serve" or "home"}
  end
end
local prior={}
if term.isColor() and term.getPaletteColor and term.setPaletteColor then
  for k,tint in pairs({black=0x182742,white=0xffffff,gray=0x435673,lightGray=0xf0f5fc,
                      blue=0x195bc5,lightBlue=0xd8e8ff,red=0xbc3342,green=0x087455,orange=0xa55600}) do
    prior[colors[k]]={term.getPaletteColor(colors[k])}
    term.setPaletteColor(colors[k],tint)
  end
end
local ok,e=pcall(main)
for k,tint in pairs(prior) do term.setPaletteColor(k,table.unpack(tint)) end
term.setBackgroundColor(colors.black);term.setTextColor(colors.white);term.setCursorBlink(true)
if not ok then term.clear();term.setCursorPos(1,1);printError(tostring(e):sub(1,170)) end

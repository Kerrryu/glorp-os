-- Glorp 2. Stable verifier and local recovery. No raw code from modems or HTTP.
local seed=[========[5ac8944460e908c091fd82ee331b42197b42597e9832c194ef98801784519d850b131a6dcfa6560e39b1103387dde55c7f368c8770649d349051bbb8415001a2d31799d240bc1a9351b50f4ae53f0e932f502ec93254195e9a9438108d8a4b0a62e35d0790ced320d64aa8e967f0f53a1fe7e4a1388d67f25dad2e4824469cc95f764a6122bd47467de04889eb7facf9fe5e7c09844d021d37ff2604756f816fcfac27a4e3fef5f97e009c705736dfce8ed6cb73cc66e2d287909d69c133be62cb47fa0dda6b0ba2059e17feffe2d8c660abb617887ecb59e8f2d63ff6da0b745ad04db367621e77cde23b05e2246d029ec7f40ab5298b02b2cf9f8d33976ac7
GLORP2 os 3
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
local function shop()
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
    "/   Search apps","1-4 Open a tile","I   My apps / All","U   Check updates","A   Staff access","Q   Return to shell",
    "","Tap a tile to install","and open it locally.","Notes and lists stay","on this device."
  }) do band(i+4,s,ink,paper) end
  band(H," Q  Back",paper,blue)
  repeat local e,k,x,y=os.pullEvent() until (e=="char" and k=="q") or (e=="mouse_click" and y==H)
end
local apps={
  {id="shop",title="Glorper",note="Shopping list",icon="G",tint=blue,run=shop},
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
  assert(id=="menu" or id=="off" or id=="hub" or id=="glorper","Choose menu/off/hub/glorper")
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
      local s=prompt("On startup","menu, off, hub, glorper")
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
local function home(only)
  local query,page,selected="",1,1
  local status=api.rescue and "Recovery" or mode()=="paused" and "Paused" or "Ready"
  local delay=1+os.getComputerID()%5
  local timer,pending=os.startTimer(delay),nil
  local nextCheck=os.clock()+delay
  local function schedule()
    nextCheck=os.clock()+(address()=="" and 120 or 300)+os.getComputerID()%17
    os.cancelTimer(timer);timer=os.startTimer(nextCheck-os.clock())
  end
  local function draw()
    clear()
    local t={}
    for _,a in ipairs(apps) do
      if (not only or enabled(a)) and (a.title.." "..a.note.." "..a.id):lower():find(query,1,true) then t[#t+1]=a end
    end
    local pages=math.max(1,math.ceil(#t/4))
    page=math.min(page,pages)
    local visible={}
    for i=1,4 do visible[i]=t[(page-1)*4+i] end
    selected=math.max(1,math.min(#visible,selected))
    band(1,"",ink,paper)
    for i,col in ipairs({blue,c.red,c.orange,blue,c.green}) do at(i+1,1,("Glorp"):sub(i,i),col,paper) end
    at(8,1,"OS 2."..api.version,gray,paper,W-17)
    at(W-9,1," A  Staff ",blue,c.lightBlue)
    at(2,3,query=="" and " /  Search apps" or " /  "..query,query=="" and gray or ink,paper,W-2)
    at(2,5,only and " I  My apps " or " I  All apps ",paper,blue)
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
      at(x+4,y,(i==selected and ">" or " ")..i.." "..a.title,ink,b)
      at(x+width-5,y,label,blue,b)
      at(x+(small and 4 or 2),y+(small and 1 or 2),a.note,gray,b)
    end
    if not small then band(H-2," Select a tile or press 1-4       Enter to open",gray) end
    band(H-1," "..status,gray)
    band(H," U  Update",paper,blue)
    at(W-9,H," Q  Shell ",paper,blue)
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
    local e,k,x,y=os.pullEvent()
    local result
    if e=="timer" and k==timer then
      schedule()
      if mode()=="auto" and not api.rescue then
        if address()~="" then result=run(sync)
        elseif network() then
          rednet.broadcast(api.version,channel..".get");pending=os.startTimer(4);status="Checking hub..."
        else status="Offline / local apps" end
      end
    elseif e=="timer" and k==pending then
      pending=nil;status="Hub offline / local apps"
    elseif e=="rednet_message" and y==channel..".reply" and pending then
      os.cancelTimer(pending)
      pending=nil
      if type(x)=="string" then result=run(function()return accept(x) end)
      elseif x==api.version then status="Up to date"
      else status="Check hub version" end
    elseif e=="key" then
      local step=small and 1 or 2
      if k==keys.enter then e,k="char",tostring(selected)
      elseif k==keys.left then selected=selected-1
      elseif k==keys.right then selected=selected+1
      elseif k==keys.up then selected=selected-step
      elseif k==keys.down then selected=selected+step end
    elseif e=="mouse_click" then
      e,k="char",""
      if y==1 and x>=W-9 then k="a"
      elseif y==3 then k="/"
      elseif y==5 and x<16 then k="i"
      elseif y==5 and pages>1 then k=x<W-6 and "[" or "]"
      elseif y==H then k=x>=W-9 and "q" or "u"
      elseif y>=7 and y<=(small and 17 or 15) and x>=2 and x<W then
        if small and (y-7)%3<2 then k=tostring(math.floor((y-7)/3)+1)
        elseif not small and (y-7)%5<4 and x~=26 then k=tostring(math.floor((y-7)/5)*2+(x>26 and 2 or 1)) end
      elseif #visible==0 and y==10 then k="i" end
    end
    if e=="char" then
      k=k:lower()
      if pending then os.cancelTimer(pending);pending=nil;status="Ready" end
      if k=="q" then return
      elseif k=="[" then page=math.max(1,page-1)
      elseif k=="]" then page=math.min(pages,page+1)
      elseif k=="/" then query=prompt("Search","Blank shows all"):lower();selected,page=1,1
      elseif k=="i" then only=not only and #visible>0;query="";page=1;selected=1
      elseif k=="u" then schedule();result=run(sync)
      elseif k=="a" then pending=nil;result=run(admin)
      elseif visible[tonumber(k)] then
        selected=tonumber(k)
        local a=visible[selected]
        result=run(function()install(a);a.run()end)
      end
    end
    if result then return result end
    -- API calls and other screens may have consumed the launcher's timer.
    if e=="char" then
      os.cancelTimer(timer);timer=os.startTimer(math.max(2,nextCheck-os.clock()))
    end
  end
end
local function dispatch()
  if cmd=="run" and name=="menu" then cmd="home" end
  if not cmd or cmd=="catalog" or cmd=="home" or cmd=="installed" then return home(cmd=="installed") end
  if cmd=="list" then for _,a in ipairs(apps) do print(a.id.." / "..a.title) end;return end
  if cmd=="version" then print("Glorp OS 2."..api.version.." / base 2."..api.rom);return end
  if cmd=="enroll" then return enroll() end
  if cmd=="sync" or cmd=="update" then return sync() end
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

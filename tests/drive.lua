-- Plays the part of Cyber Engine Tweaks: runs the mod's real init.lua and asks it for things.
local M=arg[1]
local ffi=require'ffi'; ffi.cdef'int usleep(unsigned); typedef struct{long s,n;}ts; int clock_gettime(int,ts*);'
local function wall() local t=ffi.new'ts'; ffi.C.clock_gettime(1,t); return tonumber(t.s)+tonumber(t.n)/1e9 end
local obs,ev={},{}
local state,active,paused,known,pregame,hasplayer='0 0 0 0',false,false,true,false,true
local player={NsrIsKnown=function() return known end,NsrRestore=function(_,a,p) known=true;active=a;paused=p;print('  restored',a,p) end,NsrUpdate=function() return active and state or '0 0 0 0' end,NsrIsActive=function() return active end,NsrIsPaused=function() return paused end,NsrSongBegin=function(_,u,t,a,al,l,c) song={u,t,a,al,l,c,cols=0,next={}} end,NsrSongColor=function(_,r,g,b) assert(type(r)=='number' and b);song.cols=song.cols+1 end,NsrSongNext=function(_,t) table.insert(song.next,t) end,NsrSongEnd=function(_,g,d,p) assert(#g==1024); print('  song -> '..song[5]..' | '..song[6]..' | '..song.cols..' colors | next '..#song.next..' | '..d..'s at '..p..'s') end}
local osx=setmetatable({clock=wall},{__index=os})
local env=setmetatable({json=dofile'json.lua',os=osx,registerForEvent=function(n,f) ev[n]=f end,Observe=function(c,m,f) obs[c..'.'..m]=f end,
 Game={GetPlayer=function() return hasplayer and player or nil end,GetSystemRequestsHandler=function() return {IsPreGame=function() return pregame end} end},
 io={open=function(p,m) return io.open(M..'/'..p,m) end}},{__index=_G})
local f=assert(loadfile(M..'/init.lua')); setfenv(f,env); f(); ev.onInit()
local function run(s) local e=wall()+s; while wall()<e do ev.onUpdate(0.016); ffi.C.usleep(16000) end end
local P={}; function P:NsrAssign(s) self.a=s end function P:NsrAck() end function P:NsrListBegin() end function P:NsrListRow(k,i,t,s,e,p) assert(type(k)=='number' and type(p)=='number' and e); self.n=(self.n or 0)+1; self.last=k..' '..t..' / '..s..' / '..e..' / '..p end
function P:NsrListEnd(s,e) if s==self.a then self.done=(self.n or 0)..' rows '..e end end function P:NsrNow(s,e) if s==self.a then self.done='ok '..e end end
local function ask(c,a,b) P.done=nil;P.n=nil; local t=wall(); obs['VehicleRadioPopupGameController.NsrRequest'](P,c,a or '',b or ''); while not P.done and wall()-t<30 do run(0.1); obs['VehicleRadioPopupGameController.NsrPoll'](P) end print(string.format('%s -> %s  %.1fs   last row: %s',c,tostring(P.done),wall()-t,P.last or '')) end

run(.5); ask'playlists'; ask('search','neon'); active=true; state='1 1 800 800'; ask('play','search','spotify:track:S3'); run(1.5)
ask('tracks','liked','0'); ask('play','liked','spotify:track:L95'); run(1.5)
print'next, then previous:'; obs['PlayerPuppet.NsrCommand'](player,'next'); run(2); obs['PlayerPuppet.NsrCommand'](player,'previous'); run(2)
print'menu opened and closed:'; state='1 0 800 800'; run(1.2); state='1 1 800 800'; run(2)
print'whole collection refused:'; os.execute("curl -s -o /dev/null --data-urlencode 'j={\"ctx\":false}' http://127.0.0.1:9911/ctl"); ask('play','liked','spotify:track:L20'); run(1.5); ask('playall','pl2'); run(2.5)

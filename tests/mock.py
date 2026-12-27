import json,re,base64,hashlib,urllib.parse as U
from http.server import *
S=dict(cur=None,ctx=True,pre='t',mode='ok',access='A1',calls=[],challenge=None,playing=False,device=True)
def tr(i,p='t'): return dict(duration_ms=200000+i*1000,album=dict(name='Álbum',images=[dict(url='http://127.0.0.1:9911/cover.jpg',width=64)]),uri=f'spotify:track:{p}{i}',name=f'Canção "{p}" {i} — <ação>',artists=[dict(name='Artista Á'),dict(name='B')],type='track')
class H(BaseHTTPRequestHandler):
    def log_message(s,*a):pass
    def out(s,c,o=None,h={}):
        s.send_response(c)
        for k,v in h.items(): s.send_header(k,v)
        d=b'' if o is None else json.dumps(o).encode(); s.send_header('Content-Length',str(len(d))); s.end_headers(); s.wfile.write(d)
    def do_POST(s):
        if s.path.startswith('/me/'): return s.go()
        f=dict(U.parse_qsl(s.rfile.read(int(s.headers['Content-Length'])).decode()))
        if s.path=='/ctl': S.update(json.loads(f['j'])); return s.out(200,{})
        S['calls'].append(['token',f['grant_type'],f.get('client_id')])
        if f['grant_type']=='authorization_code':
            ok=base64.urlsafe_b64encode(hashlib.sha256(f['code_verifier'].encode()).digest()).rstrip(b'=').decode()==S['challenge']
            if not ok: return s.out(400,dict(error='invalid_grant'))
        s.out(200,dict(access_token=S['access'],refresh_token='R1',expires_in=3600))
    def go(s):
        u=U.urlparse(s.path); q=dict(U.parse_qsl(u.query)); n=int(s.headers.get('Content-Length') or 0); b=json.loads(s.rfile.read(n)) if n else None
        if u.path=='/calls': return s.out(200,S['calls'])
        S['calls'].append([s.command,s.path,b])
        if u.path=='/cover.jpg':
            d=open('cover.jpg','rb').read(); s.send_response(200); s.send_header('Content-Length',str(len(d))); s.end_headers(); s.wfile.write(d); return
        if s.headers.get('Authorization')!='Bearer '+S['access']: return s.out(401,dict(error=dict(message='expired')))
        if S['mode']=='429': return s.out(429,None,{'Retry-After':'7'})
        p=u.path; o=int(q.get('offset',0)); l=int(q.get('limit',50))
        pg=lambda items,t:dict(items=items,next='x' if o+l<t else None)
        if p=='/me': return s.out(200,dict(id='daniel'))
        if p=='/search':
            k=q['type'].split(','); z={}
            if 'track' in k: z['tracks']=dict(items=[tr(i,'S') for i in range(o,min(o+l,15))])
            if 'playlist' in k: z['playlists']=dict(items=[None,dict(id='pl1',name='Achada',owner=dict(display_name=None))])
            return s.out(200,z)
        if p=='/me/player/queue': return s.out(200,dict(currently_playing=None,queue=[tr(i,'Q') for i in range(5)]))
        if p=='/me/playlists':
            return s.out(200,pg([None if i==3 else dict(id=f'pl{i}',name='' if i==4 else f'Lista {i} çã') for i in range(o,min(o+l,60))],60))
        if p=='/me/tracks': return s.out(200,pg([dict(track=tr(i,'L')) for i in range(o,min(o+l,230))],230))
        if p=='/playlists/pl1/items': return s.out(200,pg([dict(is_local=i==5,item=None if i==6 else tr(i)) for i in range(o,min(o+l,120))],120))
        if p=='/playlists/pl2/items': return s.out(403,dict(error=dict(message='Forbidden')))
        if p=='/playlists/pl5/items': return s.out(200,dict(name='meta only'))
        if p=='/me/player/devices': return s.out(200,dict(devices=[dict(id='phone',name='Phone',type='Smartphone',is_active=True,is_restricted=False)]+([dict(id='pc'+S.get('ver',''),name='SOMEPC',type='Computer',is_active=False,is_restricted=False)] if S['device'] else [])))
        if p in('/me/player/next','/me/player/previous'): S['playing']=True; S['cur']=(S['cur'] or 0)+(1 if 'next' in p else -1); return s.out(204)
        if p=='/me/player/play':
            if q['device_id']!='pc'+S.get('ver','') or not S['device']: return s.out(404,dict(error=dict(message='Device not found')))
            if b and 'collection' in str(b.get('context_uri')) and not S['ctx']: return s.out(400,dict(error=dict(message='bad context')))
            if b: x=(b.get('offset') or {}).get('uri') or (b.get('uris') or ['spotify:track:t0'])[0]; S['pre']=x.split(':')[2][0]; S['cur']=int(x.split(':')[2][1:])
            S['playing']=True; return s.out(204)
        if p=='/me/player/pause': S['playing']=False; return s.out(204)
        if p=='/me/player': return s.out(200,dict(is_playing=S['playing'],progress_ms=5000,item=tr(S['cur'],S['pre']),device=dict(name='SOMEPC',type=S.get('dt','Computer'),volume_percent=0))) if S['cur'] is not None else s.out(204)
        s.out(404,dict(error=dict(message='nope')))
    do_GET=do_PUT=go
ThreadingHTTPServer(('127.0.0.1',9911),H).serve_forever()

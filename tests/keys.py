# The key rules of Panel.reds, replayed with the misbehaving input that was seen in the game.
class P:
    def __init__(s): s.typing=False;s.q='';s.held=[];s.last=None;s.at=-9;s.frm=0;s.typed=-9;s.out=[]
    def key(s,k,a,t):
        if a=='R':
            if k in s.held: s.held.remove(k)
            return
        if k==s.last and (t-s.at<.05 or k in s.held and t-s.at<1): return
        if k not in s.held: s.held.append(k)
        s.last=k;s.at=t
        if not s.typing:
            if k=='TAB': s.typing=True;s.typed=t;s.frm=t+.12;s.q=''
            elif k in 'QEX': s.out.append('transport '+k)
            return
        s.typed=t
        if k=='ENTER': s.typing=False; s.out.append('search '+s.q)
        elif k=='ESC': s.typing=False
        elif k=='BKSP': s.q=s.q[:-1]
        elif len(k)==1 and t>=s.frm: s.q+=k
    def cancel(s,t): s.out.append('swallowed' if s.typing or t-s.typed<.25 else 'BACK')
def run(dups,order):
    p=P();t=1.0
    for k in ['TAB','C','O','C','C','A','BKSP','A','ENTER']:
        acts=[lambda:[p.key(k,'P',t+i*.004) for i in range(dups)], lambda:(p.cancel(t) if k in('C','ESC') else None)]
        for f in (acts if order else acts[::-1]): f()
        for i in range(dups): p.key(k,'R',t+.08)
        t+=.2
    return p.out
for d in(1,2,3):
    for o in(0,1):
        r=run(d,o); assert r==['swallowed']*3+['search COCCA'],r
print('typing COCCA with single, double and triple key reports: ok')

import json,sys,collections
data=[json.loads(l) for l in open(sys.argv[1])]
out=[json.loads(l) for l in open(sys.argv[2])]
def old(o): return o['c']=='scam' or (o['c']=='suspicious' and o['s']>=60)
by=collections.defaultdict(lambda:[0,0,0,0,0,0])
for d,o in zip(data,out):
    b=by[d['src']]
    if d['label']=='legit': b[0]+=1; b[1]+=old(o); b[2]+=o['a']
    else: b[3]+=1; b[4]+=old(o); b[5]+=o['a']
print(f"{'set':14} {'legit':>6} {'oldFP':>6} {'newFP':>6} | {'scam':>5} {'oldCaught':>9} {'newCaught':>9}")
for k,(l,of,nf,s,oc,nc) in by.items(): print(f"{k:14} {l:6} {of:6} {nf:6} | {s:5} {oc:9} {nc:9}")
for d,o in zip(data,out):
    if (d['label']=='legit' and o['a']) or (d['label']=='scam' and not o['a'] and d['src']=='sender_sw'): print(d['label'],o['c'],o['s'],d.get('sender'),repr(d['text'][:110]))

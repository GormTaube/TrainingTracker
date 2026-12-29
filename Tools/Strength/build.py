import csv, json, sys, collections
path=sys.argv[1]
AGES=[(0,24,'U24'),(24,35,'24-34'),(35,40,'35-39'),(40,50,'40-49'),(50,60,'50-59'),(60,200,'60+')]
BW={'M':[66,74,83,93,105,120],'F':[52,57,63,69,76,84]}
def bwb(sex,bw):
    for c in BW[sex]:
        if bw<=c: return str(c)
    return str(BW[sex][-1])+'+'
def ageb(a):
    for lo,hi,n in AGES:
        if lo<=a<hi: return n
best=collections.defaultdict(dict)  # key (sex,age,bw,lift) -> name -> kg
with open(path,newline='',encoding='utf-8') as f:
    for r in csv.DictReader(f):
        if r['Equipment']!='Raw' or r['Sex'] not in BW: continue
        try: bw=float(r['BodyweightKg'])
        except: continue
        age=None
        try: age=float(r['Age'])
        except: pass
        sex=r['Sex']; b=bwb(sex,bw); a=ageb(age) if age is not None else None
        for lift,col in (('squat','Best3SquatKg'),('bench','Best3BenchKg'),('deadlift','Best3DeadliftKg')):
            v=r[col]
            if not v: continue
            kg=float(v)
            if kg<=0: continue
            keys=[(sex,'all',b,lift),(sex,'all','all',lift)]
            if a: keys+= [(sex,a,b,lift),(sex,a,'all',lift)]
            for k in keys:
                d=best[k]; n=r['Name']
                if kg>d.get(n,0): d[n]=kg
out={}
for k,d in best.items():
    vals=sorted(d.values())
    if len(vals)<30: continue
    ps=[round(vals[min(len(vals)-1,int(len(vals)*p/100))],1) for p in range(5,100,5)]
    out['|'.join(k)]={'n':len(vals),'p':ps}
json.dump({'source':'OpenIPF (OpenPowerlifting), raw, tested; public domain','date':path.split('/')[-1][8:18],'ages':[a[2] for a in AGES],'bw':BW,'tables':out},open(sys.argv[2],'w'),separators=(',',':'))
print(len(out))

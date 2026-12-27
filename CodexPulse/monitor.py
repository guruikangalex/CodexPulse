"""Local, read-only Codex usage reader. Only numeric metadata leaves the parser."""
import bisect
import collections
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import shutil
import sqlite3
from statistics import median
import subprocess
import sys
import time
import zlib

DAY = 86400
HOME = Path.home()
DB = HOME / '.cc-switch/cc-switch.db'
ZSTD = shutil.which('zstd') or '/opt/homebrew/bin/zstd'
Row = collections.namedtuple('Row', 'ts model sid turn effort step inp hit out reason speed wait')
def digest(s):
    return hashlib.blake2s(str(s).encode(), digest_size=12).hexdigest()

def scan(stream, state, acc, quota):
    for line in stream:
        if not line.endswith(b'\n'):
            break
        state['offset'] += len(line)
        head = line[:160]
        if not any(k in head for k in (b'"turn_context"',b'"token_usage_record"',b'"token_count"')):
            continue
        try:
            d = json.loads(line)
            p = d['payload']
            t = dt.datetime.fromisoformat(d['timestamp'].replace('Z','+00:00')).timestamp()
            if d['type'] == 'turn_context':
                state['effort'] = p.get('effort') or '?'
                state['ctx'] = digest(p.get('turn_id'))
                state['model'] = p.get('model')
            elif d['type'] == 'token_usage_record':
                u = p['usage']
                turn = digest(p.get('turn_id'))
                state['step'] = state.get('step',0)+1 if turn==state.get('turn') else 1
                state['turn'] = turn
                same = state.get('ctx')==turn
                model = p.get('model') or (state.get('model') if same else None)
                if not model or not model.startswith('gpt-') or not p.get('thread_id'):
                    continue
                sid = digest(p['thread_id'])
                # Forks may contain a copy of their parent history.
                if sid != state['sid']:
                    continue
                acc.append([t,model,sid,turn,state['effort'] if same else '?',state['step'],
                            u['input_tokens'],u.get('cached_input_tokens',0),u['output_tokens'],
                            u.get('reasoning_output_tokens')])
            elif p.get('type') == 'token_count':
                lim = p.get('rate_limits') or {}
                if lim.get('limit_id') != 'codex':
                    continue
                for name in ('primary','secondary'):
                    v = lim.get(name) or {}
                    if v.get('window_minutes')==10080 and v.get('used_percent') is not None:
                        quota.append([t,100-v['used_percent'],v.get('resets_at') or 0,lim.get('plan_type') or ''])
        except (ValueError,KeyError,TypeError,AttributeError):
            state['errors'] = state.get('errors',0)+1

def index(cache, now):
    cache.mkdir(exist_ok=True,parents=True,mode=0o700)
    db = sqlite3.connect(cache/'index-v3.sqlite',timeout=30)
    db.execute('create table if not exists files (id text primary key, stamp integer, data blob)')
    rows, quota = [], []
    issues = 0
    files = {}
    for folder in ('sessions','archived_sessions'):
        for path in (HOME/'.codex'/folder).rglob('rollout-*.jsonl*'):
            if path.suffix not in ('.jsonl','.zst'): continue
            token = path.name.split('.jsonl')[0][-36:]
            if token not in files or path.suffix=='.jsonl': files[token]=path
    for token,path in files.items():
        try:
            stat = path.stat()
            if stat.st_mtime < now - 32*DAY: continue
            key = digest(path)
            record = db.execute('select stamp,data from files where id=?',(key,)).fetchone()
            if record:
                stamp, blob = record
                state,a,q = json.loads(zlib.decompress(blob))
            else: stamp = None
            if stamp!=stat.st_mtime_ns:
                packed = path.suffix=='.zst'
                if (not record or packed or state['inode']!=stat.st_ino or stat.st_size<=state['offset']):
                    state,a,q = dict(offset=0,inode=stat.st_ino,sid=digest(token)),[],[]
                if packed:
                    with subprocess.Popen([ZSTD,'-dc',str(path)],stdout=subprocess.PIPE,
                                          stderr=subprocess.DEVNULL) as proc:
                        scan(proc.stdout,state,a,q)
                        if proc.wait(): raise OSError()
                else:
                    with path.open('rb') as stream:
                        stream.seek(state['offset'])
                        scan(stream,state,a,q)
                db.execute('insert or replace into files values(?,?,?)',
                           (key,stat.st_mtime_ns,zlib.compress(json.dumps([state,a,q]).encode(),1)))
            rows.extend(a)
            quota.extend(q)
            issues += int(bool(state.get('errors')))
        except (OSError,zlib.error):
            issues += 1
    db.commit()
    db.close()
    return rows,quota,issues

def timing(now):
    stats = collections.defaultdict(collections.deque)
    with sqlite3.connect(DB.as_uri()+'?mode=ro',uri=True,timeout=2) as db:
        db.execute('pragma query_only=on')
        for sid,model,i,c,o,ms,first in db.execute("""
            select session_id,model,input_tokens,cache_read_tokens,output_tokens,latency_ms,first_token_ms
            from proxy_request_logs where app_type='codex' and data_source='codex_session'
            and created_at>=? and status_code between 200 and 299 order by created_at,rowid""",(now-12*DAY,)):
            speed = wait = None
            if first and ms and 0 < first < ms and o>0:
                speed = o*1000/(ms-first)
                wait = first/1000
            stats[digest(sid),model,i,c,o].append((speed,wait))
    return stats

def join(raw, times, now):
    data=[]
    for r in sorted(raw,key=lambda a:a[0]):
        t,m,s,_,_,_,i,c,o,_=r
        if not (now-11*DAY<=t<=now and i>=c>=0 and o>0): continue
        queue=times.get((s,m,i,c,o))
        data.append(Row(*r,*(queue.popleft() if queue else (None,None))))
    return data

def bucket(r):
    return (r.model, r.effort, bisect.bisect_right([64000,128000,256000,512000],r.inp),
            bisect.bisect_left([10,100],r.step))

def stat(rows,k):
    if not rows:return None
    if k=='cache':
        n=sum(r.inp for r in rows)
        return 100*sum(r.hit for r in rows)/n if n else None
    if k=='share':
        valid=[r for r in rows if r.reason is not None]
        return 100*sum(r.reason for r in valid)/sum(r.out for r in valid) if valid else None
    vals=[getattr(r,k) for r in rows if getattr(r,k) is not None]
    return median(vals) if vals else None

def compare(data,start,model):
    recent=[r for r in data if r.ts>=start and r.model==model]
    turns={r.turn for r in recent}
    old=[r for r in data if start-7*DAY<=r.ts<start and r.model==model and r.turn not in turns]
    hist,cur=collections.defaultdict(list),collections.defaultdict(list)
    for group,rows in [(hist,old),(cur,recent)]:
        for r in rows:
            if r.effort!='?':group[bucket(r)].append(r)
    pairs=[(v,hist[k]) for k,v in cur.items() if len(v)>=5 and len(hist[k])>=20
           and len({r.sid for r in hist[k]})>=2]
    matched=[r for a,b in pairs for r in a]
    history=[r for a,b in pairs for r in b]
    results={}
    for key in ('speed','wait','cache','reason','share'):
        items=[]
        for a,b in pairs:
            def valid(r):
                return (r.speed is not None if key in ('speed','wait') else
                        r.reason is not None if key in ('reason','share') else r.inp>0)
            x=[r for r in a if valid(r)]
            y=[r for r in b if valid(r)]
            if len(x)>=5 and len(y)>=20 and len({r.sid for r in y})>=2:
                items.append((len(x),stat(x,key),stat(y,key),len(y)))
        n=sum(i[0] for i in items)
        results[key]=dict(raw=stat(recent,key),n=n,baseN=sum(i[3] for i in items),
                          current=sum(i[0]*i[1] for i in items)/n if n else None,
                          baseline=sum(i[0]*i[2] for i in items)/n if n else None)
    counts=collections.Counter(r.sid for r in recent)
    days=len({dt.date.fromtimestamp(r.ts) for r in history})
    return dict(start=start,model=model,count=len(recent),speedN=sum(r.speed is not None for r in recent),
                threads=len(counts),top=max(counts.values(),default=0),matched=len(matched),
                days=days,histCount=len(history),histThreads=len({r.sid for r in history}),
                longCount=sum(r.inp>=256000 for r in recent),metrics=results,
                otherModels=sum(r.ts>=start and r.model!=model for r in data),
                unpairedLong=sum(r.inp>=256000 for r in recent)-sum(r.inp>=256000 for r in matched),
                latest=recent[-1].ts if recent else 0,total=sum(r.inp+r.out for r in recent))

def quota_points(samples,now):
    points=[]
    last=None
    plan=''
    for t,val,reset,name in sorted(samples):
        if not (now-30*DAY<=t<=now and 0<=val<=100):continue
        if name:plan=name
        new=last is None or abs(reset-last[2])>120 or val>last[1]+5
        if new or val!=last[1] or t-last[0]>1800:
            if last and points[-1][:2]!=last[:2]:points.append(last)
            points.append([t,val,reset,int(new)])
        last=[t,val,reset,0]
    if last and points[-1][:2]!=last[:2]:points.append(last)
    return points,plan

def series(rows,model,now):
    buckets=collections.defaultdict(list)
    for r in rows:
        if r.model==model and r.ts>=now-7*DAY:
            buckets[int(r.ts//900)].append(r)
    return [[v[-1].ts,stat(v,'speed'),stat(v,'cache'),stat(v,'share'),len(v)]
            for v in buckets.values()]

def build(cache):
    now=time.time()
    raw,q,issues=index(cache,now)
    warning=[]
    if issues:warning.append(f'{issues} 个日志文件未完整读取')
    try:times=timing(now)
    except sqlite3.Error:
        times={}
        warning.append('CC Switch 计时不可用')
    rows=join(raw,times,now)
    points,plan=quota_points(q,now)
    today=dt.datetime.fromtimestamp(now).replace(hour=0,minute=0,second=0,microsecond=0).timestamp()
    # Default to the latest active model. Never pool different models.
    model=rows[-1].model if rows else '—'
    periods=[compare(rows,s,model) for s in (today,now-DAY,now-3*DAY)]
    if not rows:warning.append('未发现最近的 Codex 用量记录')
    return dict(now=now,plan=plan,points=points,series=series(rows,model,now),periods=periods,warning=' · '.join(warning))

if __name__=='__main__':
    os.umask(0o077)
    print(json.dumps(build(Path(sys.argv[1]) if len(sys.argv)>1 else Path('.pulse')),allow_nan=False))

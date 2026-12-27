import io, json, unittest
from monitor import DAY,Row,scan,digest,quota_points,join,compare,stat,series

def row(i,s='a',**kw):
    return Row(1000+i,'gpt-one',s,s+'-turn','high',2,1000,800,200,50,45,2)._replace(**kw)

class Checks(unittest.TestCase):
    def test_cache_and_speed(self):
        a=[row(0),row(1,inp=9000,hit=9000,speed=None)]
        self.assertEqual(stat(a,'cache'),98)
        self.assertEqual(stat(a,'speed'),45)
        self.assertIsNone(stat([], 'share'))
        self.assertEqual(len(series(a,'gpt-one',1010)),1)
        self.assertIsNone(join([list(a[0][:10])],{},1200)[0].speed)
    def test_quota_split(self):
        q=[[10,2,999,'prolite'],[20,1,1000,''],[25,100,4000,''],[26,99,4001,'']]
        pts,plan=quota_points(q,50)
        self.assertEqual(plan,'prolite')
        self.assertEqual([v[3] for v in pts],[1,0,1,0])
        self.assertFalse(quota_points(q,40*DAY)[0])
    def test_exclude_same_turn_and_other_effort(self):
        a=[row(i,'b' if i%2 else 'a') for i in range(20)]
        a+=[row(i,'c',reason=10) for i in range(20,30)]
        a+=[row(i,'d',inp=600000) for i in range(30,42)]
        a+=[row(0,'c',reason=200),row(0,'q',effort='low',reason=200)]
        b=compare(a,1020,'gpt-one')
        self.assertEqual((b['matched'],b['histCount'],b['unpairedLong']),(10,20,12))
        self.assertEqual(b['metrics']['share']['baseline'],25)
        self.assertEqual(b['metrics']['reason']['current'],10)
        self.assertEqual(compare(a[1:],1020,'gpt-one')['matched'],0)
    def test_stream(self):
        st={'offset':0,'sid':digest('thread')}
        a,q=[],[]
        def record(t,p):
            return (json.dumps(dict(timestamp='2026-12-20T03:20:00.000Z',type=t,payload=p))+'\n').encode()
        ctx=record('turn_context',dict(turn_id='t',effort='max',model='gpt-test',instructions='private'))
        item=record('token_usage_record',dict(thread_id='thread',turn_id='t',usage={'input_tokens':8,'output_tokens':4}))
        lim=record('event_msg',dict(type='token_count',rate_limits={'limit_id':'codex','secondary':{'window_minutes':10080,'used_percent':8}}))
        scan(io.BytesIO(ctx+item+lim+item[:5]),st,a,q)
        self.assertEqual(st['offset'],len(ctx+item+lim))
        scan(io.BytesIO(item),st,a,q)
        self.assertEqual(a[1][4:6],['max',2])
        self.assertEqual(q[0][1],92)
        self.assertNotIn('private',str((a,q,st)))
if __name__=='__main__':unittest.main()

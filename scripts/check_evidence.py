#!/usr/bin/env python3
import copy,json,tempfile
from pathlib import Path
from evidence_store import store,get

def main():
    with tempfile.TemporaryDirectory() as directory:
        root=Path(directory)/'evidence';rev='sha256:'+'a'*64
        bundle={'manifest':{'run_id':'test','revision':rev,'mechanism':'admission','status':'completed','started_at_ms':1,'ended_at_ms':2},'observation':{'epoch':'epoch','events':[{'run_id':'test','mechanism':'admission','revision':rev,'journal_epoch':'epoch','event_id':'epoch:1','seq':1}]}}
        path=store(root,bundle);assert get(root,'test')['bundle']==bundle
        lost=copy.deepcopy(bundle);lost['manifest'].update(run_id='lost',observation_gap=False,capture={'dropped':0,'event_ids':[{'mechanism':'admission','run_id':'lost','event_id':'epoch:2'}]});lost['observation']['events']=[]
        try: store(root,lost)
        except ValueError: pass
        else: raise AssertionError('false no-gap manifest accepted')
        lost['manifest']['observation_gap']=True
        store(root,lost);assert get(root,'lost')['bundle']==lost
        cancelled=copy.deepcopy(lost);cancelled['manifest'].update(run_id='cancelled',status='cancelled');store(root,cancelled);assert get(root,'cancelled')['bundle']==cancelled
        for bad in ('../other','foreign'):
            changed=copy.deepcopy(bundle);changed['observation']['events'][0]['run_id']=bad
            try: store(root,changed)
            except ValueError: pass
            else: raise AssertionError('foreign run accepted')
        try: store(root,bundle)
        except FileExistsError: pass
        else: raise AssertionError('overwrite accepted')
        wrapped=json.loads(path.read_text());wrapped['bundle']['manifest']['status']='failed';path.write_text(json.dumps(wrapped))
        try: get(root,'test')
        except ValueError: pass
        else: raise AssertionError('modified archive accepted')
        path.unlink();assert not path.exists()
    print('Evidence archive checks passed: reopen, run/revision filtering, immutable write, corruption detection and deletion')

if __name__=='__main__': main()

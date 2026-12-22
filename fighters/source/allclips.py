"""solves clips in parallel and prints the numbers. usage: allclips.py who clips|all [jobs]"""
import sys, importlib, multiprocessing as mp, os
def job(a):
    os.environ['NUMBA_NUM_THREADS'] = '1'; who, n = a; import rv, io, contextlib; an = importlib.import_module(who + '_anim'); f = io.StringIO()
    try:
        with contextlib.redirect_stdout(f): rv.report(n, an.bake(n))
    except Exception as e: import traceback; f.write(n + ' FAILED ' + traceback.format_exc()[-700:])
    return f.getvalue().rstrip()
if __name__ == '__main__':
    who, cl = sys.argv[1:3]; an = importlib.import_module(who + '_anim'); L = list(an.CLIPS) if cl == 'all' else cl.split(',')
    getattr(importlib.import_module(who + '_anim'), 'POSES', None) and importlib.import_module(who + '_anim').POSES.load()
    with mp.get_context('fork').Pool(int(sys.argv[3]) if len(sys.argv) > 3 else 4) as p:
        for x in p.imap(job, [(who, n) for n in L]): print(x, flush=True)

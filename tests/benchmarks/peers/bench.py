"""Run from comparison/octalink with Foadsf/octalink 17bf15a under source."""
from pathlib import Path
import os, sys, subprocess, time, statistics
import numpy as np
os.environ['MPLCONFIGDIR']=str(Path('mpl').resolve())
sys.path.insert(0,str(Path('source').resolve()))
from octalink_gui import BLOCK_SPECS
from simulation_service import simulate_document
from octave_backend import export_octave_script,discover_octave

def model(osc):
    params=[("Integrator",dict(initial_condition="1")),("Gain",dict(gain="-1")),("Integrator",dict(initial_condition="0"))] if osc else [("Constant",dict(value="1")),("Sum",dict(signs="+-")),("Integrator",dict(initial_condition="0"))]
    params.append(("Scope",dict(title="x")))
    blocks=[dict(id=i,type=k,name=f"{k}{i}",params=p,x=i*150.0,y=100.,flipped=False) for i,(k,p) in enumerate(params,1)]
    edges=[(1,2,0),(2,3,0)]+([(3,1,0),(1,4,0)] if osc else [(3,2,1),(3,4,0)])
    wires=[dict(from_block=a,from_port=0,to_block=b,to_port=c) for a,b,c in edges]
    return dict(version="4.0",stop_time="20",dt="0.01",solver="rk4",root=dict(blocks=blocks,wires=wires))

def run():
    exe=discover_octave()
    print(exe,sys.version,np.__version__)
    for osc in [True,False]:
        name="osc" if osc else "first"
        m=model(osc)
        for backend in ["python","octave"]:
            times=[]
            for i in range(6):
                start=time.perf_counter()
                t,x,_=simulate_document(m,BLOCK_SPECS,backend=backend,executable=exe)[4]
                times.append(time.perf_counter()-start)
                t=np.array(t); x=np.array(x).reshape(-1)
                assert t.shape==x.shape==(2001,) and max(abs(t-np.arange(2001)*.01))<1e-10
                err=max(abs(x-(np.cos(t) if osc else 1-np.exp(-t))))
                assert err<1e-8
            print(name,backend,statistics.median(times[1:]),x[-1],err,times,flush=True)
        dest=Path(name+'.m')
        export_octave_script(m,BLOCK_SPECS,dest)
        target='cos(t)' if osc else '1-exp(-t)'
        check=f"""r=ol_run();
for k=1:5
tic; r=ol_run(); durations(k)=toc;
t=r.time(:); x=r.values(:);
assert(numel(t)==2001 && numel(x)==2001 && max(abs(t-(0:2000)'*.01))<1e-10);
err=max(abs(x-({target}))); assert(err<1e-8);
endfor
printf('Kernel median %.9g final %.12g maxerr %.9g times %s\\n',median(durations),x(end),err,mat2str(durations));"""
        kernel=Path(name+'_kernel.m')
        kernel.write_text(dest.read_text().split('octalink_results=ol_run();')[0]+check)
        p=subprocess.run([exe,"-qf",str(kernel)],capture_output=True,text=True)
        if p.returncode:
            print(p.stderr)
            p.check_returncode()
        print(name,p.stdout.splitlines()[-1],flush=True)
if __name__=="__main__":run()

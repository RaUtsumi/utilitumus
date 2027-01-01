"""Run with python3 -B from the isolated source root. No release script is launched."""
from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib, json, subprocess, sys, re
if not __debug__: raise SystemExit("Assertions required")
scripts=Path("scripts")
all_text=(scripts/"release-all.sh").read_text()
single=(scripts/"release-app.sh").read_text()
fix=(scripts/"fix-scope.sh").read_text()
# Evaluate only the numeric increment and the exact sort condition, never the loop body.
inc=fix.split("fix_next_patch() {",1)[1].split("-c '",1)[1].split("'",1)[0]
assert "import sys" in inc and "parts[-1] += 1" in inc
cond=next(x.strip() for x in all_text.splitlines() if x.strip().startswith('if [ -n "$in_catalog" ]'))
assert cond=="""if [ -n "$in_catalog" ] && [ "$(printf '%s\\n%s\\n' "$in_catalog" "${VERSIONS[$i]}" | sort -V | tail -1)" = "$in_catalog" ]; then"""
def selected(old,new):
 command='in_catalog="$1"; VERSIONS=("$2"); i=0; '+cond+' echo skip; else echo select; fi'
 return subprocess.check_output(['/bin/bash','-c',command,'filter',old,new],text=True).strip()
def editor(text):
 start="import hashlib, json, math, os, sys\n"
 assert text.count(start)==1
 return start+text.split(start)[1].split("'")[0]
def py(code,*args):
 return subprocess.run([sys.executable,'-I','-B','-c',code,*map(str,args)],capture_output=True,text=True)
assert single.index('VERSION="$3"')<single.index('NEW_CATALOG=')<single.index('run git tag')
assert all_text.index('catalog-write.py snapshot') < all_text.index(cond) < all_text.index('add python3 -I scripts/catalog-write.py replace')
assert single.index('catalog-write.py lock') < single.index('run git tag') < single.index('run python3 -I scripts/catalog-write.py replace')
assert all_text.index('catalog-write.py lock') < all_text.index('run_pool publish_job')
# Execute the argument parser and build input checks only. Stop before Git or any build steps.
parser=single[single.index('fail() {'):single.index('TAG="$ID-v$VERSION"')]
build=(scripts/'build-app.sh').read_text()
validators=build[build.index('ID="$1"'):build.index('matches "$NAME"')]+next(x for x in build.splitlines() if x.startswith('matches "$NAME"'))
assert hashlib.sha256((parser+validators).encode()).hexdigest()=="2821f3456c0d78e31dd2b74d278219c035c35f7c76626ccd2247fddf27635405"
for v in ('1.8.0','1.9.0.0','1.10.0','1.x'):
 args=['fiction','Fiction',v]
 parsed=subprocess.check_output(['/bin/bash','-ec',parser+'\necho "$VERSION"','parse',*args,'--note','synthetic'],text=True).strip()
 assert parsed==v
 allowed=subprocess.run(['/bin/bash','-ec',validators,'validate',*args,'unused'],capture_output=True).returncode==0
 assert allowed==(v!='1.x')
 print('input checks',v,allowed)
bump=py(inc,"1.9.0").stdout.strip()
assert bump=="1.9.1"
print('fix_next_patch',bump)
for before,after in [('1.9.0','1.8.0'),('1.9.0','1.9.0'),('1.9.0','1.9.0.0'),('1.9.0','1.10.0'),('1.09.0','1.9.0'),('1.9.0','1.09.0')]:
 choice=selected(before,after)
 print('release-all filter',before,after,choice)
 if after in ('1.8.0','1.10.0'):assert choice==('skip' if after=='1.8.0' else 'select')
cases=[('lower','1.9.0','1.8.0',False),('same','1.9.0','1.9.0',False),
 ('zero suffix','1.9.0','1.9.0.0',False),('short','1.9.0','1.9',False),
 ('leading zero','1.09.0','1.9.0',False),('numeric','1.9.0','1.10.0',True),
 ('patch','1.9.0',bump,True),('first',None,'1.0.0',True),
 ('bad new','1.9.0','1.x',False),('bad old','1..0','1.10.0',False),
 ('duplicate','1.9.0','1.10.0',False),('stale after filter','1.11.0','1.10.0',False),
 ('wide',None,'1' * 19,False),('suffix upgrade','1.9','1.9.0.1',True)]
failures=[]
with TemporaryDirectory(dir='.') as tmp:
 root=Path(tmp);payload=root/'fiction.bin';payload.write_bytes(b'fiction')
 for name,src in [('app',single),('all',all_text)]:
  for case,old,new,allow in cases:
   if case=='stale after filter':assert selected('1.9.0',new)=='select'
   sibling={'id':'other','version':'9.0'}
   existing=dict(id='fiction',version=old,minHub='0.9.0',manualUpdate=True,sha256='a'*64)
   rows=[sibling]+([existing] if old else [])
   if case=='duplicate':rows.append(dict(existing,version='2.0'))
   data=json.dumps(dict(schema=1,apps=rows))
   source=root/'input.test';source.write_text(data)
   target=root/'out.test' if name=='app' else source
   if name=='app' and target.exists():target.unlink()
   args=[source,target] if name=='app' else [source]
   result=py(editor(src),hashlib.sha256(source.read_bytes()).hexdigest(),*args,'fiction',new,'',payload,'0.6.0','synthetic')
   ok=result.returncode==0
   if not ok:
    assert 'Traceback' not in result.stderr and result.stderr.strip(),result.stderr
    assert source.read_text()==data and (name=='all' or not target.exists())
   else:
    out=json.loads(target.read_text())['apps']
    assert out[0]==sibling and out[1]['version']==new
    assert out[1]['sha256']==hashlib.sha256(payload.read_bytes()).hexdigest()
    if old:assert out[1]['minHub']=='0.9.0' and out[1]['manualUpdate'] is True
   print(name,case,old,new,'write' if ok else 'stop')
   if ok!=allow:failures.append((name,case))
print('writer cases',2*len(cases),'mismatches',failures)
sys.exit(bool(failures))

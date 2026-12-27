import subprocess,json,sys,os
from concurrent.futures import ThreadPoolExecutor
root=sys.argv[1]
fs=[os.path.join(d,f) for d,_,n in os.walk(root) for f in n if f.lower().endswith(('.flac','.opus')) and not f.startswith('._')]
def p(f):
    j=json.loads(subprocess.run(['ffprobe','-v','error','-show_format','-show_streams','-of','json',f],capture_output=True,text=True).stdout)
    t={}
    for s in [j['format']]+j['streams']:
        if s.get('codec_type')=='video': continue
        for k,v in s.get('tags',{}).items(): t[k.upper()]=v
    pic=[(s.get('width'),s.get('height'),s.get('codec_name')) for s in j['streams'] if s.get('codec_type')=='video']
    r=dict(path=os.path.relpath(f,root),dur=float(j['format'].get('duration',0)),tags=t,pic=pic)
    if f.lower().endswith('.flac'): r['md5']=subprocess.run(['metaflac','--show-md5sum',f],capture_output=True,text=True).stdout.strip()
    return r
with ThreadPoolExecutor(4) as e: out=list(e.map(p,sorted(fs)))
json.dump(out,open(sys.argv[2],'w'),ensure_ascii=False,indent=1)

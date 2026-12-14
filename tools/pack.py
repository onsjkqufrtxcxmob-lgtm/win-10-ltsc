"""Split an ISO around its contiguous install.wim and check both resulting streams."""
import hashlib, json, sys
from pathlib import Path
def digest(path):
    with path.open('rb') as fh:
        return hashlib.file_digest(fh, 'sha256').hexdigest().upper()
def pack(root, output, chunk_size=536870912, fixture=False):
    iso, wim = root/'Win11-Pro-zh-CN-x64.iso', root/'install.wim'
    size=iso.stat().st_size
    wsize=wim.stat().st_size
    if not fixture and (size<5_000_000_000 or wsize<4_000_000_000):raise ValueError('Test data cannot be released')
    output.mkdir(exist_ok=False)
    with wim.open('rb') as stream:
        header=stream.read(65536)
    if not header.startswith(b'MSWIM\x00\x00\x00'):raise ValueError('Not a WIM')
    with iso.open('rb') as stream:
        tail=b''
        while True:
            buf=stream.read(8*1024*1024)
            if not buf:raise ValueError('WIM is not embedded in ISO')
            data=tail+buf
            pos=data.find(header)
            if pos!=-1:
                start=stream.tell()-len(data)+pos
                break
            tail=data[-len(header):]
        if start<=0 or start+wsize>=size:raise ValueError('Invalid WIM location')
        stream.seek(0)
        ih=hashlib.sha256()
        wh=hashlib.sha256()
        chunks=[]
        for kind,n in [('start',start),('system',wsize),('end',size-wsize-start)]:
            serial=0
            while n:
                serial+=1
                name=f'win11-{kind}-{serial:03}.bin'
                part_size=min(n,chunk_size)
                left=part_size
                ph=hashlib.sha256()
                with (output/name).open('xb') as dst:
                    while left:
                        b=stream.read(min(left,2**20))
                        if not b:raise EOFError()
                        dst.write(b)
                        left-=len(b)
                        ih.update(b)
                        if kind=='system':wh.update(b)
                        ph.update(b)
                chunks.append(dict(name=name,size=part_size,wim=kind=='system',sha256=ph.hexdigest().upper()))
                n-=part_size
    manifest=dict(edition='Win11-Pro-zh-CN-x64-v1',isoBytes=size,wimBytes=wsize,
                  isoSHA256=ih.hexdigest().upper(),wimSHA256=wh.hexdigest().upper(),parts=chunks)
    if manifest['wimSHA256']!=digest(wim) or manifest['isoSHA256']!=digest(iso):raise ValueError('Media differs')
    (output/'win11-media.json').write_text(json.dumps(manifest,indent=2),encoding='ascii')
    print(len(chunks), 'segments, ISO and WIM match')
if __name__=='__main__':
    root=Path(sys.argv[1])
    if sys.argv[2]=='--fixture':
        root.mkdir(exist_ok=False)
        w=b'MSWIM\x00\x00\x00'+bytes(range(256))*2560
        (root/'install.wim').write_bytes(w)
        (root/'Win11-Pro-zh-CN-x64.iso').write_bytes(b'X'*123457+w+b'Y'*100010)
        pack(root,root/'parts',131072,True)
    else:pack(root,Path(sys.argv[2]))

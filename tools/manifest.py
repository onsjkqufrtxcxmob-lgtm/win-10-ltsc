import json, pathlib, re
root=pathlib.Path(__file__).resolve().parent.parent
data=json.loads((root/'assets.json').read_text(encoding='ascii'))
pos=0
lines=['namespace Ltsc {','    static class Media {']
for typ in ('iso','wim'):
    assert re.fullmatch(r'[a-zA-Z0-9.\-]+',data[typ])
    assert re.fullmatch(r'[0-9A-F]{64}',data[typ+'SHA256'])
    lines.append('        public const string '+typ+' = "'+data[typ]+'";')
    lines.append('        public const string '+typ+'Sha = "'+data[typ+'SHA256']+'";')
    lines.append('        public const long '+typ+'Size = '+str(int(data[typ+'Bytes']))+'L;')
lines.append('        public static readonly Segment[] Content = {')
for it in data['parts']:
    assert it['offset']==pos
    assert re.fullmatch(r'data-(start|system|end)-[0-9]{2}\.bin',it['name'])
    assert re.fullmatch(r'[0-9A-F]{64}',it['sha256'])
    pos+=it['size']
    lines.append('            new Segment("%s", %dL, "%s", %s),'%(it['name'],it['size'],it['sha256'],str(it['wim']).lower()))
assert pos==data['isoBytes'] and sum(it['size'] for it in data['parts'] if it['wim'])==data['wimBytes']
lines+=['        };','    }','}']
(root/'downloader'/'Media.cs').write_text('\n'.join(lines)+'\n',encoding='ascii')

"""Read public CA certificates only. Compare signatures through pinned local roots offline."""
import base64
import collections
import functools
from datetime import datetime, timezone, timedelta
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
import zipfile

openssl = shutil.which('openssl') or 'C:/Program Files/Git/usr/bin/openssl.exe'
base=Path('../python-satcfdi')
def run(*args, data=None):
    return subprocess.run([openssl,*args],input=data,capture_output=True)

sources=[
 ('satcfdi/transform/CertsProd.zip',{'AC4_SAT.cer','AC5_SAT.cer'},False),
 ('tests/SATCertsPruebas.zip',{'AC_4096_2018.cer','AC_UAT_2022.cer'},True),
]
roots={
 'AC4_SAT.cer':'ARC2_IES.cer',
 'AC5_SAT.cer':'ARC5_IES.cer',
 'AC_4096_2018.cer':'arcbeta_crt_raiz.cer',
 'AC_UAT_2022.cer':'ARC_UAT_2022.cer',
}
refs=[]
with tempfile.TemporaryDirectory(dir='build') as tmp:
    pem=Path(tmp)/'ca.pem'
    anchors=Path(tmp)/'roots.pem'
    for path,names,test in sources:
        with zipfile.ZipFile(base/path) as z:
            for name in sorted(names):
                der=z.read(name)
                anchor=z.read(roots[name])
                for raw,out in [(anchor,anchors),(der,pem)]:
                    ca=run('x509','-inform','DER','-noout','-text',data=raw)
                    if ca.returncode or b'CA:TRUE' not in ca.stdout or b'Certificate Sign' not in ca.stdout:
                        raise ValueError('No es una autoridad certificadora')
                    with out.open('ab') as f:
                        f.write(run('x509','-inform','DER','-outform','PEM',data=raw).stdout)
                check=run('verify','-no_check_time','-check_ss_sig','-trusted',str(anchors),
                    data=run('x509','-inform','DER','-outform','PEM',data=der).stdout)
                if check.returncode:
                    raise ValueError(check.stderr)
                refs.append(dict(label=Path(name).stem,test=test,der=base64.b64encode(der).decode(),
                    rootLabel=Path(roots[name]).stem,root=base64.b64encode(anchor).decode()))
    @functools.cache
    def verify(raw, when=None):
        cert=run('x509','-inform','DER','-outform','PEM',data=raw)
        if cert.returncode:
            return None
        args=['-no_check_time'] if when is None else ['-attime',str(when)]
        result=run('verify',*args,'-check_ss_sig','-trusted',str(anchors),'-untrusted',str(pem),data=cert.stdout)
        return result.returncode==0
    results={}
    historical={}
    for name in json.loads(Path('build/seals.json').read_text()):
        node=ET.parse(Path('..')/name).getroot()
        try:
            raw=base64.b64decode(''.join(node.get('Certificado','').split()),validate=True)
        except ValueError:
            continue
        value=verify(raw)
        if value is not None:
            results[name]=value
        if value:
            stamp=node.get('Fecha') or node.get('FechaExp')
            if stamp:
                dt=datetime.fromisoformat(stamp)
                times=[int((dt if dt.tzinfo else dt.replace(tzinfo=timezone(timedelta(hours=-offset)))).timestamp()) for offset in (5,8)]
                historical[name]=[verify(raw,t) for t in times]
    print(collections.Counter(results.values()))
    print('Historical checks',collections.Counter(tuple(v) for v in historical.values()))
    Path('build/issuer_periods.json').write_text(json.dumps(historical))
    if not any(results.values()):
        raise ValueError('No hay certificados de referencia verificables.')
    Path('build/issuers.json').write_text(json.dumps(results))
    Path('assets/sat/issuers.json').write_text(json.dumps(refs,separators=(',',':')))


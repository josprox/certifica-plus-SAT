"""Development only. Compile the bundled SAT templates and compute offline test oracles."""
import json
import hashlib
from pathlib import Path
from lxml import etree as ET

repo = Path('../python-satcfdi').resolve()
sat = repo / 'satcfdi/transform/schemas/www.sat.gob.mx'
cfd = sat / 'sitio_internet/cfd'
sheets = {
    '4.0': cfd/'4/cadenaoriginal_4_0/cadenaoriginal_4_0.xslt',
    '3.3': cfd/'3/cadenaoriginal_3_3/cadenaoriginal_3_3.xslt',
    '2.0': sat/'esquemas/retencionpago/2/retenciones.xslt',
    '1.1': cfd/'TimbreFiscalDigital/cadenaoriginal_TFD_1_1.xslt',
}
parser = ET.XMLParser(no_network=True, resolve_entities=False, remove_comments=True)

def expanded(n, token):
    if ':' not in token:
        return token
    prefix, name = token.split(':')
    return '{' + n.nsmap[prefix] + '}' + name

def actions(node):
    result = []
    for n in node:
        kind = ET.QName(n).localname
        path = n.get('select') or n.get('test')
        if kind == 'call-template':
            kind = {'Requerido':'required','Opcional':'optional'}[n.get('name')]
            path = n[0].get('select')
        if kind == 'choose':
            result.extend(actions(n))
            continue
        assert kind in ('required','optional','apply-templates','for-each','if','when'), kind
        parts = path.strip().removeprefix('./').split('/')
        assert all(not ('[' in p or '$' in p or '(' in p) for p in parts), path
        result.append([kind, [expanded(n, p) for p in parts], actions(n) if kind in ('for-each','if','when') else []])
    return result

def compile_sheet(path, table):
    assert path.resolve().is_relative_to(sat)
    for n in ET.parse(str(path), parser).getroot():
        if n.get('href'):
            compile_sheet(path.parent / n.get('href'), table)
        if n.get('match') and n.get('match') != '/':
            key = expanded(n, n.get('match'))
            table[key] = actions(n)
    return table

if __name__ == '__main__':
    tables = {v:compile_sheet(p,{}) for v,p in sheets.items()}
    print({v:len(t) for v,t in tables.items()})
    Path('assets/sat/chains.json').write_text(json.dumps(tables, separators=(',',':')),encoding='utf8')
    transforms = {v:ET.XSLT(ET.parse(str(p), parser),access_control=ET.XSLTAccessControl.DENY_ALL) for v,p in sheets.items()}
    cases = {}
    stamps = {}
    signed = {}
    sources=[repo/'tests', repo.parent/'ejemplos/CfdiUtils/tests/assets']
    for p in (p for folder in sources for p in folder.rglob('*.xml')):
        if p.stat().st_size > 5000000:
            continue
        try:
            root = ET.parse(str(p), parser).getroot()
        except ET.XMLSyntaxError:
            continue
        v = root.get('Version')
        if v not in tables or root.tag not in tables[v] or ET.QName(root).localname not in ('Comprobante','Retenciones','TimbreFiscalDigital'):
            continue
        value = str(transforms[v](root))
        name = p.relative_to(repo.parent).as_posix()
        for stamp in root.iter('{http://www.sat.gob.mx/TimbreFiscalDigital}TimbreFiscalDigital'):
            if stamp.get('Version') == '1.1':
                stamps[name] = hashlib.sha256(str(transforms['1.1'](ET.ElementTree(stamp))).encode()).hexdigest()
        if root.get('Sello') and root.get('Certificado'):
            import base64, subprocess, tempfile, shutil
            exe = shutil.which('openssl') or 'C:/Program Files/Git/usr/bin/openssl.exe'
            with tempfile.TemporaryDirectory() as tmp:
                try:
                    raw_cert = base64.b64decode(root.get('Certificado'))
                except ValueError:
                    raw_cert = b''
                pub = subprocess.run([exe,'x509','-inform','der','-pubkey','-noout'],
                    input=raw_cert, capture_output=True)
                Path(tmp,'pub.pem').write_bytes(pub.stdout)
                try:
                    signature = base64.b64decode(root.get('Sello'),validate=True)
                except ValueError:
                    signature = b''
                Path(tmp,'sig').write_bytes(signature)
                result = subprocess.run([exe,'dgst','-sha256','-verify','pub.pem','-signature','sig'],
                    cwd=tmp,input=value.encode(),capture_output=True)
                signed[name] = result.returncode == 0
        cases[name] = hashlib.sha256(value.encode()).hexdigest()
    Path('build/chains.json').write_text(json.dumps(cases), encoding='utf8')
    Path('build/stamps.json').write_text(json.dumps(stamps),encoding='utf8')
    Path('build/seals.json').write_text(json.dumps(signed),encoding='utf8')
    print(len(cases),len(stamps),len(signed),sum(signed.values()))

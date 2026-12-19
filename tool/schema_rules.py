"""Build a portable subset of SAT XSD restrictions and local reference results."""
import gzip
import json
from sat_rules import ET, Path, parser, sat, repo, expanded

types, roots, sources = {}, {}, {}
names = ['cfdv40.xsd','cfdv33.xsd','retencionpagov2.xsd','TimbreFiscalDigitalv11.xsd',
         'Pagos20.xsd','Pagos10.xsd','ComercioExterior20.xsd','ComercioExterior11.xsd','nomina12.xsd','CartaPorte31.xsd']
names.extend(sorted(p.name for p in (sat/'esquemas/retencionpago/1').glob('*/*.xsd') if not p.name.startswith('cat')))
xs = '{http://www.w3.org/2001/XMLSchema}'

def simple(n):
    if n.get('type'):
        return expanded(n,n.get('type')).replace(xs,'')
    r = n.find('.//{*}restriction')
    if r is None:
        assert n.get('fixed') is not None,n.attrib
        return 'string'
    spec = {'base':expanded(r,r.get('base')).replace(xs,'')}
    for f in r:
        key = ET.QName(f).localname
        if key == 'annotation':
            continue
        if key == 'enumeration':
            spec.setdefault('values',[]).append(f.get('value'))
        else:
            assert key not in spec,key
            spec[key] = f.get('value')
    return spec

def element(n):
    name = ET.QName(n).localname
    spec = dict(tag=n.get('name',name),min=int(n.get('minOccurs','1')),max=n.get('maxOccurs','1'))
    c = n.find('{*}complexType')
    if c is None:
        assert name in ['any','choice','sequence'],n.attrib
        c = n
    attrs = {}
    children = []
    for child in c:
        key = ET.QName(child).localname
        if key == 'attribute':
            attrs[child.get('name')] = [child.get('use')=='required',child.get('fixed'),simple(child)]
        elif key in ('sequence','choice','element','any'):
            children.append(element(child))
        else:
            assert key == 'annotation',key
    return dict(**spec,attrs=attrs,nodes=children)

def load(p):
    p = p.resolve()
    assert p.is_relative_to(sat)
    if p in sources:
        return
    schema = ET.parse(str(p), parser)
    sources[p] = schema
    ns = '{'+schema.getroot().get('targetNamespace')+'}'
    for n in schema.getroot():
        key = ET.QName(n).localname
        if key == 'import':
            load(p.parent/n.get('schemaLocation'))
        elif key == 'simpleType':
            types[ns+n.get('name')]=simple(n)
        elif key == 'element':
            roots[ns+n.get('name')]=element(n)
        else:
            assert key=='annotation',key

for name in names:
    load(next(sat.rglob(name)))
print(len(types),len(roots))
print(sorted(set(k for t in types.values() for k in t)))
payload=json.dumps(dict(types=types,roots=roots),separators=(',',':')).encode()
Path('assets/sat/schema.gz').write_bytes(gzip.compress(payload,mtime=0))
checks = {}
validators = {}
for p, schema in sources.items():
    if p.name not in names:
        continue
    # Complements are checked independently by their own schema.
    for n in schema.findall('.//{*}any'):
        n.set('processContents','skip')
    key='{'+schema.getroot().get('targetNamespace')+'}'+schema.find('{*}element').get('name')
    validators[key]=ET.XMLSchema(schema)
for path in json.loads(Path('build/chains.json').read_text()):
    xml=ET.parse(str(repo.parent/path),parser)
    checks[path]=[validators[n.tag].validate(n) for n in xml.iter('*') if n.tag in validators]
Path('build/schema.json').write_text(json.dumps(checks))
print(sum(map(len,checks.values())),sum(sum(x) for x in checks.values()))

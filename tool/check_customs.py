"""Compare the Dart reader to local VUCEM references, with synthetic data only."""
from generate_customs import roots, schema, ET, Path
from copy import deepcopy
from subprocess import run, PIPE
import os

for service,(key,tag) in roots.items():
    reference=schema(key)
    root=ET.fromstring(Path('assets/sat/'+service+'-demo.xml').read_bytes())
    cases=[]
    expected=[]
    def add(node,review=False):
        raw=ET.tostring(node,encoding='utf8',xml_declaration=False)
        valid=reference.is_valid(raw)
        expected.append('invalid' if not valid else 'error' if review else 'ok')
        cases.append(raw.decode())
    add(root)
    for i in range(1,len(list(root.iter()))):
        for mode in ('remove','duplicate','namespace'):
            test=deepcopy(root)
            e=list(test.iter())[i]
            if mode=='remove':
                e.getparent().remove(e)
            elif mode=='duplicate':
                e.addnext(deepcopy(e))
            else:
                e.tag='{urn:invalid}'+ET.QName(e).localname
            add(test,service in ('value','update') and mode=='remove')
    for name,values in {
        'numeroOperacion':['9223372036854775807','-9223372036854775808','9223372036854775808','1.0','+2'],
        'numeroPartida':['2147483648','-2147483648','9.1'],
        'valorComercial':['1.','-1.25','3e4'],
        'tieneError':['true','1','0','True'],
        'fraccionArancelaria':['12345678','123456789'],
    }.items():
        for v in values:
            test=deepcopy(root)
            e=test.find('.//{*}'+name)
            if e is None:continue
            e.text=v
            add(test,name=='tieneError' and v in ('true','1'))
    if service in ('value','update'):
        for message in ['<mensaje><codigoError>1</codigoError><descripcionError>error</descripcionError></mensaje>',
                        '<mensaje/>','<mensaje xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:nil="true"/>']:
            test=deepcopy(root)
            test.find('return').insert(0,ET.fromstring(message))
            add(test,'codigoError' in message)
    args=['dart.bat' if os.name=='nt' else 'dart','tool/check_trade.dart','value' if service=='update' else service]
    actual=run(args,input=chr(10).join(cases),encoding='utf8',stdout=PIPE,check=True).stdout.splitlines()
    assert len(actual)==len(expected)
    assert actual==expected,[(service,i,a,b) for i,(a,b) in enumerate(zip(actual,expected)) if a!=b][:10]
    print(service,len(actual),{k:actual.count(k) for k in ['invalid','error','ok']})

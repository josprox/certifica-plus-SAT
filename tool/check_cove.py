"""Compare synthetic E-Document response variants with the public schema."""
import os
import subprocess
from copy import deepcopy
from generate_cove import ET,root,schema
from pathlib import Path
cases = []
expected = []
def add(node):
    text = ET.tostring(node)
    valid = schema.is_valid(text)
    error = node.findtext('.//{*}contieneError') in ['true','1']
    cases.append(text.decode())
    expected.append(('error' if error else 'ok') if valid else 'invalid')
assert ET.tostring(root)==Path('assets/sat/cove-demo.xml').read_bytes()
add(root)
for i in range(1,len(list(root.iter()))):
    for duplicate in [False,True]:
        case = deepcopy(root)
        item = list(case.iter())[i]
        if duplicate:
            item.addnext(deepcopy(item))
        else:
            item.getparent().remove(item)
        add(case)
for key,values in {
    'fechaExpedicion':['2024-02-29','2025-02-29','2025-01-01Z','2026-05-07-06:00','2025-04-31'],
    'valorTotal':['.25','+45.','1E-5','NaN','-2.7001','9007199254740993.007'],
    'contieneError':['0','1','true','false','True','no'],
    'subdivision':['-2147483648','2147483648','1.5','01']}.items():
    for v in values:
        case = deepcopy(root)
        case.find('.//{*}'+key).text = v
        add(case)
result = subprocess.run(['dart.bat' if os.name=='nt' else 'dart','tool/check_trade.dart','--cove'],
    input=chr(10).join(cases),encoding='utf8',stdout=subprocess.PIPE,check=True).stdout.splitlines()
assert len(result)==len(expected)
assert result==expected,[(i,a,b) for i,(a,b) in enumerate(zip(result,expected)) if a!=b][:20]
print(len(cases),'E-Document cases',expected.count('invalid'),'XSD rejections',expected.count('error'),'error reports',expected.count('ok'),'without errors')

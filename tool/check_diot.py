"""Compare a synthetic national DIOT row with the supplied v2 field order."""
import ast
from pathlib import Path
import subprocess
import os

source = Path('../python-satcfdi/satcfdi/diotV2/__init__.py')
tree = ast.parse(source.read_text(encoding='utf8'))
provider = next(n for n in tree.body if isinstance(n, ast.ClassDef) and n.name == 'ProveedorTercero')
method = next(n for n in provider.body if isinstance(n, ast.FunctionDef) and n.name == 'to_list')
fields = next(n.value.elts for n in method.body if isinstance(n, ast.Return))
assert len(fields) == 54
# Use whole pesos and credit below the ceiling to isolate field placement.
values = dict(tipo_tercero='04', tipo_operacion='02', rfc='AAA010101AAA',
              iva16base='25000', iva16descuento='90', iva16acreditable='3990',
              iva16noacreditable='15', actividadesExentos='31', iva0base='46',
              actividadesNoObjeto='22')
expected = []
for field in fields:
    if isinstance(field, ast.Constant):
        expected.append(field.value)
    else:
        names = [n.attr for n in ast.walk(field) if isinstance(n, ast.Attribute)]
        if len(names) > 1:
            assert set(names) == {'iva16base', 'iva16acreditable'}
            names = ['iva16acreditable']
        expected.append(values[names[0]])
actual = subprocess.check_output(['dart.bat' if os.name=='nt' else 'dart', 'tool/check_diot.dart']).decode().split('|')
assert actual == expected, [i+1 for i,(a,b) in enumerate(zip(actual, expected)) if a!=b]
print('OK 54 fields, 1 national provider, DIOT v2 layout')


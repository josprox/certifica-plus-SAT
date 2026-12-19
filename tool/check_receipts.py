"""Compare Flutter's reader with XML literals, without executing reference code."""
import ast
import pathlib
import subprocess
import tempfile
from xml.etree import ElementTree as ET

source = pathlib.Path('../python-satcfdi/tests/test_pac_swsapien.py')
tree = ast.parse(source.read_text(encoding='utf8'))
samples = [node.value for node in ast.walk(tree) if isinstance(node, ast.Constant)
           and isinstance(node.value, str) and '<Acuse' in node.value]
assert len(samples) == 4
with tempfile.TemporaryDirectory(dir='build') as folder:
    expected = []
    for i, xml in enumerate(samples):
        root = ET.fromstring(xml)
        pathlib.Path(folder, str(i)+'.xml').write_text(xml,encoding='utf8')
        for item in root.findall('{http://cancelacfd.sat.gob.mx}Folios'):
            expected.append('|'.join([root.get('RfcEmisor') or root.get('RfcReceptor'),
                root.get('Fecha'),item.findtext('{*}UUID').upper(),item.findtext('{*}EstatusUUID'),
                item.get('Respuesta','')]))
    run = subprocess.run(['dart.bat' if __import__('os').name=='nt' else 'dart',
        'tool/check_receipts.dart',folder],capture_output=True,text=True)
    if run.returncode:
        raise RuntimeError(run.stderr[:500])
    assert sorted(run.stdout.splitlines()) == sorted(expected)
    print('OK',len(samples),'acuses,',len(expected),'folios')


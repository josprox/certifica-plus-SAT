"""Offline comparison with ConsultaAcusesServiceWS?xsd=1 from VUCEM."""
import os
import subprocess
from itertools import product
from lxml import etree as ET

schema=ET.XMLSchema(ET.parse('tool/fixtures/vucem-acuses.xsd',ET.XMLParser(no_network=True)))
xml=[]
expected=[]
for code,flag,tail in product(
    ['0','-2147483648','2147483647','2147483648','1.0',''],
    ['1','0','true','false','yes',''],
    ['', '<mensaje><descripcion>Prueba</descripcion></mensaje>', '<mensajeErrores><claveMensaje>X</claveMensaje></mensajeErrores>',
     '<acuseDocumento>Demo</acuseDocumento>', '<mensaje xsi:nil="true"/>','<error>true</error>', '<extra/>',
     '<mensaje><descripcion>A</descripcion><claveMensaje>B</claveMensaje></mensaje>']):
    text=('<r:responseConsultaAcuses xmlns:r="http://www.ventanillaunica.gob.mx/ws/consulta/acuses/" '
          'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
          f'<code>{code}</code><error>{flag}</error>{tail}</r:responseConsultaAcuses>')
    xml.append(text)
    valid=schema.validate(ET.fromstring(text))
    failed=flag in ('1','true') or '<mensajeErrores>' in tail
    expected.append(('error' if failed else 'ok') if valid else 'invalid')
result=subprocess.run(['dart.bat' if os.name=='nt' else 'dart','tool/check_trade.dart'],
    input=chr(10).join(xml),encoding='utf8',stdout=subprocess.PIPE,check=True).stdout.splitlines()
assert len(result)==len(expected)
assert result==expected,[(i,a,b) for i,(a,b) in enumerate(zip(result,expected)) if a!=b][:10]
print(len(xml),'cases',expected.count('invalid'),'XSD rejections',expected.count('error'),'error reports',expected.count('ok'),'without errors')

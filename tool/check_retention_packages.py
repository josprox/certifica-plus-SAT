# Independent projections from the XML references. Pass fixtures via stdin only.
from pathlib import Path
from collections import Counter
import base64
from decimal import Decimal
import json
import os
import subprocess
from xml.etree import ElementTree as ET

header='Uuid~RfcEmisor~NombreEmisor~RfcReceptor~NombreReceptor~RfcPac~FechaEmision~FechaCertificacionSat~MontoOp~MontoRet~Estatus~FechaCancelacion'
payload=[]
expected=[]
stats=Counter()
for folder in ['../python-satcfdi/tests','../ejemplos/CfdiUtils/tests']:
    for path in Path(folder).rglob('*.xml'):
        if path.stat().st_size>5242880: continue
        raw=path.read_bytes()
        if b'Retenciones' not in raw or b'<!DOCTYPE' in raw:continue
        try:
            root=ET.fromstring(raw)
        except ET.ParseError: continue
        if not root.tag.endswith('}Retenciones'):continue
        stamp=root.find('{*}Complemento/{http://www.sat.gob.mx/TimbreFiscalDigital}TimbreFiscalDigital')
        if stamp is None:continue
        old=root.get('Version')=='1.0'
        national=root.find('{*}Receptor/{*}Nacional')
        issuer=root.find('{*}Emisor').get('RFCEmisor' if old else 'RfcE')
        receiver=national.get('RFCRecep' if old else 'RfcR') if national is not None else ''
        period=root.find('{*}Periodo')
        year=period.get('Ejerc' if old else 'Ejercicio')
        months=f"{year}-{int(period.get('MesIni')):02} a {year}-{int(period.get('MesFin')):02}"
        totals=root.find('{*}Totales')
        amounts=[Decimal(totals.get(('montoTot' if old else 'MontoTot')+key)) for key in ['Operacion','Grav','Exent','Ret']]
        exp='|'.join([months,issuer.upper(),receiver.upper(),root.get('CveRetenc'),'Vigente','1',*[f'{v:.6f}' for v in amounts]])
        seal=stamp.get('selloCFD' if old else 'SelloCFD')
        different=bool(root.get('Sello') and seal is not None and root.get('Sello')!=seal)
        for delta in [Decimal(0),Decimal('0.000001')]:
            meta=header+'\n'+'~'.join([stamp.get('UUID'),issuer,'',receiver,'','','','',str(amounts[0]),str(amounts[-1]+delta),'1',''])
            payload.append(json.dumps([base64.b64encode(raw).decode(),meta,exp]))
            expected.append('invalid' if different else 'Revisar datos' if delta else 'Coincide' if receiver else 'Sin RFC para comparar')
        stats[(folder,root.get('Version'))]+=1
assert payload
result=subprocess.run(['dart.bat' if os.name=='nt' else 'dart','tool/check_retention_packages.dart'],input='\n'.join(payload),encoding='utf8',stdout=subprocess.PIPE,check=True).stdout.splitlines()
print(stats,Counter(result))
assert result==expected,[(i,a,b) for i,(a,b) in enumerate(zip(result,expected)) if a!=b][:10]

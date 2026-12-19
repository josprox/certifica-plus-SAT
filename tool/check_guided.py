"""Local comparison against compatible satcfdi tests plus Decimal projections."""
from pathlib import Path
from decimal import Decimal as D, ROUND_HALF_UP, getcontext
from random import Random
from xml.etree import ElementTree as ET
import ast
import json
import os
import subprocess

getcontext().prec=60
def rounded(n,places=2):
    return n.quantize(D(1).scaleb(-places),rounding=ROUND_HALF_UP)

module=ast.parse(Path('../python-satcfdi/tests/test_create_cfdi40.py').read_text(encoding='utf8'))
examples=next(n.value.elts for n in module.body if isinstance(n,ast.Assign) and n.targets[0].id=='invoices')
cases=[]
names={'noobjeto':'outside','exento':'exempt','iva16':'standard','iva0':'zero'}
fixtures=[]
def projection(root):
    def node(element):
        return (element.tag,{key:rounded(D(value)) if key=='Importe' else value for key,value in element.items()},[node(child) for child in element])
    concept=root.find('.//{*}Concepto')
    return (concept.get('ObjetoImp'),[node(n) for n in concept.findall('{*}Impuestos')],[node(n) for n in root.findall('{*}Impuestos')])
references=[]
for row in examples:
    tag=row.elts[1].value.split('_ingreso_')[-1]
    if tag not in names:
        continue
    references.append(D(row.elts[4].value))
    fixture=ET.parse(Path('../python-satcfdi/tests/test_create_cfdi40')/(row.elts[1].value+'.xml')).getroot()
    fixtures.append(projection(fixture))
    assert D(fixture.get('Total'))==references[-1]
    kind=names[tag]
    held=[{'001':'isr','002':'iva'}[n.get('Impuesto')] for n in fixture.findall('{*}Impuestos/{*}Retenciones/{*}Retencion')]
    if kind=='outside' and held:
        assert held==['isr'] and fixture.find('.//{*}Concepto').get('ObjetoImp')=='02'
        kind,held='onlyIsr',[]
    cases.append([['1.00','15390.30',kind,'',held]])
assert len(references)==7
options=Random(58)
rng=Random(57)
for _ in range(100):
    items=[]
    for i in range(rng.randint(1,5)):
        quantity=D(rng.randint(1,50000000))/1000000
        price=D(rng.randint(1,100000000000))/1000000
        discount=D(rng.randrange(max(1,int(price*quantity*100))))/100
        kind=rng.choice(list(names.values()))
        held=['isr'] if kind!='outside' and options.randrange(2) else []
        if kind=='standard' and options.randrange(2):
            held.append('iva')
        items.append([str(quantity),str(price),kind,str(discount),held])
    cases.append(items)
run=subprocess.run(['dart.bat' if os.name=='nt' else 'dart','tool/check_guided.dart'],input=chr(10).join(map(json.dumps,cases)),encoding='utf8',stdout=subprocess.PIPE,check=True)
rows=run.stdout.splitlines()
assert len(rows)==len(cases)
for i,(row,items) in enumerate(zip(rows,cases)):
    root=ET.fromstring(json.loads(row))
    assert 'Sello' not in root.attrib and 'Certificado' not in root.attrib
    gross=discounts=vat=D(0)
    bases={}
    withheld={}
    rates={'zero':'0.000000','standard':'0.160000','exempt':None}
    def check_transfer(node,kind,base,tax):
        assert node.get('Impuesto')=='002'
        assert node.get('TipoFactor')==('Exento' if kind=='exempt' else 'Tasa')
        assert node.get('TasaOCuota')==rates[kind]
        assert D(node.get('Base'))==base
        if kind=='exempt':
            assert 'Importe' not in node.attrib
        else:
            assert D(node.get('Importe'))==tax
    concepts=root.findall('{*}Conceptos/{*}Concepto')
    assert len(concepts)==len(items)
    for (q,p,kind,d,held),concept in zip(items,concepts):
        amount=rounded(D(q)*D(p),6)
        discount=D(d or '0')
        net=amount-discount
        tax=rounded(net*D('0.16'),6) if kind=='standard' else D(0)
        assert D(concept.get('Importe'))==amount
        assert D(concept.get('Descuento','0'))==discount
        transfer=concept.find('{*}Impuestos/{*}Traslados/{*}Traslado')
        if kind=='onlyIsr':
            held=['isr']
        assert concept.get('ObjetoImp')==('01' if kind=='outside' else '02')
        nodes=concept.findall('{*}Impuestos/{*}Retenciones/{*}Retencion')
        assert len(nodes)==len(held)
        for name,node in zip(held,nodes):
            code,rate={'isr':('001','0.100000'),'iva':('002','0.106667')}[name]
            value=rounded(net*D(rate),6)
            assert node.get('Impuesto')==code and node.get('TasaOCuota')==rate and node.get('TipoFactor')=='Tasa'
            assert D(node.get('Base'))==net and D(node.get('Importe'))==value
            withheld[code]=withheld.get(code,D(0))+value
        if kind in ('outside','onlyIsr'):
            assert transfer is None
        else:
            check_transfer(transfer,kind,net,tax)
            bases[kind]=bases.get(kind,D(0))+net
        gross+=amount
        discounts+=discount
        vat+=tax
    totals={k:rounded(v) for k,v in withheld.items()}
    retained=sum(totals.values())
    total=rounded(gross)-rounded(discounts)+rounded(vat)-retained
    assert D(root.get('SubTotal'))==rounded(gross)
    assert D(root.get('Descuento','0'))==discounts
    assert D(root.get('Total'))==total
    taxes=root.find('{*}Impuestos')
    assert (taxes is None)==(not bases and not withheld)
    nodes=root.findall('{*}Impuestos/{*}Retenciones/{*}Retencion')
    assert len(nodes)==len(totals)
    assert {n.get('Impuesto'):D(n.get('Importe')) for n in nodes}==totals
    if withheld:
        assert D(taxes.get('TotalImpuestosRetenidos'))==retained
    elif taxes is not None:
        assert 'TotalImpuestosRetenidos' not in taxes.attrib
    if bases:
        if set(bases)=={'exempt'}:
            assert 'TotalImpuestosTrasladados' not in taxes.attrib
        else:
            assert D(taxes.get('TotalImpuestosTrasladados'))==rounded(vat)
        groups=taxes.findall('{*}Traslados/{*}Traslado')
        assert len(groups)==len(bases)
        for kind,base in bases.items():
            group=next(g for g in groups if g.get('TasaOCuota')==rates[kind])
            check_transfer(group,kind,rounded(base),rounded(vat) if kind=='standard' else D(0))
    if i<len(references):
        assert total==references[i]
        assert projection(root)==fixtures[i],(i,projection(root),fixtures[i])
print(len(references),'satcfdi totals, 100 synthetic invoices,',sum(map(len,cases)),'concepts OK')

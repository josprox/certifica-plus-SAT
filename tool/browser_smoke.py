"""Smoke-test our compiled Flutter release locally in a clean Chrome context."""
from functools import partial
from subprocess import run
import os
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from threading import Thread
from playwright.sync_api import sync_playwright

run(['dart.bat' if os.name=='nt' else 'dart','tool/qr_fixture.dart'],check=True)

class SilentHandler(SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass

with ThreadingHTTPServer(('127.0.0.1',0), partial(SilentHandler,directory='build/web')) as server, sync_playwright() as playwright:
    Thread(target=server.serve_forever, daemon=True).start()
    browser = playwright.chromium.launch(channel='chrome',headless=True)
    try:
        page = browser.new_page(viewport=dict(width=1280,height=900), service_workers='block')
        outside=[]
        origin = f'http://127.0.0.1:{server.server_port}/'
        def allow_local(route):
            if route.request.url.startswith(origin):
                route.continue_()
            else:
                outside.append(route.request.resource_type)
                route.abort()
        page.route('**/*', allow_local)
        page.set_default_timeout(12000)
        errors = []
        page.on('pageerror', lambda e: errors.append(str(e)))
        page.goto(origin)
        page.locator('flt-semantics-placeholder').first.dispatch_event('click')
        page.wait_for_timeout(1200)
        def view():
            return page.locator('body').aria_snapshot()
        def press(label):
            page.get_by_role('button',name=label,exact=True).first.click()
            page.wait_for_timeout(450)
        assert 'Datos en producción' in view()
        page.screenshot(path='build/production-home.png')
        press('CFDI')
        def invoice_file(label,path,expected):
            with page.expect_file_chooser() as chooser:
                press(label)
            chooser.value.set_files(path)
            for _ in range(60):
                page.wait_for_timeout(150)
                if expected in view():
                    return
            raise AssertionError('Falta resultado de '+label+' '+view()[-480:])
        invoice_file('Leer QR de factura','build/invoice-qr.png','Comparar con XML')
        invoice_file('Comparar con XML','tool/fixtures/cfdi-ficticio.xml','Coinciden los cinco')
        press('Quitar')
        invoice_file('Seleccionar XML','tool/fixtures/cfdi-ficticio.xml','Comparar con QR')
        invoice_file('Comparar con QR','build/invoice-mismatch.jpg','Diferencias en total')
        assert page.get_by_role('button',name='Abrir verificador del SAT').first.is_disabled()
        press('Quitar')
        page.get_by_role('checkbox',name='Retenciones',exact=True).first.click()
        invoice_file('XML de retenciones','build/retention.xml','Registro extranjero')
        invoice_file('QR de retenciones','build/retention.png','Coinciden los datos del XML y el QR de retenciones')
        assert 'Abrir verificador de retenciones' in view()
        assert 'Abrir verificador del SAT' not in view()
        press('Datos')
        def select(label):
            page.get_by_role('checkbox',name=label,exact=True).first.click()
            page.wait_for_timeout(450)
        assert 'Descargar CSV' in view()
        select('Revisar XML')
        with page.expect_file_chooser() as chooser:
            press('Abrir XML')
        chooser.value.set_files('../python-satcfdi/tests/test_pac_finkok/test_finkok_issue.xml')
        for _ in range(60):
            page.wait_for_timeout(150)
            if 'Certificado de prueba' in view():
                break
        assert 'Certificado de prueba' in view(), 'Falta la advertencia de certificado de prueba'
        assert 'RFC del emisor coincide' in view()
        assert 'Fecha dentro del periodo' in view()
        with page.expect_file_chooser() as chooser:
            press('Abrir XML')
        chooser.value.set_files('../python-satcfdi/tests/test_pac_mysuite/test_mysuite_stamp.xml')
        for _ in range(60):
            page.wait_for_timeout(150)
            if 'Fecha anterior al periodo' in view() or 'Fecha posterior al periodo' in view():
                break
        assert 'Fecha anterior al periodo' in view() or 'Fecha posterior al periodo' in view(), 'No se detectó la fecha fuera del periodo'
        select('Certificados')
        assert 'Recuperar certificados en el SAT' in view()
        select('Constancia')
        assert 'Consulta pública 32-D por RFC o CURP' in view()
        def qr_file(name,expected):
            with page.expect_file_chooser() as chooser:
                press('Leer QR de una imagen')
            chooser.value.set_files('build/'+name+'.png')
            for _ in range(60):
                page.wait_for_timeout(150)
                if expected in view():
                    return
            raise AssertionError('QR '+name+' no alcanzó el resultado esperado. '+view()[-650:])
        qr_file('cif-qr','idCIF · 12345678901')
        assert 'Abrir validador del SAT' in view()
        press('Limpiar captura')
        qr_file('cif-other','Solo se acepta la liga HTTPS')
        assert 'Abrir validador del SAT' not in view()
        select('Descarga masiva')
        def receipt(file, expected):
            with page.expect_file_chooser() as chooser:
                press('Abrir respuesta del SAT')
            chooser.value.set_files('../ejemplos/Skills_MX/mcp-servers/mp_sat_ws/tests/fixtures/'+file+'.xml')
            for _ in range(40):
                page.wait_for_timeout(150)
                if expected in view():
                    return
            page.screenshot(path='build/receipt-diagnostic.png')
            print('Browser errors',len(errors))
            raise AssertionError('No se encontró el resultado esperado de '+file)
        receipt('verificacion-2-paquetes','12345 comprobantes')
        press('Revisar entregas de esta solicitud')
        assert '0 de 2 paquetes' in view(),view()[-700:]
        with page.expect_download() as pending:
            press('Guardar control de paquetes')
        control=pending.value.path().read_text(encoding='utf8')
        assert control.count('|Pendiente|')==2 and 'Esperados|12345' in control
        press('Cerrar revisión')
        from io import BytesIO
        from zipfile import ZipFile
        verify_xml=('<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>'
                    '<VerificaSolicitudDescargaResponse xmlns="http://DescargaMasivaTerceros.sat.gob.mx">'
                    '<VerificaSolicitudDescargaResult CodEstatus="5000" EstadoSolicitud="3" NumeroCFDIs="2">'
                    '<IdsPaquetes>A,B</IdsPaquetes></VerificaSolicitudDescargaResult>'
                    '</VerificaSolicitudDescargaResponse></s:Body></s:Envelope>')
        with page.expect_file_chooser() as chooser:
            press('Abrir respuesta del SAT')
        chooser.value.set_files(dict(name='verifica.xml',mimeType='application/xml',buffer=verify_xml.encode()))
        page.wait_for_timeout(500)
        press('Revisar entregas de esta solicitud')
        for i in (1,2):
            payload=BytesIO()
            with ZipFile(payload,'w') as z:
                z.writestr('r.txt','Uuid~RfcEmisor~RfcReceptor~Monto~Estatus'+chr(10)+f'11111111-1111-4111-8111-11111111111{i}~AAA010101AAA~XAXX010101000~100~1')
            with page.expect_file_chooser() as chooser:
                press('Asociar paquete '+str(i))
            chooser.value.set_files(dict(name='AB'[i-1]+'.zip',mimeType='application/zip',buffer=payload.getvalue()))
            page.wait_for_timeout(650)
            assert f'{i} de 2 paquetes' in view(),view()[-750:]
        press('Agregar a la conciliación')
        assert '2 registros de metadatos' in view() and 'Recuento local coincidente' in view(),view()[-750:]
        press('Vaciar registros')
        receipt('verificacion-0-paquetes','Rechazada')
        receipt('descarga-paquete','1 XML')
        press('Vaciar registros')
        assert '1 XML' not in view()
        def add_package(name,source):
            with page.expect_file_chooser() as chooser:
                press('Agregar archivo')
            chooser.value.set_files(dict(name=name,mimeType='text/plain' if name.endswith('.txt') else 'application/xml',buffer=source.encode()))
            page.wait_for_timeout(600)
        from pathlib import Path
        retention=Path('build/retention.xml').read_text(encoding='utf8')
        retention=retention.replace('Version=', 'CveRetenc="01" Version=').replace('NacionalidadR="Extranjero"','NacionalidadR="Nacional"').replace('Extranjero NumRegIdTribR="TEST-34"', 'Nacional RfcR="XAXX010101000"')
        retention=retention.replace('<r:Totales','<r:Periodo MesIni="01" MesFin="12" Ejercicio="2025"/><r:Totales MontoTotGrav="80.000001" MontoTotExent="19.999999" MontoTotRet="8.30"')
        metadata='Uuid~RfcEmisor~RfcReceptor~MontoOp~MontoRet~Estatus'+chr(10)+'11111111-1111-4111-8111-111111111111~AAA010101AAA~XAXX010101000~100.00~8.300000~1'
        add_package('demo.xml',retention)
        add_package('demo.txt',metadata)
        assert 'Coincide · 1' in view(),view()[-700:]
        with page.expect_download() as periods:
            press('Resumen mensual y anual')
        assert '2025-01 a 2025-12|AAA010101AAA|XAXX010101000|01|Vigente|1|100.000000|80.000001|19.999999|8.300000' in periods.value.path().read_text(encoding='utf8')
        press('Vaciar registros')
        add_package('demo.txt',metadata.replace('8.300000','8.300001'))
        add_package('demo.xml',retention)
        assert 'Revisar datos · 1' in view() and 'Diferencias por UUID' in view(),view()[-700:]
        with page.expect_download() as difference:
            press('Guardar conciliación')
        assert 'Revisar datos|8.300001|Monto retenido' in difference.value.path().read_text(encoding='utf8')
        press('Vaciar registros')
        select('VUCEM')
        press('Usar contrato incluido')
        from pathlib import Path
        cove=Path('assets/sat/cove-demo.xml').read_text(encoding='utf8').replace('<calle>', '<calle>DOMICILIO_PRIVADO')
        soap_cove='<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>'+cove+'</s:Body></s:Envelope>'
        with page.expect_file_chooser() as chooser:
            press('Leer respuesta XML')
        chooser.value.set_files(dict(name='cove-demo.xml', mimeType='application/xml',buffer=soap_cove.encode()))
        with page.expect_download() as summary:
            press('Guardar campos en TXT')
        text=summary.value.path().read_text(encoding='utf8')
        assert 'COVE · MXN · 20.10' in text and 'Adenda 1 · MXN · 20.10' in text
        assert 'DOMICILIO_PRIVADO' not in text
        press('E-Document / COVE')
        page.get_by_role('menuitem',name='Consulta de acuses',exact=True).click()
        page.wait_for_timeout(550)
        press('Usar contrato incluido')
        assert 'COVE y E-Document comparten respuesta' in view() and 'Copia de referencia incluida' in view(),view()[-700:]
        with page.expect_file_chooser() as chooser:
            press('Leer respuesta XML')
        soap=('<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>'
              '<r:responseConsultaAcuses xmlns:r="http://www.ventanillaunica.gob.mx/ws/consulta/acuses/">'
              '<code>0</code><descripcion>Ejemplo local</descripcion><error>false</error>'
              '<acuseDocumento>NO_EXPORTAR</acuseDocumento></r:responseConsultaAcuses></s:Body></s:Envelope>')
        chooser.value.set_files(dict(name='acuse-demo.xml', mimeType='application/xml',buffer=soap.encode()))
        with page.expect_download() as trade:
            press('Guardar campos en TXT')
        report=trade.value.path().read_text(encoding='utf8')
        assert 'documento incluido' in report and 'Ejemplo local' in report
        assert 'NO_EXPORTAR' not in report and 'consultarAcuseEdocument' not in report
        active='Consulta de acuses'
        for target,fixture,expected in [
            ('Partida de pedimento','item','Número de partida · 1'),
            ('Pedimento completo','declaration','Valor comercial total · 1'),
            ('Manifestación de valor','value','Número de operación · 9223372036854775807'),
            ('Manifestación de valor','update','Mensaje · Ejemplo local sin validez')]:
            if active!=target:
                press(active)
                page.get_by_role('menuitem',name=target,exact=True).click()
                page.wait_for_timeout(550)
                press('Usar contrato incluido')
                active=target
            sample=Path('assets/sat/'+fixture+'-demo.xml').read_text(encoding='utf8')
            if fixture=='value':
                sample=sample.replace('<numeroOperacion>1<','<numeroOperacion>9223372036854775807<')
            envelope='<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body>'+sample+'</s:Body></s:Envelope>'
            with page.expect_file_chooser() as chooser:
                press('Leer respuesta XML')
            chooser.value.set_files(dict(name=fixture+'.xml',mimeType='application/xml',buffer=envelope.encode()))
            page.wait_for_timeout(700)
            assert 'Guardar campos en TXT' in view(),view()[-700:]
            with page.expect_download() as data:
                press('Guardar campos en TXT')
            output=data.value.path().read_text(encoding='utf8')
            assert expected in output and 'XXXXX' not in output,output[:320]
            if fixture in ('item','declaration'):
                assert 'referencia 2013' in output
        select('DIOT')
        row=['04','02','AAA010101AAA']+['']*50+['01']
        row[11],row[21],row[47]='100','16','8'
        page.get_by_role('textbox').first.click()
        foreign=['05','07','','ID-DEMO','EJEMPLO','USA','']+['']*46+['02']
        assert len(foreign)==54
        page.keyboard.insert_text('|'.join(row)+'\n'+'|'.join(foreign))
        page.wait_for_timeout(400)
        press('Captura guiada por proveedor')
        assert '48 · IVA retenido' in view() and '22 · Actividades gravadas' in view(),view()[-600:]
        page.screenshot(path='build/production-diot.png')
        press('Siguiente')
        press('6 · USA · Estados Unidos')
        page.get_by_role('textbox',name='País o clave').first.click()
        page.keyboard.insert_text('canada')
        page.wait_for_timeout(450)
        assert 'Canadá' in view(),view()[-500:]
        page.get_by_role('button',name='Canadá').first.click()
        page.wait_for_timeout(450)
        assert '6 · CAN · Canadá' in view(),view()[-700:]
        foreign[5]='CAN'
        press('Aplicar captura')
        press('Revisar estructura')
        with page.expect_download() as txt:
            press('Guardar TXT completo')
        assert txt.value.suggested_filename=='diot.txt'
        assert txt.value.path().read_bytes()==('|'.join(row)+'\r\n'+'|'.join(foreign)).encode()
        select('Crear XML')
        press('Descartar captura')
        assert 'Emisor' in view() and 'EJEMPLO LOCAL' not in view()
        page.screenshot(path='build/production-draft.png')
        def field(label, value, index=0):
            box=page.get_by_role('textbox',name=label,exact=True).nth(index)
            for attempt in range(3):
                box.scroll_into_view_if_needed()
                page.wait_for_timeout(300)
                box.click()
                page.wait_for_timeout(350)
                page.keyboard.press('Control+a')
                page.keyboard.type(value,delay=35)
                page.wait_for_timeout(250)
                if value in box.aria_snapshot() and page.locator(':focus').evaluate("el => el.value") == value:
                    return
            raise AssertionError((label,view()[-660:]))
        for i,(rfc,name) in enumerate([('AAA010101AAA','DEMO LOCAL'),('BBB010101BB1','OTRA DEMO')]):
            field('RFC',rfc,i)
            field('Nombre o razón social',name,i)
            field('Clave de régimen','601',i)
            field('CP fiscal' if i else 'CP de expedición','01000')
        field('Uso del CFDI','G03')
        def choose(label, option):
            press(label)
            page.get_by_role('menuitem',name=option,exact=True).click()
            page.wait_for_timeout(400)
        choose('Método de pago','PPD · Diferido o parcial')
        field('Descripción','Prueba')
        field('Clave de producto o servicio','01010101')
        field('Clave de unidad','E48')
        field('Cantidad','1.25')
        field('Precio unitario sin IVA','100.123456')
        field('Descuento en pesos (opcional)','5.15')
        choose('Tratamiento de IVA','IVA 16 %')
        for _ in range(30):
            if '120.00432' in view():
                break
            page.wait_for_timeout(100)
        assert '120.00432' in view(), view()[-650:]
        press('Calcular y preparar borrador')
        with page.expect_download() as draft:
            press('Guardar XML')
        from xml.etree import ElementTree as ET
        invoice=ET.parse(draft.value.path()).getroot()
        assert [invoice.get(k) for k in ('SubTotal','Descuento','Total')]==['125.15','5.15','139.20']
        assert not invoice.get('Certificado') and not invoice.get('Sello')
        item=invoice.find('.//{*}Concepto')
        assert item.get('Importe')=='125.15432'
        tax=item.find('.//{*}Traslado')
        assert tax.get('Base')=='120.00432' and tax.get('Importe')=='19.200691'
        select('Retener ISR al 10 %')
        assert 'Guardar XML' not in view()
        select('Retener IVA al 10.6667 %')
        assert '12.800501' in view(),view()[-680:]
        press('Calcular y preparar borrador')
        with page.expect_download() as revised:
            press('Guardar XML')
        invoice=ET.parse(revised.value.path()).getroot()
        assert revised.value.suggested_filename=='borrador.xml'
        assert invoice.get('Total')=='114.40'
        assert not invoice.get('Certificado') and not invoice.get('Sello')
        assert invoice.find('{*}Impuestos').get('TotalImpuestosRetenidos')=='24.80'
        assert [(n.get('Impuesto'),n.get('Importe')) for n in invoice.findall('{*}Impuestos/{*}Retenciones/{*}Retencion')]==[('001','12.00'),('002','12.80')]
        assert [(n.get('Base'),n.get('Importe')) for n in invoice.findall('.//{*}Concepto/{*}Impuestos/{*}Retenciones/{*}Retencion')]==[('120.00432','12.000432'),('120.00432','12.800501')]
        select('Cancelación')
        press('Descartar captura')
        assert 'Borrador local sin firma' in view()
        with page.expect_file_chooser() as chooser:
            press('Leer acuse XML de CFDI')
        uuid='00000000-0000-4000-8000-000000000001'
        acuse=('<Acuse Fecha="2026-01-05T20:20:20" RfcEmisor="AAA010101AAA">'
               '<Folios xmlns="http://cancelacfd.sat.gob.mx"><UUID>'+uuid+'</UUID>'
               '<EstatusUUID>201</EstatusUUID></Folios></Acuse>')
        chooser.value.set_files(dict(name='prueba.xml', mimeType='application/xml',buffer=acuse.encode()))
        page.get_by_role('button',name='Quitar acuse').wait_for()
        assert 'sin confirmación de cancelación' in view(),view()[-650:]
        with page.expect_download() as downloaded:
            press('Guardar revisión completa')
        assert downloaded.value.suggested_filename=='revision-acuse.txt'
        assert uuid+'|201|' in downloaded.value.path().read_text(encoding='utf8')
        press('Quitar acuse')
        select('Receptor')
        page.get_by_role('button',name='Revisar respuestas',exact=True).scroll_into_view_if_needed()
        page.wait_for_timeout(900)
        for i,value in enumerate(['AAA010101AAA','BBB010101AAA',uuid+'|Rechazo']):
            label=['RFC del receptor','RFC del PAC remitente','UUID | Respuesta'][i]
            box=page.get_by_role('textbox',name=label,exact=True)
            box.click()
            page.wait_for_timeout(500)
            page.keyboard.type(value,delay=60)
            page.wait_for_timeout(350)
            assert value in page.get_by_role('textbox',name=label,exact=True).aria_snapshot(),view()[-620:]
        press('Revisar respuestas')
        assert 'Aceptaciones · 0' in view() and 'Rechazos · 1' in view(),view()[-550:]
        with page.expect_download() as reply:
            press('Guardar respuesta sin firma')
        from xml.etree import ElementTree as ET
        root=ET.parse(reply.value.path()).getroot()
        assert root.tag=='{http://cancelacfd.sat.gob.mx}SolicitudAceptacionRechazo'
        assert root.get('RfcReceptor')=='AAA010101AAA'
        assert root.get('RfcPacEnviaSolicitud')=='BBB010101AAA'
        assert root.findtext('{*}Folios/{*}UUID')==uuid
        assert root.findtext('{*}Folios/{*}Respuesta')=='Rechazo'
        assert root.find('.//{*}Signature') is None
        select('Emisor')
        replacement='00000000-0000-4000-8000-000000000002'
        def invoice_file(folio,previous=None):
            links=(f'<c:CfdiRelacionados TipoRelacion="04"><c:CfdiRelacionado UUID="{previous}"/></c:CfdiRelacionados>' if previous else '')
            content=(f'<c:Comprobante xmlns:c="http://www.sat.gob.mx/cfd/4" Version="4.0" Sello="ABCD1234" Total="100">{links}'
                     '<c:Emisor Rfc="AAA010101AAA"/><c:Receptor Rfc="XAXX010101000"/>'
                     f'<c:Complemento><t:TimbreFiscalDigital xmlns:t="http://www.sat.gob.mx/TimbreFiscalDigital" UUID="{folio}"/></c:Complemento></c:Comprobante>')
            return dict(name=folio+'.xml',mimeType='application/xml',buffer=content.encode())
        with page.expect_file_chooser() as chooser:
            press('Comparar dos XML para motivo 01')
        chooser.value.set_files([invoice_file(replacement,uuid),invoice_file(uuid)])
        page.get_by_role('button',name='Agregar al borrador',exact=True).wait_for()
        assert 'Relación 04 encontrada' in view() and 'Guardar borrador XML sin firma' not in view()
        press('Agregar al borrador')
        press('Revisar y preparar borrador')
        with page.expect_download() as request:
            press('Guardar borrador XML sin firma')
        cancellation=ET.parse(request.value.path()).getroot()
        assert cancellation.get('RfcEmisor')=='AAA010101AAA'
        assert cancellation.find('{*}Folios/{*}Folio').attrib==dict(UUID=uuid,Motivo='01',FolioSustitucion=replacement)
        assert cancellation.find('.//{*}Signature') is None
        select('DIOT')
        assert 'Descartar captura' in view(),view()[-700:]
        press('Seguir editando')
        assert 'AAA010101AAA' in view(), view()[-700:]
        press('Inicio')
        press('Descartar captura')
        assert 'Renovar e.firma' in view()
        assert not errors, errors
        assert not outside, outside
        assert 'Aplicación independiente.' in view()
        page.get_by_role('switch').first.click()
        page.wait_for_timeout(500)
        assert 'Sandbox' in view()
        press('Datos')
        select('Crear XML')
        press('Generar y verificar ejemplo firmado')
        page.get_by_role('button',name='Guardar XML',exact=True).wait_for(timeout=30000)
        with page.expect_download() as signed:
            press('Guardar XML')
        sample=ET.parse(signed.value.path()).getroot()
        assert signed.value.suggested_filename=='DEMO-firmado.xml'
        assert sample.get('Sello') and sample.get('Certificado')
        select('Revisar XML')
        press('Simular ambos sellos')
        for _ in range(120):
            if 'Simulación con dos certificados temporales' in view():
                break
            page.wait_for_timeout(250)
        assert view().count('Firma verificada')>=2,view()[-1400:]
        select('Cancelación')
        from pathlib import Path
        demo_folder=Path('build/browser-cancellation')
        demo_folder.mkdir(exist_ok=True)
        demo_certs=set()
        def download_demo(name,action,save):
            press(action)
            page.get_by_role('button',name=save,exact=True).wait_for(timeout=90000)
            with page.expect_download() as demo:
                press(save)
            assert demo.value.suggested_filename==name
            demo.value.save_as(demo_folder/name)
            xml=ET.parse(demo_folder/name).getroot()
            cert=xml.findtext('.//{http://www.w3.org/2000/09/xmldsig#}X509Certificate')
            assert cert and cert not in demo_certs
            demo_certs.add(cert)
            return xml
        for kind in ['cfdi','retenciones']:
            if kind=='retenciones':
                page.get_by_role('switch',name='Comprobantes de retenciones',exact=True).click()
                page.wait_for_timeout(450)
                assert 'Guardar cancelación de prueba' not in view()
            press('Usar folios ficticios')
            doc=download_demo(f'DEMO-cancelacion-{kind}.xml','Firmar cancelación de prueba','Guardar cancelación de prueba')
            assert doc.find('{*}Folios/{*}Folio').get('FolioSustitucion')==replacement
        select('Receptor')
        press('Usar respuestas ficticias')
        doc=download_demo('DEMO-respuesta-receptor.xml','Firmar respuesta de prueba','Guardar respuesta de prueba')
        assert [n.text for n in doc.findall('{*}Folios/{*}Respuesta')]==['Aceptacion','Rechazo']
        assert not errors,errors
        page.reload()
        page.locator('flt-semantics-placeholder').first.dispatch_event('click')
        page.wait_for_timeout(1200)
        assert 'Datos en producción' in view()
        assert not outside, outside
        print('OK production release, two deliveries, retention reconciliation and periods, all five VUCEM references, DIOT 54 columns, mass download, three sandbox XML signatures, cancellation receipt and replacement pair, unsigned receiver reply and export, guided draft with and without withholding, unsaved text and navigation')
    finally:
        browser.close()
        server.shutdown()

import 'package:xml/xml.dart';
import '../../../core/validators/rules.dart';

enum DownloadOperation {
 issued('Emitidos','SolicitaDescargaEmitidos'),
 received('Recibidos','SolicitaDescargaRecibidos'),
 uuid('Folio fiscal','SolicitaDescargaFolio'),
 check('Verificar solicitud','VerificaSolicitudDescarga'),
 fetch('Pedir paquete','PeticionDescargaMasivaTercerosEntrada');
 const DownloadOperation(this.label,this.tag);
 final String label,tag;
 bool get period=>this==issued||this==received;
}

const _service='http://DescargaMasivaTerceros.sat.gob.mx';
const _soap='http://schemas.xmlsoap.org/soap/envelope/';

String _date(String raw,bool end){
 final s=raw.trim();
 final match=RegExp(r'^(\d{4}-\d{2}-\d{2})(?:[ T](\d\d:\d\d:\d\d))?$').firstMatch(s);
 if(match==null) throw const FormatException('Usa AAAA-MM-DD y, opcionalmente, HH:MM:SS.');
 final iso='${match[1]}T${match[2]??(end?'23:59:59':'00:00:00')}';
 final parsed=DateTime.tryParse('${iso}Z');
 require(parsed!=null && parsed.year>0 && parsed.toIso8601String().startsWith(iso),'Revisa el día, mes y hora del periodo.');
 return iso;
}

class DownloadRequest {
 const DownloadRequest({required this.operation,required this.taxpayer,required this.withholding,this.start='',this.end='',this.filter='',this.id='',this.metadata=false,this.type=''});
 final DownloadOperation operation;
 final bool withholding,metadata;
 final String taxpayer,start,end,filter,id,type;

 String get endpoint {
   final prefix=withholding?'reten':'cfdi';
   final path=switch(operation){
    DownloadOperation.check=>'VerificaSolicitudDescargaService',
    DownloadOperation.fetch=>'DescargaMasivaService',
    _=>'SolicitaDescargaService',
   };
   final host=operation==DownloadOperation.fetch?'descargamasiva':'descargamasivasolicitud';
   return 'https://$prefix$host.clouda.sat.gob.mx/$path.svc';
 }
 String get action=>switch(operation){
  DownloadOperation.check=>'$_service/IVerificaSolicitudDescargaService/VerificaSolicitudDescarga',
  DownloadOperation.fetch=>'$_service/IDescargaMasivaTercerosService/Descargar',
  _=>'$_service/ISolicitaDescargaService/${operation.tag}',
 };
 String get fileName=>'borrador-${withholding?'retenciones':'cfdi'}-${operation.name}.xml';
 String build(){
   final rfc=taxpayer.trim().toUpperCase();
   require(validRfc(rfc),'Verifica el RFC del solicitante.');
   final attrs={'RfcSolicitante':rfc};
   final recipients=<String>[];
   if(operation.period){
     final first=_date(start,false),last=_date(end,true);
     require(first.compareTo(last)<=0,'La fecha inicial debe ser anterior o igual a la final.');
     attrs.addAll({'FechaInicial':first,'FechaFinal':last,'TipoSolicitud':metadata?'Metadata':'CFDI','EstadoComprobante':metadata?'Todos':'Vigente'});
     if(type.isNotEmpty){
       require(!withholding && {'I','E','T','P','N'}.contains(type),'Revisa el tipo de CFDI.');
       attrs['TipoComprobante']=type;
     }
     final other=filter.trim().toUpperCase();
     if(operation==DownloadOperation.issued){
       attrs['RfcEmisor']=rfc;
       if(other.isNotEmpty){
         recipients.addAll(other.split(RegExp(r'[,;\s]+')));
         require(recipients.length<=5 && recipients.every(validRfc) && recipients.toSet().length==recipients.length,'Indica hasta cinco RFC de receptores distintos.');
       }
     }else{
       attrs['RfcReceptor']=rfc;
       if(other.isNotEmpty){
         require(validRfc(other),'Indica un solo RFC de emisor para recibidos.');
         attrs['RfcEmisor']=other;
       }
     }
   }else if(operation==DownloadOperation.uuid){
     final key=id.trim().toUpperCase();
     require(RegExp(r'^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$').hasMatch(key),'Revisa el UUID.');
     attrs['Folio']=key;
   }else{
     require(RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id.trim()),'Revisa el identificador de la respuesta.');
     attrs[operation==DownloadOperation.check?'IdSolicitud':'IdPaquete']=id.trim();
   }
   final xml=XmlBuilder();
   xml.processing('xml','version="1.0" encoding="UTF-8"');
   xml.comment(' BORRADOR SIN FIRMA NI ENVÍO · ${withholding?'RETENCIONES':'CFDI'} ');
   xml.element('s:Envelope',attributes:{'xmlns:des':_service,'xmlns:s':_soap},nest:(){
     xml.element('s:Header');
     xml.element('s:Body',nest:(){
       xml.element('des:${operation.tag}',nest:(){
         xml.element(operation==DownloadOperation.fetch?'des:peticionDescarga':'des:solicitud',attributes:attrs,nest:(){
           if(recipients.isNotEmpty){
             xml.element('des:RfcReceptores',nest:(){
               for(final recipient in recipients){xml.element('des:RfcReceptor',nest:recipient);}
             });
           }
         });
       });
     });
   });
   return xml.buildDocument().toXmlString();
 }
}

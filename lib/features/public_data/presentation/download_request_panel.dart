import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import '../../../shared/components.dart';
import '../../../shared/capture_guard.dart';
import '../../../shared/task_model.dart';
import '../../certifica/data/files.dart' as files;
import '../domain/download_request.dart';
import '../domain/download_response.dart';

class _RequestModel extends TaskModel {
 String? xml;
 void reset(){
   error=null;
   xml=null;
   update();
 }
 Future<void> prepare(DownloadRequest value)=>perform(()async{
   xml=null;
   xml=value.build();
 });
 Future<void> save(String filename)=>perform(()=>files.save(filename,utf8.encode(xml!)));
}

class DownloadRequestPanel extends StatefulWidget {
 const DownloadRequestPanel(this.sandbox,this.receipt,{super.key});
 final bool sandbox;
 final DownloadResponse? receipt;
 @override
 State<DownloadRequestPanel> createState()=>_DownloadRequestPanelState();
}

class _DownloadRequestPanelState extends State<DownloadRequestPanel>{
 final vm=_RequestModel();
 final inputs=<String,TextEditingController>{};
 TextEditingController input(String id)=>inputs.putIfAbsent(id,()=>TextEditingController());
 DownloadOperation op=DownloadOperation.issued;
 bool retention=false,metadata=false;
 String type='';
 String get scope=>retention?'ret':'cfdi';
 String get fieldId=>'$scope-${op.name}';
 DownloadRequest get request=>DownloadRequest(operation:op,taxpayer:input('rfc').text,withholding:retention,metadata:metadata,
 type:retention?'':type,start:input('start').text,end:input('end').text,filter:op.period?input(fieldId).text:'',id:op.period?'':input(fieldId).text);
 @override
 void dispose(){
   vm.dispose();
   for(final c in inputs.values){c.dispose();}
   super.dispose();
 }
 void change(String name){
   CaptureScope.edit(context,input(name));
   vm.reset();
 }
 void fill(String name,String value){
   input(name).text=value;
   change(name);
 }
 Widget field(String name,String label,{String? hint})=>Padding(
   padding:const EdgeInsets.only(top:12),
   child:TextField(key:ValueKey(name),controller:input(name),autocorrect:false,enableSuggestions:false,enabled:!vm.busy,
    decoration:InputDecoration(labelText:label,hintText:hint,border:const OutlineInputBorder()),
    onChanged:(_)=>change(name)),
 );
 @override
 Widget build(BuildContext context)=>ListenableBuilder(listenable:vm,builder:(context,_){
   final receipt=widget.receipt;
   return ExpansionTile(
     maintainState:true,tilePadding:EdgeInsets.zero,childrenPadding:const EdgeInsets.only(bottom:20),
     expandedCrossAxisAlignment:CrossAxisAlignment.stretch,
     title:const Text('Preparar solicitud de descarga'),
     subtitle:const Text('Borrador XML local sin firma ni envío'),
     children:[
       const Hint('Usa el RFC del solicitante. Elige CFDI o retenciones antes de copiar identificadores. Un borrador no inicia una descarga ante el SAT.'),
       SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Servicio de retenciones'),value:retention,onChanged:vm.busy?null:(v){retention=v;vm.reset();}),
       DropdownButtonFormField<DownloadOperation>(
         isExpanded:true,initialValue:op,decoration:const InputDecoration(labelText:'Operación de descarga',border:OutlineInputBorder()),
         items:[for(final o in DownloadOperation.values) DropdownMenuItem(value:o,child:Text(o.label))],
         onChanged:vm.busy?null:(v){if(v!=null){op=v;vm.reset();}},
       ),
       field('rfc','RFC solicitante'),
       if(op.period)...[
         field('start','Desde',hint:'AAAA-MM-DD HH:MM:SS'),
         field('end','Hasta',hint:'AAAA-MM-DD HH:MM:SS'),
         const Text('Sin hora se incluyen días completos, de 00:00:00 a 23:59:59. Usa la hora del comprobante sin zona horaria.'),
         field(fieldId,op==DownloadOperation.issued?'RFC receptores (opcional)':'RFC emisor (opcional)',hint:op==DownloadOperation.issued?'Hasta cinco, separados por comas':null),
         SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Solo metadatos'),subtitle:Text(metadata?'Vigentes y cancelados':'XML vigentes'),value:metadata,onChanged:vm.busy?null:(v){metadata=v;vm.reset();}),
         if(!retention) DropdownButtonFormField<String>(
           isExpanded:true,initialValue:type,decoration:const InputDecoration(labelText:'Tipo de CFDI',border:OutlineInputBorder()),
           items:[for(final e in const {'':'Todos','I':'Ingreso','E':'Egreso','T':'Traslado','P':'Pago','N':'Nómina'}.entries) DropdownMenuItem(value:e.key,child:Text(e.value))],
           onChanged:vm.busy?null:(v){type=v??'';vm.reset();},
         ),
       ]else ...[
         field(fieldId,switch(op){DownloadOperation.uuid=>'UUID del comprobante',DownloadOperation.check=>'ID de solicitud',_=>'ID de paquete'}),
         if(op==DownloadOperation.check && receipt?.requestId!=null)
           TextButton(onPressed:vm.busy?null:()=>fill(fieldId,receipt!.requestId!),child:const Text('Usar ID de la respuesta')),
         if(op==DownloadOperation.fetch && receipt?.expected!=null)
           SizedBox(height:112,child:ListView.builder(itemCount:receipt!.ids.length,itemBuilder:(_,i)=>TextButton(
             onPressed:vm.busy?null:()=>fill(fieldId,receipt.ids[i]),child:Text('Usar paquete ${receipt.ids[i]}')))),
       ],
       if(widget.sandbox) TextButton(onPressed:vm.busy?null:(){
         fill('rfc','AAA010101AAA');
         if(op.period){fill('start','2025-01-01');fill('end','2025-01-31');}
         fill(fieldId,op.period?'BBB010101AAA':op==DownloadOperation.fetch?'DEMO-P01':'00000000-0000-4000-8000-000000000001');
       },child:const Text('Rellenar solicitud ficticia')),
       const SizedBox(height:12),
       FilledButton(onPressed:vm.busy?null:()=>vm.prepare(request),child:const Text('Preparar XML de descarga')),
       if(vm.error case final message?) Hint(message,error:true),
       if(vm.xml case final xml?) ...[
         const SizedBox(height:12),
         SelectableText('Servicio de referencia\n${request.endpoint}\nSOAPAction\n${request.action}'),
         SelectableText(xml,maxLines:7),
         OutlinedButton(onPressed:vm.busy?null:()=>vm.save('${widget.sandbox?'DEMO-':''}${request.fileName}'),child:const Text('Guardar solicitud sin firma')),
       ]
     ],
   );
 });
}

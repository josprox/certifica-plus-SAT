$ErrorActionPreference='Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$cp=(Resolve-Path '../App Java/app/src/main/resources').Path
$o=if(Get-Command openssl -ErrorAction SilentlyContinue){'openssl'}else{'C:/Program Files/Git/usr/bin/openssl.exe'}
function Invoke-CheckedTool { param($program)
 & $program @args
 if($LASTEXITCODE -ne 0){throw "Falló $program"}
}
New-Item -Force -ItemType Directory build/ref | Out-Null
Invoke-CheckedTool java -cp $cp tool/Referencia.java build/ref
Push-Location build/ref
try {
 foreach($name in 'java','moral'){
 $subject=if($name -eq 'java'){'/x500UniqueIdentifier=AAAA010101AA1/serialNumber=AAAA010101HDFBBB01/CN=PRUEBA'}else{'/x500UniqueIdentifier=AAA010101AA1 \/ AAAA010101AA1/serialNumber= \/ AAAA010101HDFBBB01/O=EMPRESA'}
 $params=@('-new','-x509','-key','java.key','-keyform','DER','-passin','pass:Prueba123!','-subj',$subject,'-addext','keyUsage=digitalSignature,nonRepudiation,keyEncipherment,dataEncipherment,keyAgreement','-outform','DER','-out',"$name.cer")
 if($name -eq 'moral'){
 $params+=@('-not_before',[DateTime]::UtcNow.AddYears(-2).ToString('yyyyMMddHHmmssZ'),'-not_after',[DateTime]::UtcNow.AddDays(-2).ToString('yyyyMMddHHmmssZ'))
 }else{$params+=@('-days','3')}
 Invoke-CheckedTool $o req @params
 }
} finally {Pop-Location}
Invoke-CheckedTool java -cp $cp tool/Sobre.java build/ref java.key
Invoke-CheckedTool dart tool/compare.dart
Invoke-CheckedTool java -cp $cp tool/Sobre.java build/ref dart.key
Invoke-CheckedTool dart tool/flows.dart
Push-Location build/ref
try {
 foreach($name in 'java','renovar','moral','sellos'){
 $ext=if($name -eq 'sellos'){'sdg'}else{'ren'}
 $target=if($name -eq 'sellos'){'sellos.zip'}else{"$name-inner.req"}
 Invoke-CheckedTool $o cms -verify -binary -inform DER -in "$name.$ext" -noverify -out $target
 }
 Expand-Archive -Path sellos.zip -DestinationPath . -Force
 foreach($name in 'alta','satId','renovar','moral','CENTRO','NORTE'){
 $req=switch($name){'alta'{'alta.req'} 'satId'{'satId.req'} 'renovar'{'renovar-inner.req'} 'moral'{'moral-inner.req'} default{(Get-ChildItem "CSD_${name}_*s.req" | Sort-Object LastWriteTime -Descending | Select-Object -First 1).Name}}
 Invoke-CheckedTool $o req -inform DER -in $req -verify -noout -subject
 Invoke-CheckedTool $o req -inform DER -in $req -pubkey -noout -out csr.pem
 Invoke-CheckedTool $o pkey -inform DER -in "$name.key" -passin 'pass:Prueba123!' -pubout -out public.pem
 if((Get-FileHash public.pem).Hash -ne (Get-FileHash csr.pem).Hash){throw "Llave incorrecta $name"}
 }
} finally {Pop-Location}


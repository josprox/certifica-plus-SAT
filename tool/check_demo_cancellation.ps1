param([switch]$Browser)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Security.Cryptography.Xml
if (!$Browser) {
    dart tool/check_demo_cancellation.dart
    if ($LASTEXITCODE) {throw 'Dart failed'}
}
$folder=if($Browser){'build/browser-cancellation'}else{'build'}
$ds='http://www.w3.org/2000/09/xmldsig#'
$keys=@()
foreach ($kind in 'cancelacion-cfdi','cancelacion-retenciones','respuesta-receptor') {
    $xml=[xml]::new()
    $xml.PreserveWhitespace=$true
    $xml.XmlResolver=$null
    $xml.Load((Resolve-Path -LiteralPath "$folder/DEMO-$kind.xml").Path)
    $signatures=$xml.GetElementsByTagName('Signature',$ds)
    if($signatures.Count -ne 1){throw 'Expected one signature'}
    $ref=[xml]::new()
    $ref.XmlResolver=$null
    $fixtures='../python-satcfdi/tests'
    if ($kind -eq 'respuesta-receptor') {
        $sample=Get-Content -Raw -LiteralPath "$fixtures/test_pac_swsapien/test_accept_reject.json" | ConvertFrom-Json -AsHashtable
        $raw=$sample.files[0][1][1]
        $ref.LoadXml($raw.Substring(2,$raw.Length-3))
    } else {
        $name=if ($kind -eq 'cancelacion-retenciones') {'cancelacionretencion'} else {'cancelacion'}
        $ref.Load((Resolve-Path -LiteralPath "$fixtures/test_create_cancelacion/$name.xml").Path)
    }
    function Get-SignatureProfile([System.Xml.XmlElement]$element){
        foreach($node in $element.SelectNodes('descendant-or-self::*')){
            $attrs=foreach ($attr in $node.Attributes){
                if($attr.NamespaceURI -ne 'http://www.w3.org/2000/xmlns/'){
                    "$($attr.Name)=$($attr.Value)"
                }
            }
            "$($node.ParentNode.LocalName)/{$($node.NamespaceURI)}$($node.LocalName) $($attrs -join ',')"
        }
    }
    $profile=Get-SignatureProfile $signatures[0]
    $expected=Get-SignatureProfile ($ref.GetElementsByTagName('Signature',$ds)[0])
    if(($profile -join '|') -cne ($expected -join '|')){throw "Profile differs from satcfdi for $kind"}
    $signature=[System.Security.Cryptography.Xml.SignedXml]::new($xml)
    $signature.LoadXml($signatures[0])
    $certificate=[System.Security.Cryptography.X509Certificates.X509Certificate2]::new([Convert]::FromBase64String($xml.GetElementsByTagName('X509Certificate',$ds)[0].InnerText))
    if ($certificate.Subject -ne 'CN=DEMO LOCAL SIN VALIDEZ FISCAL' -or $keys -contains $certificate.Thumbprint){throw 'Invalid demo certificate'}
    $keys+=$certificate.Thumbprint
    if(!$signature.CheckSignature($certificate,$true)){throw "Verification failed for $kind"}
    if ($kind -eq 'respuesta-receptor') {
        $xml.GetElementsByTagName('UUID')[0].InnerText='00000000-0000-4000-8000-000000000099'
    } else {
        $xml.GetElementsByTagName('Folio')[0].SetAttribute('UUID','00000000-0000-4000-8000-000000000099')
    }
    $changed=[System.Security.Cryptography.Xml.SignedXml]::new($xml)
    $changed.LoadXml($signatures[0])
    if($changed.CheckSignature($certificate,$true)){throw "Altered file accepted for $kind"}
    Write-Output "$kind OK, altered XML rejected"
}

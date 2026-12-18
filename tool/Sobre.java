import java.io.*;
import java.nio.file.*;
class Sobre {
  public static void main(String[] args) throws Exception {
    Path dir=Path.of(args[0]);
    java.security.Security.addProvider((java.security.Provider)Class.forName("org.bouncycastle.jce.provider.BouncyCastleProvider").getConstructor().newInstance());
    var cert=Class.forName("mx.a.a.a.a.a");
    var key=Class.forName("mx.a.a.a.a.c");
    var x=cert.getConstructor().newInstance();
    var k=key.getConstructor().newInstance();
    try(var cer=Files.newInputStream(dir.resolve("java.cer"));
        var priv=Files.newInputStream(dir.resolve(args[1]));
        var req=Files.newInputStream(dir.resolve("java.req"));
        var out=Files.newOutputStream(dir.resolve("java.ren"))){
      cert.getMethod("a",int.class,InputStream.class).invoke(x,1,cer);
      key.getMethod("a",InputStream.class,byte[].class).invoke(k,priv,"Prueba123!".getBytes());
      Class.forName("mx.a.a.a.b").getMethod("a",cert,key,InputStream.class,OutputStream.class).invoke(null,x,k,req,out);
    }
    var seals=Class.forName("mx.a.a.a.i");
    var requests=new java.util.HashMap<String,InputStream>();
    for(String branch:new String[]{"Centro","Norte","Sur"}){
      requests.put(branch+".req", new ByteArrayInputStream(Files.readAllBytes(dir.resolve("sello.req"))));
    }
    try(var out=Files.newOutputStream(dir.resolve("java.sdg"))){
      seals.getMethod("a",cert,key,java.util.HashMap.class,OutputStream.class)
        .invoke(seals.getConstructor().newInstance(),x,k,requests,out);
    }
  }
}

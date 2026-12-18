import java.io.*;
import java.nio.file.*;
class Referencia {
  static Class<?> type(String name) throws Exception {return Class.forName("mx.a.a.a."+name);}
  public static void main(String[] args) throws Exception {
    Path dir=Path.of(args[0]);
    var c=type("c");
    var a=type("a");
    var pair=c.getConstructor().newInstance();
    var data=a.getConstructor().newInstance();
    byte[] seed=new byte[2048];
    new java.security.SecureRandom().nextBytes(seed);
    c.getMethod("a",byte[].class).invoke(pair,seed);
    a.getMethod("a",String.class).invoke(data,"AAAA010101AA1");
    a.getMethod("b",String.class).invoke(data,"AAAA010101HDFBBB01");
    a.getMethod("f",String.class).invoke(data,"demo@example.org");
    var d=type("d");
    try(var out=Files.newOutputStream(dir.resolve("java.key"))){
      d.getMethod("a",c,String.class,OutputStream.class).invoke(d.getConstructor(int.class).newInstance(1),pair,"Prueba123!",out);
    }
    for(String name:new String[]{"g","h"}){
      if(name.equals("h")){
        a.getMethod("c",String.class).invoke(data,"AAAA010101AA1");
        a.getMethod("d",String.class).invoke(data,"PRUEBA");
        a.getMethod("e",String.class).invoke(data,"Centro");
      }
      try(var out=Files.newOutputStream(dir.resolve(name.equals("g")?"java.req":"sello.req"))){
        type(name).getMethod("a",c,a,OutputStream.class).invoke(type(name).getConstructor().newInstance(),pair,data,out);
      }
    }
  }
}

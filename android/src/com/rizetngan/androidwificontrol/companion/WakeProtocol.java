package com.rizetngan.androidwificontrol.companion;
import java.math.BigInteger;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.spec.RSAPublicKeySpec;
import java.util.*;
final class WakeProtocol {
 static final int PORT=41753, MAX_PACKET=768;
 static final long SKEW_MS=30000L;
 static boolean id(String s){return s!=null&&s.matches("[0-9a-f]{32}");}
 static byte[] canonical64(String s,int max) {
  if(s==null||s.length()>((max+2)/3)*4||!s.matches("[A-Za-z0-9+/]+={0,2}"))return null;
  try{byte[] b=Base64.getDecoder().decode(s);return b.length<=max&&Base64.getEncoder().encodeToString(b).equals(s)?b:null;}catch(IllegalArgumentException e){return null;}
 }
 static PublicKey key(String mod,String exp){
  try{
   byte[] m=canonical64(mod,256),e=canonical64(exp,4);
   if(m==null||m.length!=256||e==null||e.length==0||m[0]==0||e[0]==0)return null;
   BigInteger n=new BigInteger(1,m),x=new BigInteger(1,e);
   if(n.bitLength()!=2048||!n.testBit(0)||x.compareTo(BigInteger.valueOf(65537))<0||!x.testBit(0))return null;
   return KeyFactory.getInstance("RSA").generatePublic(new RSAPublicKeySpec(n,x));
  }catch(GeneralSecurityException ex){return null;}
 }
 static final class Message {
  final String device,session,action,nonce;final long issued;
  Message(String[] p,long t){device=p[1];session=p[2];action=p[3];issued=t;nonce=p[5];}
 }
 static Message verify(byte[] bytes,int length,String device,PublicKey key,long now){
  if(key==null||!id(device)||length<1||length>MAX_PACKET||length>bytes.length)return null;
  for(int i=0;i<length;i++)if(bytes[i]<32||bytes[i]>126)return null;
  String text=new String(bytes,0,length,StandardCharsets.US_ASCII);String[] p=text.split("\\|",-1);
  if(p.length!=7||!p[0].equals("AWIC1")||!device.equals(p[1])||!id(p[2])||!id(p[5])
   ||!(p[3].equals("WAKE")||p[3].equals("RENEW")||p[3].equals("END"))||!p[4].matches("[1-9][0-9]{9,13}"))return null;
  try{
   long t=Long.parseLong(p[4]);if(t<now-SKEW_MS||t>now+SKEW_MS)return null;
   byte[] sig=canonical64(p[6],256);if(sig==null||sig.length!=256)return null;
   Signature verifier=Signature.getInstance("SHA256withRSA");verifier.initVerify(key);verifier.update(text.substring(0,text.lastIndexOf('|')).getBytes(StandardCharsets.US_ASCII));
   return verifier.verify(sig)?new Message(p,t):null;
  }catch(GeneralSecurityException|NumberFormatException e){return null;}
 }
 static InetAddress directedBroadcast(InetAddress local,int prefix){
  if(!(local instanceof Inet4Address)||prefix<8||prefix>30||(!local.isSiteLocalAddress()&&!local.isLinkLocalAddress()))return null;
  try{byte[] b=local.getAddress();int x=0;for(byte v:b)x=(x<<8)|(v&255);int y=x|~(-1<<(32-prefix));return InetAddress.getByAddress(new byte[]{(byte)(y>>>24),(byte)(y>>>16),(byte)(y>>>8),(byte)y});}
  catch(UnknownHostException e){return null;}
 }
 static boolean localPeer(InetAddress peer,InetAddress local,int prefix){
  if(!(peer instanceof Inet4Address)||!(local instanceof Inet4Address)||prefix<8||prefix>30||peer.equals(local)||peer.isLoopbackAddress()||peer.isMulticastAddress()||peer.isAnyLocalAddress())return false;
  byte[] a=peer.getAddress(),b=local.getAddress();
  int x=0,y=0;for(int i=0;i<4;i++){x=(x<<8)|(a[i]&255);y=(y<<8)|(b[i]&255);}
  // Only RFC1918 private Wi-Fi segments or IPv4 link-local. No public-facing listener.
  if(!local.isSiteLocalAddress()&&!local.isLinkLocalAddress())return false;
  int mask=-1<<(32-prefix),host=x&~mask;
  return (x&mask)==(y&mask)&&host!=0&&host!=~mask;
 }
}

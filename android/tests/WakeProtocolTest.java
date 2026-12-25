package com.rizetngan.androidwificontrol.companion;
import java.security.*;
import java.security.interfaces.RSAPublicKey;
import java.nio.charset.StandardCharsets;
import java.net.InetAddress;
import java.util.*;
public class WakeProtocolTest{
 static final String D="11111111111111111111111111111111", S="22222222222222222222222222222222", N="33333333333333333333333333333333";
 static void ok(boolean b){if(!b)throw new AssertionError();}
 static byte[] sign(PrivateKey k,String device,String session,String action,long t,String nonce)throws Exception{
  String raw="AWIC1|"+device+"|"+session+"|"+action+"|"+t+"|"+nonce;
  Signature s=Signature.getInstance("SHA256withRSA");s.initSign(k);s.update(raw.getBytes(StandardCharsets.US_ASCII));
  return (raw+"|"+Base64.getEncoder().encodeToString(s.sign())).getBytes(StandardCharsets.US_ASCII);
 }
 static byte[] unsigned(java.math.BigInteger i){byte[] b=i.toByteArray();return b[0]==0?Arrays.copyOfRange(b,1,b.length):b;}
 public static void main(String[] z)throws Exception{
  long now=System.currentTimeMillis();KeyPairGenerator g=KeyPairGenerator.getInstance("RSA");g.initialize(2048);KeyPair pair=g.generateKeyPair();RSAPublicKey publicKey=(RSAPublicKey)pair.getPublic();
  PublicKey pub=WakeProtocol.key(Base64.getEncoder().encodeToString(unsigned(publicKey.getModulus())),Base64.getEncoder().encodeToString(unsigned(publicKey.getPublicExponent())));ok(pub!=null);
  byte[] valid=sign(pair.getPrivate(),D,S,"WAKE",now,N);
  WakeProtocol.Message m=WakeProtocol.verify(valid,valid.length,D,pub,now);ok(m!=null);
  ok(WakeProtocol.verify(valid,valid.length,D,pub,now+30001)==null);
  ok(WakeProtocol.verify(valid,valid.length,S,pub,now)==null);
  valid[50]='x';ok(WakeProtocol.verify(valid,valid.length,D,pub,now)==null);
  ok(WakeProtocol.localPeer(InetAddress.getByName("192.168.1.33"),InetAddress.getByName("192.168.1.44"),24));
  ok(!WakeProtocol.localPeer(InetAddress.getByName("192.168.2.33"),InetAddress.getByName("192.168.1.44"),24));
  ok(!WakeProtocol.localPeer(InetAddress.getByName("8.8.8.8"),InetAddress.getByName("8.8.8.9"),24));
  WakeLease lease=new WakeLease();ok(lease.accept(m,0));ok(lease.active());ok(lease.accept(m,100));ok(lease.deadline()==180000);
  WakeProtocol.Message renew=new WakeProtocol.Message(new String[]{"AWIC1",D,S,"RENEW","1",N,""},now);
  WakeProtocol.Message end=new WakeProtocol.Message(new String[]{"AWIC1",D,S,"END","1",N,""},now);
  ok(lease.accept(renew,60000));ok(lease.deadline()==240000);
  ok(lease.accept(end,70000));ok(lease.deadline()==250000&&lease.grace());
  ok(!lease.accept(renew,80000)&&!lease.accept(end,81000)&&!lease.accept(m,82000));
  WakeProtocol.Message newWake=new WakeProtocol.Message(new String[]{"AWIC1",D,N,"WAKE","1",N,""},now);ok(lease.accept(newWake,83000));
  ok(!lease.accept(m,84000));ok(lease.expire(263000));ok(!lease.accept(newWake,264000));ok(lease.accept(newWake,864000));
  ok(WakeProtocol.directedBroadcast(InetAddress.getByName("192.168.1.44"),24).getHostAddress().equals("192.168.1.255"));
  ok(WakeLease.canArmAfterNetworkLoss(true,true,false));
  ok(!WakeLease.canArmAfterNetworkLoss(false,true,false));
  ok(!WakeLease.canArmAfterNetworkLoss(true,false,false));
  ok(!WakeLease.canArmAfterNetworkLoss(true,true,true));
  System.out.println("PASS RSA enrollment key, signed protocol, timestamp/device/tamper rejection, local subnet, lease renew/END/expiry/closed session");
 }
}

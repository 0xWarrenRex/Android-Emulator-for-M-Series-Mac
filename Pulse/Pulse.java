package local.orbit.pulse;
import android.app.Activity;
import android.os.Bundle;
import android.graphics.*;
import android.view.*;
import java.util.*;
public class Pulse extends Activity {
 public void onCreate(Bundle b){super.onCreate(b);getWindow().getDecorView().setSystemUiVisibility(5894);setContentView(new Arena());}
 class Orb {
  float x,y,dx,dy;
  Orb(float a,float b,float u,float v){x=a;y=b;dx=u;dy=v;}
  float dist(float a,float b){return (float)Math.hypot(x-a,y-b);}
 }
 class Arena extends View {
  Paint p=new Paint(3);
  ArrayList<Orb> foes=new ArrayList<>(),shots=new ArrayList<>();
  float x=640,y=345,dx,dy,spawn,fire,inv;
  int axis=-1,trigger=-1,score,hp=3;
  int aqua=0xff60ffe1,red=0xffff536f,white=0xffe3ebff;
  long last;
  boolean playing=false;
  Arena(){super(Pulse.this);}
  void reset(){hp=3;score=0;foes.clear();shots.clear();x=640;y=345;spawn=fire=inv=0;playing=true;}
  public boolean onTouchEvent(MotionEvent e){
   int a=e.getActionMasked(),i=e.getActionIndex(),id=e.getPointerId(i);
   if(a==0||a==5){
    if(!playing)reset();
    if(e.getX(i)<getWidth()/2)axis=id;else trigger=id;
   }
   if(a==1||a==6||a==3){
    if(axis==id||a==3){axis=-1;dx=dy=0;}
    if(trigger==id||a==3)trigger=-1;
   }
   int n=e.findPointerIndex(axis);
   if(axis>=0&&n>=0){
    dx=e.getX(n)*1280/getWidth()-218;dy=e.getY(n)*720/getHeight()-526;
    float l=Math.max(80,(float)Math.hypot(dx,dy));dx/=l;dy/=l;
   }
   return true;
  }
  void circle(Canvas c,float a,float b,float r,int col){p.setColor(col);c.drawCircle(a,b,r,p);}
  void label(Canvas c,String s,float a,float b,float size,int col){p.setColor(col);p.setTextSize(size);p.setTextAlign(Paint.Align.CENTER);c.drawText(s,a,b,p);}
  void step(float dt){
   x=Math.min(1240,Math.max(40,x+dx*350*dt));y=Math.min(680,Math.max(76,y+dy*350*dt));
   spawn-=dt;fire-=dt;inv-=dt;
   if(spawn<=0&&foes.size()<35){
    double angle=Math.random()*6.283;
    foes.add(new Orb(640+770*(float)Math.cos(angle),360+450*(float)Math.sin(angle),0,0));
    spawn=Math.max(.28f,1.0f-score*.016f);
   }
   Orb near=null;float dist=9999;
   for(int i=foes.size()-1;i>=0;i--){
    Orb o=foes.get(i);float d=Math.max(1,o.dist(x,y));
    if(d<38){foes.remove(i);if(inv<=0){hp--;inv=1;if(hp==0){playing=false;axis=trigger=-1;dx=dy=0;return;}}continue;}
    float speed=Math.min(260,105+score*3);
    o.x+=(x-o.x)/d*dt*speed;o.y+=(y-o.y)/d*dt*speed;
    if(d<dist){near=o;dist=d;}
   }
   if(trigger>=0&&fire<=0){
    shots.add(new Orb(x,y,near==null?840:840*(near.x-x)/dist,near==null?0:840*(near.y-y)/dist));fire=.135f;
   }
   for(int i=shots.size()-1;i>=0;i--){
    Orb o=shots.get(i);o.x+=o.dx*dt;o.y+=o.dy*dt;
    if(o.x<0||o.x>1280||o.y<0||o.y>720){shots.remove(i);continue;}
    for(int j=foes.size()-1;j>=0;j--)if(foes.get(j).dist(o.x,o.y)<28){foes.remove(j);shots.remove(i);score++;break;}
   }
  }
  protected void onDraw(Canvas c){
   long now=System.nanoTime();float dt=Math.min(.04f,(now-last)/1e9f);last=now;
   if(playing)step(dt);
   c.scale(getWidth()/1280f,getHeight()/720f);c.drawColor(0xff080f22);
   p.setColor(0xff15273c);p.setStrokeWidth(2);
   for(int i=0;i<=32;i++){c.drawLine(i*40,0,i*40,720,p);c.drawLine(0,i*40,1280,i*40,p);}
   label(c,"PULSE    /    15",135,53,27,aqua);label(c,"SCORE   "+score,640,53,30,white);
   for(int i=0;i<3;i++)circle(c,1100+i*38,42,11,i<hp?red:0xff343745);
   for(Orb o:foes){circle(c,o.x,o.y,30,0x40ff4766);circle(c,o.x,o.y,18,red);circle(c,o.x,o.y,9,0xff651833);}
   for(Orb o:shots){circle(c,o.x,o.y,17,0x444affe0);circle(c,o.x,o.y,7,white);}
   circle(c,x,y,39,0x384affea);circle(c,x,y,24,inv>0?red:aqua);circle(c,x,y,14,0xff132642);
   circle(c,218,526,98,0x403e9dfb);circle(c,218+dx*68,526+dy*68,39,0x998cbaff);
   circle(c,1075,526,87,trigger>=0?0xb6ff5070:0x55ff5070);label(c,"开火",1075,537,29,white);
   if(!playing){
    p.setColor(0xee101d37);c.drawRoundRect(290,169,990,480,42,42,p);
    label(c,hp==0?"防守结束   "+score:"霓 虹 哨 站",640,283,58,aqua);
    label(c,"WASD 移动   ·   按住 J 自动瞄准射击",640,357,32,white);
    label(c,"按 J 或点击开始",640,419,26,0xff9aafd4);
   }
   if(playing)postInvalidateOnAnimation();
  }
  public boolean dispatchTouchEvent(MotionEvent e){boolean r=super.dispatchTouchEvent(e);invalidate();return r;}
 }
}

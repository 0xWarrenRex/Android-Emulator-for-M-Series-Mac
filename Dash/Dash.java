package local.orbit.dash;
import android.app.Activity;
import android.os.Bundle;
import android.graphics.*;
import android.view.*;
public class Dash extends Activity {
 public void onCreate(Bundle b){
  super.onCreate(b);
  getWindow().getDecorView().setSystemUiVisibility(5894);
  setContentView(new Track());
 }
 class Track extends View {
  Paint p=new Paint(3);
  int lane=1, gate=0, score=0, state=0, best=getPreferences(0).getInt("best",0);
  float d=0, pos=1;
  long last;
  final int mint=0xff65ffdb, pink=0xffff557b;
  Track(){super(Dash.this);setFocusableInTouchMode(true);requestFocus();}
  void move(int dir){
   if(state!=1){score=0;lane=1;pos=1;gate=0;d=0;state=1;}
   else lane=Math.max(0,Math.min(2,lane+dir));
   invalidate();
  }
  public boolean onTouchEvent(MotionEvent e){
   if(e.getAction()==0)move(e.getX()<getWidth()/2?-1:1);
   return true;
  }
  public boolean onKeyDown(int k,KeyEvent e){
   if(k==29||k==21||k==32||k==22||k==62||k==66){
    if(e.getRepeatCount()==0)move(k==29||k==21?-1:k==32||k==22?1:0);
    return true;
   }
   return super.onKeyDown(k,e);
  }
  void label(Canvas c,String s,float x,float y,float size,int col){
   p.setTextSize(size);p.setTextAlign(Paint.Align.CENTER);p.setColor(col);c.drawText(s,x,y,p);
  }
  protected void onDraw(Canvas c){
   long now=System.nanoTime();
   float dt=Math.min(.05f,(now-last)/1e9f);last=now;
   if(state==1){
    pos+=(lane-pos)*Math.min(1,dt*23);
    float old=d;d+=dt*Math.min(1.65f,.67f+.035f*score);
    if(old<.86f&&d>=.86f){
     if(lane==gate){state=2;best=Math.max(best,score);getPreferences(0).edit().putInt("best",best).apply();}
     else score++;
    }
    if(d>1){d-=1;gate=(gate+1+(int)(Math.random()*2))%3;}
   }
   c.drawColor(0xff090e22);
   c.scale(getWidth()/1280f,getHeight()/720f);
   for(int i=0;i<150;i++){p.setColor(0xff496588);c.drawCircle(i*193%1280,(i*79+d*80)%720,i%3+1,p);}
   p.setColor(0xff192544);c.drawRoundRect(310,0,970,720,25,25,p);
   for(int i=0;i<4;i++)for(int j=-1;j<10;j++){
    p.setColor(0xff456293);float y=j*80+(d*640)%80;
    c.drawRect(309+220*i,y,312+220*i,y+42,p);
   }
   float x=420+220*gate,y=50+d*640;
   p.setColor(pink);c.drawRoundRect(x-90,y-22,x+90,y+22,16,16,p);
   x=420+220*pos;
   Path ship=new Path();ship.moveTo(x,550);ship.lineTo(x+46,646);ship.lineTo(x,627);ship.lineTo(x-46,646);ship.close();
   p.setColor(mint);c.drawPath(ship,p);
   label(c,"ORBIT   /   15",150,87,27,mint);label(c,""+score,150,192,86,-1);
   label(c,"BEST   "+best,1120,87,28,-1);
   label(c,"‹   A",150,605,50,mint);label(c,"D   ›",1120,605,50,mint);
   if(state!=1){
    p.setColor(0xef0b132a);c.drawRoundRect(226,185,1054,485,38,38,p);
    label(c,state==0?"星 轨 冲 刺":"本次得分   "+score,640,297,64,-1);
    label(c,"点击左右半屏或按 A / D 换道，避开红色路障",640,361,28,0xffb9c8e7);
    label(c,state==0?"点击开始":"点击再来一次",640,435,32,mint);
   }
   postInvalidateOnAnimation();
  }
 }
}

package local.orbit.catalog;
import android.app.*;
import android.content.*;
import android.content.pm.*;
import android.graphics.*;
import android.graphics.drawable.*;
import android.os.*;
import android.view.*;
import android.widget.*;
import java.util.*;
import java.text.SimpleDateFormat;
public class Desk extends Activity {
 LinearLayout root;
 GridLayout grid;
 ScrollView scroll;
 float density;
 int cols;
 final int teal=0xff8bfbe0;
 boolean active;
 BroadcastReceiver receiver=new BroadcastReceiver(){public void onReceive(Context c,Intent i){if(active)reload();}};
 int dp(float n){return Math.round(n*density);}
 TextView text(String s,float size,int color){
  TextView t=new TextView(this); t.setText(s);t.setTextSize(size);t.setTextColor(color);
  t.setGravity(Gravity.CENTER);return t;
 }
 GradientDrawable bg(int color,int radius){
  GradientDrawable d=new GradientDrawable();d.setCornerRadius(dp(radius));d.setColor(color);return d;
 }
 class Sky extends View {
  Sky(){super(Desk.this);}
  protected void onDraw(Canvas c){
   float w=getWidth(),h=getHeight();
   Paint p=new Paint(3);
   p.setShader(new LinearGradient(0,0,w,h,new int[]{0xff071b33,0xff163350,0xff11142e},null,Shader.TileMode.CLAMP));c.drawPaint(p);
   p.setShader(new RadialGradient(w*.9f,0,w*.8f,0x905a44bd,0x005132ae,Shader.TileMode.CLAMP));c.drawPaint(p);
   for(int i=0;i<36;i++){
    Path a=new Path();float v=i*h*.011f;
    a.moveTo(0,h*.42f+v);a.cubicTo(w*.36f,h*1.25f-v*.5f,w*.67f,h*.11f+v*1.7f,w,h*.38f+v);
    p.setShader(null);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(dp(1));p.setColor(0x1659eadc);c.drawPath(a,p);
   }
  }
 }
 public void onCreate(Bundle b){
  super.onCreate(b);
  density=getResources().getDisplayMetrics().density;
  cols=Math.min(8,Math.max(3,getResources().getConfiguration().screenWidthDp/118));
  FrameLayout frame=new FrameLayout(this);frame.addView(new Sky());
  root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);
  root.setPadding(dp(18),dp(6),dp(18),dp(6));frame.addView(root);
  frame.setOnApplyWindowInsetsListener((v,in)->{Insets i=in.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());root.setPadding(dp(18)+i.left,dp(6)+i.top,dp(18)+i.right,dp(6)+i.bottom);return in;});
  LinearLayout head=new LinearLayout(this);head.setGravity(Gravity.CENTER_VERTICAL);head.setPadding(dp(16),0,dp(16),0);
  TextClock clock=new TextClock(this);clock.setFormat12Hour("HH:mm");clock.setFormat24Hour("HH:mm");clock.setTextSize(32);clock.setTextColor(Color.WHITE);
  head.addView(clock);
  TextView date=text(new SimpleDateFormat("M月d日  EEEE",Locale.CHINA).format(new Date()),14,0xffc6d8ea);
  date.setPadding(dp(14),0,0,0);date.setGravity(Gravity.CENTER_VERTICAL);
  head.addView(date,new LinearLayout.LayoutParams(0,-1,1));
  TextView badge=text(cols>4?"Orbit   /   Android 15":"Orbit",14,teal);head.addView(badge);
  root.addView(head,new LinearLayout.LayoutParams(-1,dp(68)));
  scroll=new ScrollView(this);grid=new GridLayout(this);grid.setColumnCount(cols);scroll.addView(grid);
  root.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
  LinearLayout dock=new LinearLayout(this);dock.setGravity(Gravity.CENTER);
  root.addView(dock,new LinearLayout.LayoutParams(-1,dp(65)));dock.setTag("dock");
  setContentView(frame);
  IntentFilter f=new IntentFilter();f.addAction(Intent.ACTION_PACKAGE_ADDED);f.addAction(Intent.ACTION_PACKAGE_REMOVED);f.addAction(Intent.ACTION_PACKAGE_CHANGED);f.addDataScheme("package");
  registerReceiver(receiver,f,Context.RECEIVER_EXPORTED);
 }
 protected void onNewIntent(Intent i){super.onNewIntent(i);scroll.smoothScrollTo(0,0);}
 protected void onResume(){super.onResume();active=true;reload();}
 protected void onPause(){active=false;super.onPause();}
 protected void onDestroy(){unregisterReceiver(receiver);super.onDestroy();}
 public void onBackPressed(){scroll.smoothScrollTo(0,0);}
 String name(ResolveInfo r){
  String pkg=r.activityInfo.packageName;
  switch(pkg){
   case "com.google.android.deskclock":return "时钟";
   case "com.android.settings":return "设置";
   case "com.android.camera2":return "相机";
   case "com.android.vending":return "Play 商店";
   case "com.google.android.documentsui":return "文件";
   case "com.google.android.calendar":return "日历";
   case "com.google.android.apps.photos":return "相册";
   case "com.google.android.contacts":return "联系人";
   case "com.google.android.dialer":return "电话";
   case "com.google.android.apps.messaging":return "信息";
   case "com.google.android.apps.maps":return "地图";
   default:return r.loadLabel(getPackageManager()).toString();
  }
 }
 void open(ResolveInfo r){
  try{
   startActivity(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setClassName(r.activityInfo.packageName,r.activityInfo.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK|Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED));
  }catch(Exception e){Toast.makeText(this,"应用无法启动",Toast.LENGTH_SHORT).show();}
 }
 View icon(ResolveInfo r,boolean small){
  String pkg=r.activityInfo.packageName;
  LinearLayout cell=new LinearLayout(this);cell.setGravity(Gravity.CENTER);cell.setOrientation(LinearLayout.VERTICAL);
  int sz=dp(small?42:54);
  if(pkg.equals("local.orbit.pulse")||pkg.equals("local.orbit.dash")){
   boolean pulse=pkg.endsWith("pulse");TextView mark=text(pulse?"◎":"➤",30,Color.WHITE);
   mark.setBackground(bg(pulse?0xff068a88:0xff7153cd,17));cell.addView(mark,sz,sz);
  }else{
   ImageView image=new ImageView(this); image.setImageDrawable(r.loadIcon(getPackageManager()));cell.addView(image,sz,sz);
  }
  if(!small){TextView label=text(name(r),13,Color.WHITE);label.setSingleLine();label.setEllipsize(android.text.TextUtils.TruncateAt.END);label.setPadding(dp(4),dp(6),dp(4),0);cell.addView(label,new LinearLayout.LayoutParams(-1,-2));}
  cell.setContentDescription(name(r));cell.setOnClickListener(v->open(r));
  cell.setOnLongClickListener(v->{startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.parse("package:"+pkg)));return true;});
  cell.setOnTouchListener((v,e)->{v.setAlpha(e.getAction()==0?.6f:1f);return false;});return cell;
 }
 void reload(){
  grid.removeAllViews();
  LinearLayout dock=root.findViewWithTag("dock");dock.removeAllViews();
  LinearLayout tray=new LinearLayout(this);tray.setGravity(Gravity.CENTER);tray.setBackground(bg(0x66101c35,28));tray.setPadding(dp(8),0,dp(8),0);
  dock.addView(tray,-2,dp(58));
  List<ResolveInfo> items=getPackageManager().queryIntentActivities(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),0);
  items.sort((a,b)->{
   int x=a.activityInfo.applicationInfo.flags&1,y=b.activityInfo.applicationInfo.flags&1;
   if(x!=y)return x-y;return name(a).compareToIgnoreCase(name(b));
  });
  int n=0;
  for(ResolveInfo r:items){
   if(!r.activityInfo.exported)continue;
   GridLayout.LayoutParams params=new GridLayout.LayoutParams(GridLayout.spec(n/cols),GridLayout.spec(n%cols,1f));
   params.width=0;params.height=dp(105);grid.addView(icon(r,false),params);n++;
  }
  for(String k:new String[]{"com.android.chrome","com.google.android.documentsui","com.android.vending","com.google.android.deskclock","com.android.settings"}){
   for(ResolveInfo r:items)if(k.equals(r.activityInfo.packageName)){tray.addView(icon(r,true),dp(60),dp(55));break;}
  }
 }
}

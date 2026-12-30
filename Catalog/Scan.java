package local.orbit.catalog;
import android.content.*;
import android.content.pm.*;
import android.graphics.*;
import android.graphics.drawable.Drawable;
import android.util.Base64;
import java.io.*;
import org.json.*;
public class Scan extends BroadcastReceiver {
 public void onReceive(Context ctx,Intent request){
  PackageManager pm=ctx.getPackageManager();
  JSONArray list=new JSONArray();
  for(ResolveInfo ri:pm.queryIntentActivities(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER),0)){
   try{
    ActivityInfo ai=ri.activityInfo;
    Drawable icon=ri.loadIcon(pm);
    Bitmap bmp=Bitmap.createBitmap(96,96,Bitmap.Config.ARGB_8888);
    icon.setBounds(0,0,96,96);icon.draw(new Canvas(bmp));
    ByteArrayOutputStream out=new ByteArrayOutputStream();bmp.compress(Bitmap.CompressFormat.PNG,100,out);
    list.put(new JSONObject().put("name",ri.loadLabel(pm).toString()).put("id",ai.packageName+"/"+ai.name).put("icon",Base64.encodeToString(out.toByteArray(),Base64.NO_WRAP)));
   }catch(Exception ignored){}
  }
  try(FileOutputStream f=ctx.openFileOutput("apps",0)){f.write(list.toString().getBytes("UTF-8"));}catch(Exception ignored){}
 }
}

package com.gudeteknoloji.saha;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.ComponentName;
import android.content.ActivityNotFoundException;
import android.os.Bundle;
import android.widget.*;
import android.view.*;

public final class Setup extends Activity {
    private int dp(int n) { return Math.round(n * getResources().getDisplayMetrics().density); }

    private TextView label(String value, int size) {
        TextView v = new TextView(this);
        v.setText(value);
        v.setTextSize(size);
        v.setTextColor(0xff123846);
        v.setPadding(0, dp(14), 0, dp(16));
        return v;
    }

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        ScrollView page = new ScrollView(this);
        page.setBackgroundColor(0xfff3f7fa);
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(16),dp(48),dp(16),dp(50));
        page.addView(content);
        content.addView(label("Güde Saha",28));
        View sample = getLayoutInflater().inflate(R.layout.field, content, false);
        content.addView(sample,new LinearLayout.LayoutParams(-1,dp(100)));
        for (int i=0;i<FieldWidget.BUTTONS.length;i++) {
            final int index=i;
            sample.findViewById(FieldWidget.BUTTONS[i]).setOnClickListener(v -> {
                try { startActivity(FieldWidget.launch(index)); }
                catch(ActivityNotFoundException ex) { Toast.makeText(this,"Bir web tarayıcısı gerekli.",Toast.LENGTH_LONG).show(); }
            });
        }
        content.addView(label("Üç işlemi ana ekranınıza ekleyin. Fiş Çek için ilk kullanımda tarayıcıdan kamera izni verin.",16));
        AppWidgetManager manager=AppWidgetManager.getInstance(this);
        if(manager.isRequestPinAppWidgetSupported()){
            Button add=new Button(this);
            add.setText("Ana ekrana widget ekle");
            add.setAllCaps(false);
            add.setOnClickListener(v -> manager.requestPinAppWidget(new ComponentName(this, FieldWidget.class),null,null));
            content.addView(add);
        }
        content.addView(label("Elle eklemek için ana ekranda boş bir yere basılı tutun. Widget’lar bölümünden Güde Saha’yı seçin.",15));
        setContentView(page);
    }
}

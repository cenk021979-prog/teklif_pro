package com.gudeteknoloji.saha;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.widget.RemoteViews;

public final class FieldWidget extends AppWidgetProvider {
    static final int[] BUTTONS = { R.id.visit, R.id.photo, R.id.quote };
    private static final String[] PATHS = {"servis-ac", "fis-cek", "teklif-ac"};

    static Intent launch(int index) {
        Uri link = Uri.parse("https://teklif.gudeteknoloji.com/" + PATHS[index] + ".html");
        return new Intent(Intent.ACTION_VIEW, link).addCategory(Intent.CATEGORY_BROWSABLE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
    }

    @Override public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        RemoteViews row = new RemoteViews(context.getPackageName(), R.layout.field);
        for (int i = 0; i < BUTTONS.length; i++) {
            PendingIntent action = PendingIntent.getActivity(context, i, launch(i),
                PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            row.setOnClickPendingIntent(BUTTONS[i], action);
        }
        manager.updateAppWidget(ids, row);
    }
}

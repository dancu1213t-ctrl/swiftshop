package com.swiftshop.ow;

import android.app.Application;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.os.Build;

public class SwiftShopApplication extends Application {
    @Override
    public void onCreate() {
        super.onCreate();
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationManager manager = getSystemService(NotificationManager.class);
            if (manager == null) return;
            createChannel(manager, "delivery-updates-v2", "Order and ride updates",
                "Order acceptance, preparation, delivery and ride updates", NotificationManager.IMPORTANCE_HIGH);
            createChannel(manager, "swiftshop-promotions-v2", "SwiftShop offers",
                "Optional promotions and announcements", NotificationManager.IMPORTANCE_DEFAULT);
        }
    }

    private void createChannel(NotificationManager manager, String id, String name, String description, int importance) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
        // Preserve settings chosen by the phone owner after initial channel creation.
        if (manager.getNotificationChannel(id) != null) return;
        NotificationChannel channel = new NotificationChannel(id, name, importance);
        channel.setDescription(description);
        AudioAttributes audio = new AudioAttributes.Builder()
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .setUsage(AudioAttributes.USAGE_NOTIFICATION).build();
        channel.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION), audio);
        channel.enableVibration(true);
        manager.createNotificationChannel(channel);
    }
}

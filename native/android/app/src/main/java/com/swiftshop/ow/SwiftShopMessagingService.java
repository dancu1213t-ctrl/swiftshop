package com.swiftshop.ow;

import android.Manifest;
import android.app.PendingIntent;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Build;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;
import androidx.core.content.ContextCompat;
import com.capacitorjs.plugins.pushnotifications.MessagingService;
import com.google.firebase.messaging.RemoteMessage;
import java.util.Map;
import java.io.InputStream;
import java.io.IOException;

public class SwiftShopMessagingService extends MessagingService {
    @Override
    public void onNewToken(String token) {
        super.onNewToken(token);
    }
    @Override
    public void onMessageReceived(RemoteMessage message) {
        super.onMessageReceived(message);
        Map<String, String> data = message.getData();
        // Legacy notification messages remain Firebase-managed.
        if (!"1".equals(data.get("swift_live"))) return;
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(this,
            Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return;
        String kind = data.get("kind");
        String resource = "ride".equals(kind) ? data.get("ride_id") : data.get("order_id");
        String phase = data.get("phase");
        if (resource == null || phase == null) return;
        String tag = "swiftshop:" + kind + ":" + resource;
        Intent intent = new Intent(this, MainActivity.class);
        intent.setAction(tag);
        intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        for (Map.Entry<String, String> item : data.entrySet()) intent.putExtra(item.getKey(), item.getValue());
        intent.putExtra("google.message_id", message.getMessageId() == null ? tag : message.getMessageId());
        PendingIntent tap = PendingIntent.getActivity(this, tag.hashCode(), intent,
            PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Bitmap logo = null;
        try (InputStream image = getAssets().open("public/swiftshop-notification-logo.png")) {
            Bitmap original = BitmapFactory.decodeStream(image);
            if (original != null) logo = Bitmap.createScaledBitmap(original, 128, 128, true);
        } catch (IOException ignored) { /* Keep the status update usable if artwork cannot load. */ }
        boolean preparing = "preparing".equals(phase);
        NotificationCompat.Builder notice = new NotificationCompat.Builder(this, "delivery-updates-v2")
            .setSmallIcon(R.drawable.ic_stat_delivery).setLargeIcon(logo)
            .setContentTitle("SWIFTSHOP").setContentText(data.get("body"))
            .setStyle(new NotificationCompat.BigTextStyle().bigText(data.get("body")))
            .setSubText(data.get("status_title")).setColor(0xffff6a00)
            .setCategory(NotificationCompat.CATEGORY_STATUS).setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(tap).setAutoCancel(true).setProgress(0, 0, preparing);
        // The same order/ride notification is replaced as its confirmed status changes.
        NotificationManagerCompat.from(this).notify(tag, 1, notice.build());
    }
}

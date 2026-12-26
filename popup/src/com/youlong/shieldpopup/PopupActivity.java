package com.youlong.shieldpopup;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.Space;
import android.widget.TextView;
import java.io.InputStream;

public class PopupActivity extends Activity {
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable closer = new Runnable() {
        @Override
        public void run() {
            finish();
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
                | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().setBackgroundDrawableResource(android.R.color.transparent);

        int scrW = getResources().getDisplayMetrics().widthPixels;
        int scrH = getResources().getDisplayMetrics().heightPixels;
        // 正方形卡片：宽约 86%，且不超过屏幕高度 60%
        int side = Math.min((int) (scrW * 0.86f), (int) (scrH * 0.60f));
        int cardW = side;
        int cardH = side;

        FrameLayout outer = new FrameLayout(this);
        outer.setBackgroundColor(0xF5000000);
        outer.setClickable(true);
        outer.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                handler.removeCallbacks(closer);
                finish();
            }
        });

        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setGravity(Gravity.CENTER_HORIZONTAL);
        card.setClickable(true);
        GradientDrawable bg = new GradientDrawable();
        bg.setShape(GradientDrawable.RECTANGLE);
        bg.setColor(0xFFFFFFFF);
        bg.setCornerRadius(dp(22));
        card.setBackground(bg);
        card.setElevation(dp(10));
        int padH = dp(24);
        int padTop = dp(22);
        int padBottom = dp(22);
        card.setPadding(padH, padTop, padH, padBottom);

        ImageView cover = new ImageView(this);
        cover.setScaleType(ImageView.ScaleType.CENTER_CROP);
        try {
            InputStream is = getAssets().open("cover.png");
            Bitmap bm = BitmapFactory.decodeStream(is);
            is.close();
            if (bm != null) {
                cover.setImageBitmap(bm);
            } else {
                cover.setVisibility(View.GONE);
            }
        } catch (Exception e) {
            cover.setVisibility(View.GONE);
        }
        int iconSize = (int) (cardW * 0.225f);
        LinearLayout.LayoutParams coverLp = new LinearLayout.LayoutParams(iconSize, iconSize);
        coverLp.gravity = Gravity.CENTER_HORIZONTAL;
        card.addView(cover, coverLp);

        TextView title = new TextView(this);
        title.setText("游龙防格机已阻止此威胁");
        title.setTextColor(0xFFC00000);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 22);
        title.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));
        title.setGravity(Gravity.CENTER);
        title.setSingleLine(true);
        title.setAutoSizeTextTypeUniformWithConfiguration(18, 22, 1, TypedValue.COMPLEX_UNIT_SP);
        title.setIncludeFontPadding(false);
        LinearLayout.LayoutParams titleLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        titleLp.topMargin = dp(20);
        card.addView(title, titleLp);

        TextView reason = new TextView(this);
        reason.setText("我们检测到有格机/毁灭型行为，\n已被我们阻止。");
        reason.setTextColor(0xFF2F405C);
        reason.setTextSize(TypedValue.COMPLEX_UNIT_SP, 21);
        reason.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.NORMAL));
        reason.setGravity(Gravity.CENTER);
        reason.setLineSpacing(0, 1.3f);
        reason.setIncludeFontPadding(false);
        LinearLayout.LayoutParams reasonLp = new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        reasonLp.topMargin = dp(12);
        card.addView(reason, reasonLp);

        Space spacer = new Space(this);
        card.addView(spacer, new LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));

        TextView button = new TextView(this);
        button.setText("好的");
        button.setTextColor(0xFF1B2A47);
        button.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        button.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));
        button.setGravity(Gravity.CENTER);
        button.setClickable(true);
        button.setFocusable(true);
        GradientDrawable btnNormal = new GradientDrawable();
        btnNormal.setColor(0xFFD5E2FF);
        btnNormal.setCornerRadius(dp(14));
        GradientDrawable btnPressed = new GradientDrawable();
        btnPressed.setColor(0xFFB9CEFF);
        btnPressed.setCornerRadius(dp(14));
        StateListDrawable states = new StateListDrawable();
        states.addState(new int[]{android.R.attr.state_pressed}, btnPressed);
        states.addState(new int[]{}, btnNormal);
        button.setBackground(states);
        button.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                handler.removeCallbacks(closer);
                finish();
            }
        });
        LinearLayout.LayoutParams btnLp = new LinearLayout.LayoutParams(
                (int) (cardW * 0.85f), dp(46));
        btnLp.gravity = Gravity.CENTER_HORIZONTAL;
        card.addView(button, btnLp);

        FrameLayout.LayoutParams cardLp = new FrameLayout.LayoutParams(cardW, cardH);
        cardLp.gravity = Gravity.CENTER;
        outer.addView(card, cardLp);

        setContentView(outer, new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        getWindow().setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
        handler.postDelayed(closer, 6000);
    }

    @Override
    protected void onDestroy() {
        handler.removeCallbacks(closer);
        super.onDestroy();
    }

    private int dp(int v) {
        return Math.round(v * getResources().getDisplayMetrics().density);
    }
}

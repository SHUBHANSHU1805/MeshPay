package com.example.mesh_pay

import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Prevent screenshots, screen recording, and task-switcher previews of PIN & balance screens.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}

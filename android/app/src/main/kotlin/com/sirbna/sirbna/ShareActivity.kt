package com.sirbna.sirbna

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Takes what is shared from a map app, keeps it for the app to ask for, and
 * brings the app to the screen as its icon would. Without this, sharing would
 * open a second Sirbna inside the map app.
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action == Intent.ACTION_SEND) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty()
            val name = intent.getStringExtra(Intent.EXTRA_SUBJECT).orEmpty()
            shared = if (name.isEmpty() || text.contains(name)) text else "$name\n$text"
            packageManager.getLaunchIntentForPackage(packageName)?.let(::startActivity)
        }
        finish()
    }

    companion object {
        var shared: String? = null
    }
}

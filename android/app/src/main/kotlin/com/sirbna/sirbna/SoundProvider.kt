package com.sirbna.sirbna

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.net.Uri
import android.util.Log
import java.io.FileNotFoundException

/**
 * Gives a notification its sound: another tune each time, from the instrument
 * that was picked in the app.
 *
 * Android fixes a channel's sound when it is made, but it asks this for the
 * sound whenever one is played. It only gives out the app's own sound files.
 * The picking is as in lib/data/alert_sounds.dart.
 */
class SoundProvider : ContentProvider() {
    override fun onCreate() = true

    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor {
        val context = context ?: throw FileNotFoundException()
        val kind = uri.lastPathSegment
        val (tunes, classic) = when (kind) {
            "chat" -> 4 to R.raw.chat
            "place" -> 4 to R.raw.arrival
            "ring" -> 2 to R.raw.ring
            else -> throw FileNotFoundException()
        }
        val settings = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (kind != "ring" && !settings.getBoolean("flutter.sounds", true)) {
            return asset(context, "silence")
        }
        val choice = settings.getString("flutter.sound_$kind", "mix")
        if (choice != "classic") {
            val from = if (choice in INSTRUMENTS) listOf(choice) else INSTRUMENTS
            val names = from.flatMap { instrument -> (1..tunes).map { "${instrument}_${kind}_$it" } }
            val name = names.filter { it != last[kind] }.random()
            try {
                val sound = asset(context, name)
                last[kind] = name
                Log.i("Sirbna", "sound $name")
                return sound
            } catch (e: java.io.IOException) {
                Log.w("Sirbna", "no $name", e)
            }
        }
        return context.resources.openRawResourceFd(classic)
    }

    private fun asset(context: Context, name: String) =
        context.assets.openFd("flutter_assets/assets/sounds/soft/$name.mp3")

    override fun getType(uri: Uri) = "audio/mpeg"

    override fun query(
        uri: Uri, projection: Array<String>?, selection: String?,
        selectionArgs: Array<String>?, sortOrder: String?,
    ): Cursor? = null

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<String>?) = 0
    override fun update(
        uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<String>?,
    ) = 0

    companion object {
        private val INSTRUMENTS = listOf("harp", "marimba", "piano", "bell")
        private val last = mutableMapOf<String, String>()
    }
}

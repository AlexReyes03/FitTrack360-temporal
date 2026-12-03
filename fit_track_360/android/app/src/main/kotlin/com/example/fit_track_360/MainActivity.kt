package com.example.fit_track_360

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.ContactsContract
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth (O1) requiere FragmentActivity para el diálogo biométrico.
class MainActivity : FlutterFragmentActivity() {
    private var pendingContact: MethodChannel.Result? = null

    // O7: selector de contactos del sistema. ACTION_PICK sobre los teléfonos
    // devuelve solo el contacto elegido con permiso temporal de lectura de esa
    // URI, así que la app no declara READ_CONTACTS.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CONTACT_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "pickPhone") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingContact != null) {
                    result.error("busy", "Ya hay un selector abierto", null)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_PICK).apply {
                    type = ContactsContract.CommonDataKinds.Phone.CONTENT_TYPE
                }
                try {
                    pendingContact = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(intent, PICK_CONTACT_REQUEST)
                } catch (error: ActivityNotFoundException) {
                    pendingContact = null
                    result.error("unavailable", "No hay selector de contactos", null)
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_CONTACT_REQUEST) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingContact ?: return
        pendingContact = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val projection = arrayOf(
                ContactsContract.CommonDataKinds.Phone.NUMBER,
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            )
            contentResolver.query(uri, projection, null, null, null).use { cursor ->
                if (cursor != null && cursor.moveToFirst()) {
                    result.success(
                        mapOf(
                            "phone" to cursor.getString(0),
                            "name" to cursor.getString(1),
                        ),
                    )
                } else {
                    result.success(null)
                }
            }
        } catch (error: SecurityException) {
            result.error("unavailable", "Sin acceso al contacto elegido", null)
        }
    }

    private companion object {
        const val CONTACT_CHANNEL = "fittrack360/contact_picker"
        const val PICK_CONTACT_REQUEST = 3607
    }
}

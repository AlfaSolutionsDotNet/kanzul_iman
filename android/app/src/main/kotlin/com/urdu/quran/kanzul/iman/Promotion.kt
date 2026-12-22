package com.urdu.quran.kanzul.iman

import android.content.Context
import com.google.firebase.firestore.FirebaseFirestore
import io.flutter.plugin.common.MethodChannel

internal class Promotion(context: Context) {
    private val prefs = context.getSharedPreferences("AppStorage", Context.MODE_PRIVATE)

    fun read() = listOf("enabled", "image", "link").associateWith { prefs.getString(it, "") }

    fun refresh(result: MethodChannel.Result) {
        FirebaseFirestore.getInstance().collection("app").document("gFdrdgnKwohWky0hTCd8").get()
            .addOnSuccessListener { document ->
                if (document.exists()) {
                    val editor = prefs.edit()
                    for (key in listOf("enabled", "image", "link")) {
                        document.getString(key)?.let { editor.putString(key, it) }
                    }
                    editor.apply()
                }
                result.success(read())
            }
            .addOnFailureListener { result.success(read()) }
    }
}

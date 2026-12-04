package com.abandoft.base_kit

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.*
import androidx.datastore.preferences.preferencesDataStoreFile
import io.flutter.plugin.common.MethodCall
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray

internal object PreferenceStore {
    private const val dataStoreName = "FlutterSharedPreferences"
    // Android stores ordered lists, and XML-backed doubles, as tagged strings.
    private const val listPrefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu!"
    private const val doublePrefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu"
    private const val escapedString = "~com.abandoft.base_kit:s"
    private val stores = mutableMapOf<String, DataStore<Preferences>>()
    private val xmlLocks = ConcurrentHashMap<File, Mutex>()

    @Synchronized
    private fun store(context: Context, name: String): DataStore<Preferences> {
        val file = context.preferencesDataStoreFile(name)
        return stores.getOrPut(file.absolutePath) { PreferenceDataStoreFactory.create { file } }
    }

    private fun wire(value: Any?): String? = when (value) {
        is String -> when {
            value.startsWith(escapedString) && reserved(value.substring(escapedString.length)) ->
                "s" + value.substring(escapedString.length)
            value.startsWith(listPrefix) -> {
                val list = try { JSONArray(value.substring(listPrefix.length)) }
                    catch (_: org.json.JSONException) { null }
                if (list != null && (0 until list.length()).all { list.get(it) is String })
                    "l$list" else "s$value"
            }
            value.startsWith(doublePrefix) -> {
                val number = value.substring(doublePrefix.length).toDoubleOrNull()
                if (number != null) "d$number" else "s$value"
            }
            else -> "s$value"
        }
        is Int, is Long -> "i$value"
        is Double, is Float -> "d$value"
        is Boolean -> if (value) "b1" else "b0"
        is Set<*> -> if (value.all { it is String }) "l" + JSONArray(value).toString() else null
        else -> null
    }

    private fun textValue(encoded: String): String {
        val text = encoded.substring(1)
        return when (encoded[0]) {
            'l' -> listPrefix + text
            'd' -> doublePrefix + text
            's' -> if (reserved(text)) escapedString + text else text
            else -> error("Expected a string, string list, or double")
        }
    }

    private fun reserved(text: String): Boolean =
        text.startsWith(listPrefix) || text.startsWith(doublePrefix) || text.startsWith(escapedString)

    private fun isBulkXmlValue(value: Any?): Boolean =
        value is Boolean || value is Long || value is String || value is Double

    suspend fun handle(context: Context, call: MethodCall): Any? {
        val useSharedPreferences = call.argument<String>("backend") == "sharedPreferences"
        val name = call.argument<String>("fileName") ?:
            if (useSharedPreferences) "${context.packageName}_preferences" else dataStoreName
        require(name.isNotBlank() && !name.contains('/') && !name.contains('\\') && name != "." && name != "..")
        if (useSharedPreferences) {
            // Queue on receipt, before dispatching blocking XML reads or commits to IO.
            val lock = xmlLocks.computeIfAbsent(File(context.dataDir, name)) { Mutex() }
            return lock.withLock { handleStore(context, call, name, true) }
        }
        return handleStore(context, call, name, false)
    }

    private suspend fun handleStore(
        context: Context, call: MethodCall, name: String, useSharedPreferences: Boolean
    ): Any? = withContext(Dispatchers.IO) {
        val keys = call.argument<List<String>>("keys")?.toSet()
        val prefix = call.argument<String>("keyPrefix").orEmpty()
        fun selected(key: String) = key.startsWith(prefix) && (keys == null || key in keys)
        val key = call.argument<String>("key")
        val value = call.argument<String>("value")
        if (useSharedPreferences) {
            val prefs = context.getSharedPreferences(name, Context.MODE_PRIVATE)
            if (call.method == "preferences.read") {
                return@withContext prefs.all.mapNotNull { (k, v) ->
                    if (selected(k) && (keys != null || isBulkXmlValue(v))) wire(v)?.let { k to it } else null
                }.toMap()
            }
            val edit = prefs.edit()
            if (call.method == "preferences.clear") {
                val candidates = keys ?: prefs.all.filterValues(::isBulkXmlValue).keys
                candidates.filter { it.startsWith(prefix) }.forEach { edit.remove(it) }
            } else {
                checkNotNull(key)
                when (checkNotNull(value)[0]) {
                    'i' -> edit.putLong(key, value.substring(1).toLong())
                    'b' -> edit.putBoolean(key, value == "b1")
                    else -> edit.putString(key, textValue(value))
                }
            }
            check(edit.commit()) { "Android could not persist preferences" }
        } else {
            val prefs = store(context, name)
            if (call.method == "preferences.read") {
                return@withContext prefs.data.first().asMap().mapNotNull { (k, v) ->
                    if (selected(k.name)) wire(v)?.let { k.name to it } else null
                }.toMap()
            }
            prefs.edit { data ->
                if (call.method == "preferences.clear") {
                    if (keys == null && prefix.isEmpty()) data.clear()
                    else data.asMap().keys.filter { selected(it.name) }.forEach { data.remove(it) }
                } else {
                    checkNotNull(key)
                    when (checkNotNull(value)[0]) {
                        'i' -> data[longPreferencesKey(key)] = value.substring(1).toLong()
                        'b' -> data[booleanPreferencesKey(key)] = value == "b1"
                        'd' -> data[doublePreferencesKey(key)] = value.substring(1).toDouble()
                        else -> data[stringPreferencesKey(key)] = textValue(value)
                    }
                }
            }
        }
        null
    }
}

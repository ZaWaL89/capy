package com.timhss.capyenergy.telemetry.sync

import android.util.Log
import com.timhss.capyenergy.BuildConfig
import java.net.URLEncoder
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject

/**
 * Car-side read of the places the other devices wrote to the cloud.
 *
 * The car only ever pushed annotations. The phone names places (by hand or
 * through Nominatim) and writes them to the cloud, so without this read the
 * car never sees them. Every row goes through the repository's own
 * `mergeIncoming`, which already decides the winner by HLC (the origin breaks
 * a tie), so a pull can never overwrite a newer local edit.
 *
 * Runs as `anon` with `x-car-token`, like [HttpCloudSink]. A refusal or a
 * network failure moves nothing and is only logged.
 */
class AnnotationCloudPuller(
    private val baseUrl: String = BuildConfig.SUPABASE_URL,
    private val anonKey: String = BuildConfig.SUPABASE_ANON_KEY,
    private val carTokenProvider: () -> String?,
    private val mergePlace: (Map<String, Any?>) -> Boolean,
    private val client: OkHttpClient = OkHttpProvider.client,
) {
    /** Returns how many local rows moved. */
    suspend fun pull(accountId: String): Int = withContext(Dispatchers.IO) {
        val base = baseUrl.trim().trimEnd('/')
        if (base.isEmpty() || anonKey.isBlank()) return@withContext 0
        val encodedAccount = URLEncoder.encode(accountId, Charsets.UTF_8.name())
        val url = "$base/rest/v1/insight_places?select=*" +
            "&account_id=eq.$encodedAccount" +
            "&order=updated_at_utc_millis.asc&limit=1000"
        val builder = Request.Builder()
            .url(url)
            .header("apikey", anonKey)
            .header("Accept", "application/json")
            .get()
        carTokenProvider()?.takeIf { it.isNotBlank() }?.let {
            builder.header("x-car-token", it)
        }
        val body = try {
            client.newCall(builder.build()).execute().use { response ->
                val text = response.body?.string().orEmpty()
                if (!response.isSuccessful) {
                    Log.w(TAG, "places pull refused: HTTP ${response.code} ${text.take(200)}")
                    return@withContext 0
                }
                text
            }
        } catch (e: Exception) {
            Log.w(TAG, "places pull failed", e)
            return@withContext 0
        }
        val rows = try {
            JSONArray(body)
        } catch (e: Exception) {
            Log.w(TAG, "places pull: unreadable answer", e)
            return@withContext 0
        }
        var moved = 0
        for (i in 0 until rows.length()) {
            val json = rows.optJSONObject(i) ?: continue
            try {
                if (mergePlace(toRow(json))) moved++
            } catch (e: Exception) {
                Log.w(TAG, "places pull: row skipped", e)
            }
        }
        moved
    }

    private fun toRow(json: JSONObject): Map<String, Any?> = mapOf(
        "id" to str(json, "id"),
        "name" to (str(json, "name") ?: ""),
        "latitude" to dbl(json, "latitude"),
        "longitude" to dbl(json, "longitude"),
        "radiusM" to dbl(json, "radius_m"),
        "createdAtUtcMillis" to lng(json, "created_at_utc_millis"),
        "updatedAtUtcMillis" to lng(json, "updated_at_utc_millis"),
        "origin" to str(json, "origin"),
        "deletedAtUtcMillis" to lng(json, "deleted_at_utc_millis"),
        "accountId" to str(json, "account_id"),
        "autoName" to str(json, "auto_name"),
        "autoNameUpdatedAtUtcMillis" to lng(json, "auto_name_updated_at_utc_millis"),
        "autoNameSource" to str(json, "auto_name_source"),
        // The cloud stamps three groups; the name group is the one that
        // decides a rename, so it stands for the row.
        "hlcMillis" to lng(json, "name_hlc_millis"),
        "hlcCounter" to lng(json, "name_hlc_counter")?.toInt(),
        "hlcDeviceId" to str(json, "name_hlc_device_id"),
    )

    private fun str(json: JSONObject, key: String): String? =
        if (json.isNull(key)) null else json.optString(key)

    private fun lng(json: JSONObject, key: String): Long? =
        if (json.isNull(key)) null else json.optLong(key)

    private fun dbl(json: JSONObject, key: String): Double? =
        if (json.isNull(key)) null else json.optDouble(key)

    private companion object {
        const val TAG = "AnnotationCloudPuller"
    }
}

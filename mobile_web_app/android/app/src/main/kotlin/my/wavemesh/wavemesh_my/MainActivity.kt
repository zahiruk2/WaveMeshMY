package my.wavemesh.wavemesh_my

import android.annotation.SuppressLint
import android.content.Context
import android.os.Build
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "wavemesh/telemetry"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCellInfo" -> result.success(readCellInfo())
                    else -> result.notImplemented()
                }
            }
    }

    @SuppressLint("MissingPermission")
    private fun readCellInfo(): Map<String, Any?> {
        val tm = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        val operator = tm.networkOperator ?: ""
        val mcc = operator.take(3).toIntOrNull() ?: 502
        val mnc = operator.drop(3).toIntOrNull()
        val dbm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                tm.signalStrength?.cellSignalStrengths
                    ?.maxOfOrNull { it.dbm }
                    ?.takeIf { it != Int.MAX_VALUE }
            } catch (_: Exception) {
                null
            }
        } else {
            null
        }
        val networkType = try {
            when (tm.dataNetworkType) {
                13 -> "LTE"
                20 -> "NR"
                3, 8, 9, 10, 15, 16 -> "HSPA"
                14 -> "UMTS"
                else -> "CELLULAR"
            }
        } catch (_: Exception) {
            "CELLULAR"
        }
        return mapOf(
            "mcc" to mcc,
            "mnc" to mnc,
            "dbm" to dbm,
            "network_type" to networkType,
            "simulated" to false
        )
    }
}

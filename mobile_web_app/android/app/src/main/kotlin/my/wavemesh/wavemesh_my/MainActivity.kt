package my.wavemesh.wavemesh_my

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.telephony.CellInfo
import android.telephony.CellInfoGsm
import android.telephony.CellInfoLte
import android.telephony.CellInfoNr
import android.telephony.CellInfoWcdma
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private val channelName = "wavemesh/telemetry"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCellInfo" -> handleGetCellInfo(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasRadioPermissions(): Boolean {
        val fineLocation = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION
        ) == PackageManager.PERMISSION_GRANTED
        val phoneState = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_PHONE_STATE
        ) == PackageManager.PERMISSION_GRANTED
        return fineLocation && phoneState
    }

    @SuppressLint("MissingPermission")
    private fun handleGetCellInfo(result: MethodChannel.Result) {
        if (!hasRadioPermissions()) {
            result.error(
                "PERMISSION_DENIED",
                "Location and phone state permissions are required for live radio telemetry.",
                null
            )
            return
        }

        val tm = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val completed = AtomicBoolean(false)
            try {
                tm.requestCellInfoUpdate(
                    mainExecutor,
                    object : TelephonyManager.CellInfoCallback() {
                        override fun onCellInfo(cellInfo: MutableList<CellInfo>) {
                            if (!completed.compareAndSet(false, true)) return
                            val payload = extractFromCellList(tm, cellInfo)
                            runOnUiThread { result.success(payload) }
                        }

                        override fun onError(errorCode: Int, detail: Throwable?) {
                            if (!completed.compareAndSet(false, true)) return
                            val cached = try {
                                extractFromCellList(tm, tm.allCellInfo ?: emptyList())
                            } catch (_: Exception) {
                                null
                            }
                            runOnUiThread {
                                if (cached != null && cached["dbm"] != null) {
                                    result.success(cached)
                                } else {
                                    result.error(
                                        "CELL_INFO_UNAVAILABLE",
                                        detail?.message ?: "TelephonyManager error $errorCode",
                                        null
                                    )
                                }
                            }
                        }
                    }
                )
            } catch (e: SecurityException) {
                if (completed.compareAndSet(false, true)) {
                    result.error("PERMISSION_DENIED", e.message, null)
                }
            } catch (e: Exception) {
                if (completed.compareAndSet(false, true)) {
                    result.error("CELL_INFO_UNAVAILABLE", e.message, null)
                }
            }
        } else {
            val cells = try {
                tm.allCellInfo ?: emptyList()
            } catch (_: Exception) {
                emptyList()
            }
            result.success(extractFromCellList(tm, cells))
        }
    }

    @SuppressLint("MissingPermission")
    private fun extractFromCellList(
        tm: TelephonyManager,
        cells: List<CellInfo>
    ): Map<String, Any?> {
        // Lock strictly onto the registered serving cell: neighbouring
        // (unregistered) towers must never be reported, so the cell list is
        // filtered to isRegistered == true before anything else happens.
        // Among registered cells, prefer the first one reporting a usable
        // dBm. MCC/MNC fall back to telephonyManager.networkOperator,
        // which always reflects the registered network.
        val registered = cells.filter { it.isRegistered }
        val primary = registered.firstOrNull { cell ->
            val dbm = try {
                cell.cellSignalStrength?.dbm ?: CellInfo.UNAVAILABLE
            } catch (_: Exception) {
                CellInfo.UNAVAILABLE
            }
            dbm != CellInfo.UNAVAILABLE && dbm != Int.MAX_VALUE
        } ?: registered.firstOrNull()
        val operator = tm.networkOperator ?: ""
        var mcc: Int? = operator.take(3).toIntOrNull()
        var mnc: Int? = operator.drop(3).toIntOrNull()
        var dbm: Int? = null
        var networkType: String? = null
        var cellId: Long? = null
        var pci: Int? = null

        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && primary is CellInfoNr -> {
                val id = primary.cellIdentity as? android.telephony.CellIdentityNr
                val sig = primary.cellSignalStrength as? android.telephony.CellSignalStrengthNr
                mcc = id?.mccString?.toIntOrNull() ?: mcc
                mnc = id?.mncString?.toIntOrNull() ?: mnc
                val ssRsrp = sig?.ssRsrp ?: CellInfo.UNAVAILABLE
                val rawDbm = sig?.dbm ?: CellInfo.UNAVAILABLE
                dbm = when {
                    ssRsrp != CellInfo.UNAVAILABLE && ssRsrp != Int.MAX_VALUE -> ssRsrp
                    rawDbm != CellInfo.UNAVAILABLE && rawDbm != Int.MAX_VALUE -> rawDbm
                    else -> null
                }
                cellId = id?.nci?.takeIf { it != CellInfo.UNAVAILABLE_LONG }
                pci = id?.pci?.takeIf { it != CellInfo.UNAVAILABLE }
                networkType = "5G NR"
            }

            primary is CellInfoLte -> {
                val id = primary.cellIdentity
                val sig = primary.cellSignalStrength
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    mcc = id.mccString?.toIntOrNull() ?: mcc
                    mnc = id.mncString?.toIntOrNull() ?: mnc
                }
                val rsrp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    sig.rsrp
                } else {
                    CellInfo.UNAVAILABLE
                }
                val rawDbm = sig.dbm
                dbm = when {
                    rsrp != CellInfo.UNAVAILABLE && rsrp != Int.MAX_VALUE -> rsrp
                    rawDbm != CellInfo.UNAVAILABLE && rawDbm != Int.MAX_VALUE -> rawDbm
                    else -> null
                }
                cellId = id.ci.takeIf { it != CellInfo.UNAVAILABLE }?.toLong()
                pci = id.pci.takeIf { it != CellInfo.UNAVAILABLE }
                networkType = "4G LTE"
            }

            primary is CellInfoWcdma -> {
                val id = primary.cellIdentity
                val sig = primary.cellSignalStrength
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    mcc = id.mccString?.toIntOrNull() ?: mcc
                    mnc = id.mncString?.toIntOrNull() ?: mnc
                }
                val rawDbm = sig.dbm
                dbm = rawDbm.takeIf { it != CellInfo.UNAVAILABLE && it != Int.MAX_VALUE }
                cellId = id.cid.takeIf { it != CellInfo.UNAVAILABLE }?.toLong()
                pci = id.psc.takeIf { it != CellInfo.UNAVAILABLE }
                networkType = "3G UMTS"
            }

            primary is CellInfoGsm -> {
                val id = primary.cellIdentity
                val sig = primary.cellSignalStrength
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    mcc = id.mccString?.toIntOrNull() ?: mcc
                    mnc = id.mncString?.toIntOrNull() ?: mnc
                }
                val rawDbm = sig.dbm
                dbm = rawDbm.takeIf { it != CellInfo.UNAVAILABLE && it != Int.MAX_VALUE }
                cellId = id.cid.takeIf { it != CellInfo.UNAVAILABLE }?.toLong()
                networkType = "2G GSM"
            }
        }

        if (dbm == null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            dbm = try {
                tm.signalStrength?.cellSignalStrengths
                    ?.map { it.dbm }
                    ?.firstOrNull { it != CellInfo.UNAVAILABLE && it != Int.MAX_VALUE }
            } catch (_: Exception) {
                null
            }
        }

        if (networkType == null) {
            networkType = try {
                when (tm.dataNetworkType) {
                    TelephonyManager.NETWORK_TYPE_NR -> "5G NR"
                    TelephonyManager.NETWORK_TYPE_LTE -> "4G LTE"
                    TelephonyManager.NETWORK_TYPE_UMTS,
                    TelephonyManager.NETWORK_TYPE_HSDPA,
                    TelephonyManager.NETWORK_TYPE_HSUPA,
                    TelephonyManager.NETWORK_TYPE_HSPA,
                    TelephonyManager.NETWORK_TYPE_HSPAP -> "3G UMTS"
                    TelephonyManager.NETWORK_TYPE_GSM,
                    TelephonyManager.NETWORK_TYPE_GPRS,
                    TelephonyManager.NETWORK_TYPE_EDGE -> "2G GSM"
                    else -> "CELLULAR"
                }
            } catch (_: Exception) {
                "CELLULAR"
            }
        }

        return mapOf(
            "mcc" to (mcc ?: 502),
            "mnc" to mnc,
            "dbm" to dbm,
            "network_type" to networkType,
            "operator_name" to tm.networkOperatorName?.takeIf { it.isNotBlank() },
            "cell_id" to cellId,
            "pci" to pci,
            "simulated" to false
        )
    }
}

package com.jeremias.gain

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.util.UUID

/**
 * Reads the strap's heart rate off the standard Heart Rate service (0x180D), the
 * same way the iPhone does: no library, no WHOOP API, one notification per beat.
 *
 * The strap stays paired to the iPhone, so this is the second listener on the
 * broadcast rather than the owner of the band.
 */
class HeartReader(private val ctx: Context) {

    var bpm by mutableStateOf(0)
        private set
    var strapName by mutableStateOf("")
        private set
    var connected by mutableStateOf(false)
        private set
    var bluetoothOff by mutableStateOf(false)
        private set
    var needsPermission by mutableStateOf(false)
        private set

    private val hrService: UUID = UUID.fromString("0000180d-0000-1000-8000-00805f9b34fb")
    private val hrMeasurement: UUID = UUID.fromString("00002a37-0000-1000-8000-00805f9b34fb")
    private val cccd: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

    private val main = Handler(Looper.getMainLooper())
    private var adapter: BluetoothAdapter? = null
    private var gatt: BluetoothGatt? = null
    private var scanning = false
    private val heard = mutableMapOf<String, Pair<android.bluetooth.BluetoothDevice, Int>>()
    private var settle: Runnable? = null

    private val listenFor = 1500L

    private fun hasScanPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ctx.checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED
        } else {
            ctx.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        }
    }

    @SuppressLint("MissingPermission")
    fun start(store: Store) {
        if (!hasScanPermission()) {
            needsPermission = true
            return
        }
        needsPermission = false
        val manager = ctx.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        adapter = manager?.adapter
        if (adapter == null || !adapter!!.isEnabled) {
            bluetoothOff = true
            return
        }
        bluetoothOff = false
        if (gatt == null) scan(store)
    }

    @SuppressLint("MissingPermission")
    private fun scan(store: Store) {
        val a = adapter ?: return
        if (scanning) return
        val scanner = a.bluetoothLeScanner ?: return
        heard.clear()
        scanning = true
        val filter = ScanFilter.Builder().setServiceUuid(ParcelUuid(hrService)).build()
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
            .setCallbackType(ScanSettings.CALLBACK_TYPE_ALL_MATCHES)
            .build()
        scanner.startScan(listOf(filter), settings, callback)
        scheduleChoice(store)
    }

    private val callback = object : ScanCallback() {
        @SuppressLint("MissingPermission")
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val device = result.device ?: return
            heard[device.address] = Pair(device, result.rssi)
        }

        override fun onScanFailed(errorCode: Int) {
            scanning = false
            main.postDelayed({ bluetoothOff = true }, 200)
        }
    }

    /** Listen for a moment, then take the remembered band or the loudest one heard. */
    @SuppressLint("MissingPermission")
    private fun scheduleChoice(store: Store) {
        settle?.let { main.removeCallbacks(it) }
        val work = Runnable {
            settle = null
            if (gatt != null) return@Runnable
            val saved = store.strapMac
            if (saved.isNotEmpty() && heard.containsKey(saved)) {
                heard[saved]?.let { connect(it.first, true, store) }
                return@Runnable
            }
            val best = heard.values.maxByOrNull { it.second }
            if (best != null) {
                connect(best.first, false, store)
                return@Runnable
            }
            scheduleChoice(store)
        }
        settle = work
        main.postDelayed(work, listenFor)
    }

    @SuppressLint("MissingPermission")
    private fun connect(device: android.bluetooth.BluetoothDevice, remembered: Boolean, store: Store) {
        settle?.let { main.removeCallbacks(it) }
        settle = null
        scanning = false
        adapter?.bluetoothLeScanner?.stopScan(callback)
        val name = runCatching { device.name }.getOrNull()
        if (!name.isNullOrEmpty()) {
            strapName = name
        } else if (!remembered) {
            strapName = "strap"
        }
        gatt = device.connectGatt(ctx, false, object : BluetoothGattCallback() {
            override fun onConnectionStateChange(g: BluetoothGatt, status: Int, newState: Int) {
                if (newState == BluetoothGatt.STATE_CONNECTED) {
                    connected = true
                    store.strapMac = device.address
                    val n = runCatching { device.name }.getOrNull()
                    if (!n.isNullOrEmpty()) {
                        strapName = n
                        store.strapName = n
                    }
                    g.discoverServices()
                } else if (newState == BluetoothGatt.STATE_DISCONNECTED) {
                    connected = false
                    bpm = 0
                    gatt = null
                    g.close()
                    if (adapter?.isEnabled == true) scan(store)
                }
            }

            override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
                val service = g.getService(hrService) ?: return
                val ch = service.getCharacteristic(hrMeasurement) ?: return
                g.setCharacteristicNotification(ch, true)
                val desc = ch.getDescriptor(cccd) ?: return
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    g.writeDescriptor(desc, android.bluetooth.BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
                } else {
                    desc.value = android.bluetooth.BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                    g.writeDescriptor(desc)
                }
            }

            @Deprecated("Deprecated in Java")
            override fun onCharacteristicChanged(g: BluetoothGatt, ch: BluetoothGattCharacteristic) {
                val d = ch.value ?: return
                read(d)
            }

            override fun onCharacteristicChanged(
                g: BluetoothGatt,
                ch: BluetoothGattCharacteristic,
                value: ByteArray
            ) {
                read(value)
            }
        })
    }

    /** First byte is a flag: bit 0 set means a 16-bit value follows. */
    private fun read(d: ByteArray) {
        if (d.size < 2) return
        val wide = (d[0].toInt() and 0x01) != 0
        val value: Int = if (wide && d.size >= 3) {
            (d[1].toInt() and 0xFF) or ((d[2].toInt() and 0xFF) shl 8)
        } else {
            d[1].toInt() and 0xFF
        }
        main.post { bpm = value }
    }

    @SuppressLint("MissingPermission")
    fun forget(store: Store) {
        store.strapMac = ""
        store.strapName = ""
        gatt?.let { g ->
            g.disconnect()
            g.close()
        }
        gatt = null
        connected = false
        bpm = 0
        strapName = ""
        scan(store)
    }

    @SuppressLint("MissingPermission")
    fun stop() {
        settle?.let { main.removeCallbacks(it) }
        settle = null
        if (scanning) adapter?.bluetoothLeScanner?.stopScan(callback)
        scanning = false
        gatt?.disconnect()
        gatt?.close()
        gatt = null
        connected = false
        bpm = 0
    }
}

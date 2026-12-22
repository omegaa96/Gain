import Foundation
import CoreBluetooth

/// Reads the strap's heart rate straight off Bluetooth Low Energy.
///
/// The strap broadcasts the standard Heart Rate service (0x180D) with the
/// Heart Rate Measurement characteristic (0x2A37) when broadcast heart rate
/// is switched on in the WHOOP app. No library, no WHOOP API: CoreBluetooth
/// finds it, subscribes, and every notification is one beat.
final class HeartReader: NSObject, ObservableObject {
    static let shared = HeartReader()

    /// Latest beats per minute, 0 when nothing is coming in.
    @Published private(set) var bpm: Int = 0
    @Published private(set) var strapName: String = ""
    @Published private(set) var connected: Bool = false
    @Published private(set) var bluetoothOff: Bool = false

    private var central: CBCentralManager?
    private var strap: CBPeripheral?

    private let hrService = CBUUID(string: "180D")
    private let hrMeasurement = CBUUID(string: "2A37")

    /// Begin scanning. Safe to call from a view's onAppear; repeats are ignored.
    func start() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: nil)
        } else if central?.state == .poweredOn && strap == nil {
            scan()
        }
    }

    func stop() {
        central?.stopScan()
        if let s = strap { central?.cancelPeripheralConnection(s) }
        strap = nil
        connected = false
        bpm = 0
    }

    private func scan() {
        central?.scanForPeripherals(withServices: [hrService],
                                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }
}

extension HeartReader: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            bluetoothOff = false
            scan()
        case .poweredOff, .unauthorized, .unsupported:
            bluetoothOff = true
            connected = false
            bpm = 0
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        guard strap == nil || strap?.state != .connected else { return }
        strap = peripheral
        strapName = peripheral.name ?? "strap"
        peripheral.delegate = self
        central.stopScan()
        central.connect(peripheral, options: nil)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connected = true
        peripheral.discoverServices([hrService])
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        strap = nil
        connected = false
        scan()
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        strap = nil
        connected = false
        bpm = 0
        if central.state == .poweredOn { scan() }
    }
}

extension HeartReader: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] where service.uuid == hrService {
            peripheral.discoverCharacteristics([hrMeasurement], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        for c in service.characteristics ?? [] where c.uuid == hrMeasurement {
            peripheral.setNotifyValue(true, for: c)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard characteristic.uuid == hrMeasurement,
              let d = characteristic.value, d.count >= 2 else { return }
        // First byte is a flag: bit 0 set means a 16-bit value follows.
        let wide = (d[0] & 0x01) != 0
        let value: UInt16 = (wide && d.count >= 3)
            ? UInt16(d[1]) | (UInt16(d[2]) << 8)
            : UInt16(d[1])
        bpm = Int(value)
    }
}

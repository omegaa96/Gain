import Foundation
import CoreBluetooth

/// Reads the strap's heart rate straight off Bluetooth Low Energy.
///
/// The strap broadcasts the standard Heart Rate service (0x180D) with the
/// Heart Rate Measurement characteristic (0x2A37) when broadcast heart rate
/// is switched on in the WHOOP app. No library, no WHOOP API: CoreBluetooth
/// finds it, subscribes, and every notification is one beat.
///
/// Which strap matters. There is more than one band in this house, and the WHOOP
/// app holds its own connection under the band's broadcast name, so taking the
/// first peripheral that speaks heart rate can end up reading somebody else's
/// beats. So: remember the band once chosen, and pick the loudest one when there
/// is no memory yet.
final class HeartReader: NSObject, ObservableObject {
    static let shared = HeartReader()

    /// Latest beats per minute, 0 when nothing is coming in.
    @Published private(set) var bpm: Int = 0
    @Published private(set) var strapName: String = ""
    @Published private(set) var connected: Bool = false
    @Published private(set) var bluetoothOff: Bool = false

    private var central: CBCentralManager?
    private var strap: CBPeripheral?

    static let idKey = "strap.identifier.v1"
    static let nameKey = "strap.name.v1"

    /// What he has been talking to, so a second band in the room can't steal it.
    private var savedID: UUID? {
        get {
            guard let s = UserDefaults.standard.string(forKey: HeartReader.idKey) else { return nil }
            return UUID(uuidString: s)
        }
        set {
            UserDefaults.standard.set(newValue?.uuidString, forKey: HeartReader.idKey)
        }
    }

    /// Every band heard during this scan, with how loud it was.
    private var heard: [UUID: (CBPeripheral, Int)] = [:]
    private var settle: DispatchWorkItem?

    private let hrService = CBUUID(string: "180D")
    private let hrMeasurement = CBUUID(string: "2A37")

    /// How long to listen before choosing, when nothing is remembered.
    private let listenFor: TimeInterval = 1.5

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
        settle?.cancel()
        settle = nil
        heard.removeAll()
        if let s = strap { central?.cancelPeripheralConnection(s) }
        strap = nil
        connected = false
        bpm = 0
    }

    /// Forget which band this is, so the next scan picks again.
    func forgetStrap() {
        savedID = nil
        UserDefaults.standard.removeObject(forKey: HeartReader.nameKey)
        stop()
        start()
    }

    private func scan() {
        heard.removeAll()
        central?.scanForPeripherals(withServices: [hrService],
                                    options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scheduleChoice()
    }

    /// Listen for a moment, then take the strongest band we heard.
    private func scheduleChoice() {
        settle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.settle = nil
            guard self.strap == nil else { return }
            // The remembered band wins, if it's in the room.
            if let id = self.savedID, let match = self.heard[id] {
                self.connect(match.0, remembered: true)
                return
            }
            if let best = self.heard.values.max(by: { $0.1 < $1.1 }) {
                self.connect(best.0, remembered: false)
                return
            }
            // Nothing yet: keep listening rather than going quiet for good.
            self.scheduleChoice()
        }
        settle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + listenFor, execute: work)
    }

    private func connect(_ peripheral: CBPeripheral, remembered: Bool) {
        settle?.cancel()
        settle = nil
        central?.stopScan()
        strap = peripheral
        if let name = peripheral.name, !name.isEmpty {
            strapName = name
        } else if !remembered {
            strapName = "strap"
        }
        peripheral.delegate = self
        central?.connect(peripheral, options: nil)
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
            strapName = ""
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        guard strap == nil else { return }
        heard[peripheral.identifier] = (peripheral, RSSI.intValue)
        // The remembered band: no need to sit and listen for it.
        if let id = savedID, peripheral.identifier == id {
            connect(peripheral, remembered: true)
            return
        }
        if settle == nil { scheduleChoice() }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connected = true
        if let name = peripheral.name, !name.isEmpty {
            strapName = name
            UserDefaults.standard.set(name, forKey: HeartReader.nameKey)
        }
        savedID = peripheral.identifier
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

import SwiftUI
import AppKit
import IOKit.pwr_mgt
import IOKit.ps
import Darwin

@MainActor
final class SystemMonitorService: ObservableObject {
    @Published var cpuUsage: Double = 0.0
    @Published var cpuHistory: [Double] = Array(repeating: 0.0, count: 24)
    @Published var memoryUsedGB: Double = 0.0
    @Published var memoryTotalGB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
    @Published var batteryLevel: Int = 100
    @Published var isCharging: Bool = false
    @Published var hasBattery: Bool = false
    @Published var thermalState: ProcessInfo.ThermalState = .nominal

    @Published var isKeepAwakeActive: Bool = false
    @Published var keepAwakeUntil: Date? = nil
    @Published var volumeLevel: Double = 0.5
    @Published var isMuted: Bool = false

    var onVolumeOrBrightnessHUD: ((HUDBanner) -> Void)?

    private var monitorTimer: Timer?
    private var prevCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var assertionID: IOPMAssertionID = 0
    private var keepAwakeTimer: Timer?
    private var lastObservedVolume: Double?
    private var lastObservedMute: Bool?

    init() {
        refreshAll()
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAll()
            }
        }
    }

    func refreshAll() {
        updateCPU()
        updateMemory()
        updateBattery()
        thermalState = ProcessInfo.processInfo.thermalState
        pollVolume()
    }

    // MARK: - CPU
    private func updateCPU() {
        var numCPUsU: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUsU,
            &cpuInfo,
            &numCPUInfo
        )
        guard result == KERN_SUCCESS, let info = cpuInfo else { return }
        defer {
            let size = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0
        var sys: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0

        for i in 0..<Int(numCPUsU) {
            let base = Int(CPU_STATE_MAX) * i
            user += UInt64(info[base + Int(CPU_STATE_USER)])
            sys += UInt64(info[base + Int(CPU_STATE_SYSTEM)])
            idle += UInt64(info[base + Int(CPU_STATE_IDLE)])
            nice += UInt64(info[base + Int(CPU_STATE_NICE)])
        }

        if let prev = prevCPUTicks {
            let dUser = user &- prev.user
            let dSys = sys &- prev.system
            let dIdle = idle &- prev.idle
            let dNice = nice &- prev.nice
            let total = dUser + dSys + dIdle + dNice
            if total > 0 {
                let pct = Double(dUser + dSys + dNice) / Double(total)
                cpuUsage = min(max(pct, 0), 1)
                cpuHistory.append(cpuUsage)
                if cpuHistory.count > 24 {
                    cpuHistory.removeFirst()
                }
            }
        }
        prevCPUTicks = (user, sys, idle, nice)
    }

    // MARK: - Memory
    private func updateMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return }
        let pageSize = Double(vm_kernel_page_size)
        let active = Double(stats.active_count) * pageSize
        let wired = Double(stats.wire_count) * pageSize
        let compressed = Double(stats.compressor_page_count) * pageSize
        memoryUsedGB = (active + wired + compressed) / 1_073_741_824.0
    }

    // MARK: - Battery
    private func updateBattery() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !list.isEmpty else {
            hasBattery = false
            return
        }

        for ps in list {
            if let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any] {
                if let type = desc[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType {
                    hasBattery = true
                    batteryLevel = desc[kIOPSCurrentCapacityKey] as? Int ?? 100
                    isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                    return
                }
            }
        }
        hasBattery = false
    }

    // MARK: - Caffeine / Keep Awake
    func toggleKeepAwake(minutes: Int? = nil) {
        if isKeepAwakeActive {
            disableKeepAwake()
        } else {
            enableKeepAwake(minutes: minutes)
        }
    }

    func enableKeepAwake(minutes: Int? = nil) {
        disableKeepAwake(silent: true)
        let reason = "Notty Keep Awake" as CFString
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )
        if result == kIOReturnSuccess {
            isKeepAwakeActive = true
            if let minutes {
                let target = Date().addingTimeInterval(TimeInterval(minutes * 60))
                keepAwakeUntil = target
                keepAwakeTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
                    Task { @MainActor in
                        self?.disableKeepAwake()
                    }
                }
            } else {
                keepAwakeUntil = nil
            }
            onVolumeOrBrightnessHUD?(HUDBanner(icon: "cup.and.saucer.fill", title: "Keep Awake On", subtitle: minutes.map { "\($0)m" } ?? "Indefinite", tint: .orange))
        }
    }

    func disableKeepAwake(silent: Bool = false) {
        keepAwakeTimer?.invalidate()
        keepAwakeTimer = nil
        keepAwakeUntil = nil
        if isKeepAwakeActive {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isKeepAwakeActive = false
            if !silent {
                onVolumeOrBrightnessHUD?(HUDBanner(icon: "cup.and.saucer", title: "Keep Awake Off", tint: .secondary))
            }
        }
    }

    // MARK: - Volume
    private func pollVolume() {
        Task.detached(priority: .utility) { [weak self] in
            let script = "output volume of (get volume settings) & \",\" & output muted of (get volume settings)"
            var error: NSDictionary?
            guard let asObj = NSAppleScript(source: script) else { return }
            let res = asObj.executeAndReturnError(&error)
            guard error == nil, let str = res.stringValue else { return }
            let parts = str.split(separator: ",")
            guard parts.count == 2, let volInt = Double(parts[0]) else { return }
            let muted = parts[1].trimmingCharacters(in: .whitespaces) == "true"
            let normalized = volInt / 100.0

            await MainActor.run {
                guard let self else { return }
                let changed = (self.lastObservedVolume != nil && abs((self.lastObservedVolume ?? 0) - normalized) > 0.02)
                    || (self.lastObservedMute != nil && self.lastObservedMute != muted)
                self.lastObservedVolume = normalized
                self.lastObservedMute = muted
                self.volumeLevel = normalized
                self.isMuted = muted
                if changed {
                    let icon = muted || normalized == 0 ? "speaker.slash.fill" : (normalized > 0.6 ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                    self.onVolumeOrBrightnessHUD?(HUDBanner(
                        icon: icon,
                        title: muted ? "Muted" : "Volume",
                        value: muted ? 0 : normalized,
                        tint: muted ? .red : .white
                    ))
                }
            }
        }
    }

    func setVolume(_ value: Double) {
        let clamped = min(max(value, 0), 1)
        volumeLevel = clamped
        lastObservedVolume = clamped
        let pct = Int(round(clamped * 100))
        Task.detached {
            let script = "set volume output volume \(pct)"
            var err: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&err)
        }
    }

    func toggleMute() {
        let next = !isMuted
        isMuted = next
        lastObservedMute = next
        Task.detached {
            let script = "set volume output muted \(next ? "true" : "false")"
            var err: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&err)
        }
    }
}

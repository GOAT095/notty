import SwiftUI
import AVFoundation

struct UtilitiesTabView: View {
    @ObservedObject var state: AppState
    @ObservedObject var system: SystemMonitorService
    @ObservedObject var windowSnap: WindowSnapService
    @ObservedObject var devMonitor: DevMonitorService

    @StateObject private var subPage = LocalBox(0) // 0 = Tools & Snap, 1 = Dev & AI, 2 = Camera Mirror

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Picker("", selection: $subPage.value) {
                    Text("System & Snap").tag(0)
                    Text("Dev & AI").tag(1)
                    Text("Mirror").tag(2)
                }
                .pickerStyle(.segmented)
                .frame(width: 260)

                Spacer()

                if subPage.value == 1 {
                    Button(action: { devMonitor.refresh() }) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.system(size: 10.5))
                    }
                    .buttonStyle(NottyPillButtonStyle())
                }
            }
            .onChange(of: subPage.value) { _, newVal in
                state.isCameraMirrorActive = (newVal == 2)
                if newVal == 1 {
                    devMonitor.refresh()
                }
            }
            .onDisappear {
                state.isCameraMirrorActive = false
            }

            if subPage.value == 0 {
                systemAndSnapView
            } else if subPage.value == 1 {
                devAndAIView
            } else {
                CameraMirrorView()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.12), lineWidth: 1))
            }
        }
    }

    private var systemAndSnapView: some View {
        HStack(spacing: 12) {
            // Left: System Stats
            VStack(alignment: .leading, spacing: 8) {
                Text("System Load")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))

                HStack {
                    Label("CPU", systemImage: "cpu")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text("\(Int(system.cpuUsage * 100))%")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.cyan)
                }

                // CPU Sparkline
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<system.cpuHistory.count, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color.cyan.opacity(0.8))
                            .frame(maxWidth: .infinity)
                            .frame(height: max(3, CGFloat(system.cpuHistory[idx]) * 30))
                    }
                }
                .frame(height: 32)

                HStack {
                    Label("RAM", systemImage: "memorychip")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Text(String(format: "%.1f / %.0f GB", system.memoryUsedGB, system.memoryTotalGB))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.purple)
                }

                ProgressView(value: min(system.memoryUsedGB / max(system.memoryTotalGB, 1), 1))
                    .tint(.purple)
                    .controlSize(.small)

                HStack(spacing: 8) {
                    Button(action: {
                        state.isKeyboardLocked = true
                    }) {
                        Label("Clean Lock", systemImage: "keyboard.badge.ellipsis")
                            .font(.system(size: 10.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NottyPillButtonStyle(tint: .orange.opacity(0.24)))

                    Button(action: {
                        windowSnap.pickScreenColor()
                    }) {
                        Label("Eyedropper", systemImage: "eyedropper")
                            .font(.system(size: 10.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(NottyPillButtonStyle(tint: .pink.opacity(0.24)))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Right: Window Snapping
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Window Snap")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    if !windowSnap.hasAccessibilityPermission {
                        Button("Enable AX") {
                            windowSnap.requestAccessibilityPermission()
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .buttonStyle(NottyPillButtonStyle(tint: .yellow.opacity(0.3)))
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(WindowSnapLayout.allCases) { layout in
                        Button(action: {
                            windowSnap.snapFrontmostWindow(layout)
                        }) {
                            VStack(spacing: 4) {
                                Image(systemName: layout.icon)
                                    .font(.system(size: 16))
                                    .foregroundStyle(.white)
                                Text(layout.rawValue)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var devAndAIView: some View {
        HStack(spacing: 12) {
            // Local AI Tools
            VStack(alignment: .leading, spacing: 6) {
                Text("Local AI Tools")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))

                ForEach(devMonitor.aiTools) { tool in
                    HStack(spacing: 8) {
                        Image(systemName: tool.icon)
                            .font(.system(size: 12))
                            .foregroundStyle(tool.detected ? .green : .white.opacity(0.35))
                            .frame(width: 16)
                        Text(tool.name)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(tool.detail)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(tool.detected ? .green : .white.opacity(0.4))
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                Spacer()
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Listening Dev Ports
            VStack(alignment: .leading, spacing: 6) {
                Text("Listening Ports")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))

                if devMonitor.listeningPorts.isEmpty {
                    Text("No active TCP listeners found.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 4) {
                            ForEach(devMonitor.listeningPorts) { port in
                                HStack {
                                    Text(port.process)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text(":\(port.port)")
                                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.cyan)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .onTapGesture {
                                    state.clipboard.copyText("http://localhost:\(port.port)")
                                    state.showHUD(HUDBanner(icon: "link", title: "Copied localhost:\(port.port)", tint: .cyan))
                                }
                            }
                        }
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
}

struct CameraMirrorView: NSViewRepresentable {
    func makeNSView(context: Context) -> CameraPreviewNSView {
        CameraPreviewNSView()
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {}
}

final class CameraPreviewNSView: NSView {
    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupCamera()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        session.stopRunning()
    }

    private func setupCamera() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            return
        }
        session.sessionPreset = .medium
        if session.canAddInput(input) {
            session.addInput(input)
        }
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer.frame = bounds
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        self.layer?.addSublayer(layer)
        self.previewLayer = layer

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.session.startRunning()
        }
    }

    override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }
}

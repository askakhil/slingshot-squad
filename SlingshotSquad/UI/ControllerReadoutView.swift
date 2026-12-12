import SwiftUI

struct ControllerReadoutView: View {
    @State private var monitor = ControllerMonitor()

    var body: some View {
        Group {
            if let name = monitor.controllerName {
                connected(name: name)
            } else {
                waiting
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.92))
        .foregroundStyle(.white)
        .monospacedDigit()
        .onAppear { monitor.start() }
        .onDisappear { monitor.stop() }
    }

    private var waiting: some View {
        VStack(spacing: 12) {
            Image(systemName: "gamecontroller")
                .font(.system(size: 56))
            Text("No controller connected")
                .font(.title2.bold())
            Text("Pair a DualSense: hold PS + Create until the light bar flashes, then pick it in Settings → Bluetooth.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
    }

    private func connected(name: String) -> some View {
        let r = monitor.reading
        return HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                header(name: name)
                HStack(spacing: 24) {
                    angle("Pitch", r.tilt.pitch)
                    angle("Roll", r.tilt.roll)
                }
                Text(r.motionSource.rawValue)
                    .font(.caption)
                    .foregroundStyle(r.motionSource == .none ? .red : .secondary)
                vector("Accel (g)", r.acceleration)
                vector("Gyro (rad/s)", r.rotationRate)
            }
            VStack(alignment: .leading, spacing: 12) {
                trigger("L2", r.leftTrigger)
                trigger("R2", r.rightTrigger)
                stick("Left stick", r.leftStick)
                stick("Right stick", r.rightStick)
                Text("Pressed: " + (r.pressed.isEmpty ? "—" : r.pressed.joined(separator: ", ")))
                    .font(.callout)
                    .lineLimit(2)
            }
            .frame(maxWidth: 320)
        }
    }

    private func header(name: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "gamecontroller.fill")
            Text(name).font(.headline)
            if monitor.isDualSense {
                Text("DualSense").font(.caption.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.blue, in: Capsule())
            }
            Text("\(monitor.updatesPerSecond) Hz").font(.caption).foregroundStyle(.secondary)
            if let level = monitor.batteryLevel {
                Text("🔋 \(Int(level * 100))%").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func angle(_ label: String, _ degrees: Double) -> some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(String(format: "%+6.1f°", degrees))
                .font(.system(size: 48, weight: .bold, design: .rounded))
        }
    }

    private func vector(_ label: String, _ v: (x: Double, y: Double, z: Double)) -> some View {
        Text(String(format: "%@  x %+.2f  y %+.2f  z %+.2f", label, v.x, v.y, v.z))
            .font(.caption.monospaced())
            .foregroundStyle(.secondary)
    }

    private func trigger(_ label: String, _ value: Float) -> some View {
        HStack {
            Text(label).font(.headline).frame(width: 32, alignment: .leading)
            ProgressView(value: Double(value))
                .tint(value > 0.95 ? .orange : .blue)
            Text(String(format: "%.2f", value)).frame(width: 44, alignment: .trailing)
        }
    }

    private func stick(_ label: String, _ v: (x: Float, y: Float)) -> some View {
        Text(String(format: "%@  x %+.2f  y %+.2f", label, v.x, v.y))
            .font(.callout)
    }
}

#Preview {
    ControllerReadoutView()
}

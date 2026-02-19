import SwiftUI
import AudioKit

// MARK: - InfoPanel
struct InfoPanel: View {
    @ObservedObject var conductor: AudioRecorderManager

    var body: some View {
        VStack(spacing: 15) {
            HStack {
                VStack(alignment: .leading) {
                    Text("주파수")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(conductor.data.pitch, specifier: "%.1f") Hz")
                        .font(.title2)
                        .bold()
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("음계")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(conductor.data.noteNameWithSharps)")
                        .font(.title2)
                        .bold()
                }
            }

            VStack(alignment: .leading) {
                Text("음량")
                    .font(.caption)
                    .foregroundColor(.secondary)

                GeometryReader { geometry in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [.green, .yellow, .red], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geometry.size.width * CGFloat(min(1.0, conductor.data.amplitude)), height: 8)
                }
                .frame(height: 8)
            }

            if conductor.isPlaying {
                HStack {
                    Image(systemName: "music.note").foregroundColor(.purple)
                    Text("재생 중").font(.caption).foregroundColor(.purple)
                }
            }

            InputDevicePicker(device: conductor.initialDevice)
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 15).fill(.regularMaterial).shadow(radius: 10))
    }
}

// MARK: - InputDevicePicker
struct InputDevicePicker: View {
    @State var device: Device

    var body: some View {
        Picker("입력: \(device.deviceID)", selection: $device) {
            ForEach(getDevices(), id: \.self) { Text($0.deviceID) }
        }
        .pickerStyle(MenuPickerStyle())
        .onChange(of: device, perform: setInputDevice)
    }

    func getDevices() -> [Device] { AudioEngine.inputDevices.compactMap { $0 } }

    func setInputDevice(to device: Device) {
        do { try AudioEngine.setInputDevice(device) } catch { print(error) }
    }
}

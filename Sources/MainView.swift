import SwiftUI

/// A live clock in an AppKit view.
struct ClockPreview: NSViewRepresentable {
    var config: NguvaConfig
    var frozen: Date?
    var drift = true

    func makeNSView(context: Context) -> ClockView {
        let v = ClockView(frame: .zero, config: config, frozen: frozen)
        v.allowsDrift = drift
        return v
    }
    func updateNSView(_ v: ClockView, context: Context) {
        if v.config != config { v.config = config }
    }
}

let stillMoment: Date = {
    var c = DateComponents()
    c.year = 2026; c.month = 12; c.day = 22; c.hour = 10; c.minute = 9; c.second = 36
    return Calendar.current.date(from: c) ?? Date()
}()

struct MainView: View {
    @ObservedObject var model = Model.shared

    var body: some View {
        HStack(spacing: 0) {
            ClockPreview(config: model.config)
                .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            Sidebar(model: model)
                .frame(width: 340)
        }
        .frame(minWidth: 900, minHeight: 640)
        .ignoresSafeArea()
    }
}

private struct Section<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(.secondary)
            content
        }
    }
}

struct Sidebar: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    Section(title: "Colour") { palettes }
                    Section(title: "Dial") { dials }
                    Section(title: "Typeface") { typefaces }
                    Section(title: "Seconds") {
                        Picker("", selection: $model.config.seconds) {
                            ForEach(SecondsMode.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    Section(title: "Details") {
                        Toggle("Date window at three o'clock", isOn: $model.config.date)
                        Toggle("Minute numbers around the dial", isOn: $model.config.minutes)
                        Toggle("Dim after an hour", isOn: $model.config.dim)
                    }
                    Section(title: "Burn-in guard") {
                        Picker("", selection: $model.config.burnGuard) {
                            ForEach(BurnGuard.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden()
                        Text(model.config.burnGuard == .gentle
                             ? "The clock drifts a little across the screen every fifteen minutes, so nothing sits still for long."
                             : "A wider drift every eight minutes, and the dial slowly breathes in size. Best for OLED and plasma screens.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 40)
                .padding(.bottom, 20)
            }
            Divider()
            actions.padding(20)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Nguva")
                .font(.custom(Typeface.jost.name(.brand), size: 26))
            Text("A wall clock for your screen saver")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var palettes: some View {
        VStack(alignment: .leading, spacing: 12) {
            swatches(Palette.soft, label: "Soft")
            swatches(Palette.deep, label: "Deep")
            swatches(Palette.bold, label: "Bold")
            Text(model.config.palette.title)
                .font(.system(size: 12, weight: .medium))
        }
    }

    private func swatches(_ list: [Palette], label: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 7), count: 8), alignment: .leading, spacing: 9) {
                ForEach(list, id: \.self) { p in
                    let c = p.colors
                    let on = model.config.palette == p
                    Button { model.config.palette = p } label: {
                        ZStack {
                            Circle().fill(Color(nsColor: c.surface))
                            Circle().stroke(Color.primary.opacity(0.14), lineWidth: 1)
                            Capsule().fill(Color(nsColor: c.glows ? c.lume : c.ink)).frame(width: 2.2, height: 9).offset(y: -3.5)
                                .shadow(color: c.glows ? Color(nsColor: c.glow).opacity(0.9) : .clear, radius: 2)
                            Capsule().fill(Color(nsColor: c.accent)).frame(width: 1.2, height: 11).rotationEffect(.degrees(120)).offset(x: 3.5, y: 2)
                        }
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(Color.primary.opacity(on ? 0.9 : 0), lineWidth: 1.5).padding(-3))
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(p.title)
                }
            }
            .padding(.leading, 3)
        }
    }

    private var dials: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(88), spacing: 10), count: 3), alignment: .leading, spacing: 12) {
            ForEach(DialStyle.allCases, id: \.self) { s in
                let on = model.config.style == s
                Button { model.config.style = s } label: {
                    VStack(spacing: 6) {
                        ClockPreview(config: thumb(s), frozen: stillMoment, drift: false)
                            .frame(width: 88, height: 88)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(on ? 0.9 : 0.08), lineWidth: on ? 2 : 1))
                        Text(s.title).font(.system(size: 11, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? .primary : .secondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func thumb(_ s: DialStyle) -> NguvaConfig {
        var c = model.config
        c.style = s
        c.seconds = .sweep
        c.minutes = false
        return c
    }

    private var typefaces: some View {
        VStack(spacing: 6) {
            ForEach(Typeface.allCases, id: \.self) { t in
                let on = model.config.typeface == t
                Button { model.config.typeface = t } label: {
                    HStack(spacing: 14) {
                        Text("12 3 6")
                            .font(.custom(t.name(.numeral), size: 21 * t.scale))
                            .frame(width: 92, alignment: .leading)
                        Text(t.title).font(.system(size: 12))
                        Spacer()
                        if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(on ? 0.08 : 0.03)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !model.installed {
                Button { model.install() } label: {
                    Text("Install Screen Saver").frame(maxWidth: .infinity)
                }
                .controlSize(.large).buttonStyle(.borderedProminent)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text(model.needsUpdate ? "An older version is installed" : "Screen saver installed")
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Button(model.needsUpdate ? "Update" : "Remove") {
                        model.needsUpdate ? model.install() : model.uninstall()
                    }
                    .buttonStyle(.link).font(.system(size: 12))
                }
                HStack {
                    Button { Installer.openSystemSettings() } label: { Text("Choose in Settings…").frame(maxWidth: .infinity) }
                    Button { Installer.startScreenSaver() } label: { Text("Start Now").frame(maxWidth: .infinity) }
                }
                .controlSize(.large)
            }
            Button { FullScreen.shared.show(model.config) } label: {
                Text("Full-Screen Clock").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .keyboardShortcut(.return, modifiers: .command)
            if let m = model.message {
                Text(m).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

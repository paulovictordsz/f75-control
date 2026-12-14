import F75Kit
import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case lighting = "Iluminação"
    case patterns = "Padrões"
    case keys = "Teclas"
    case system = "Mac e sistema"
    var id: String { rawValue }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @AppStorage("tab") private var tab: Tab = .lighting

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if model.connected, model.lighting != nil {
                Picker("", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                // Same height for every tab: a menu bar window grows to fit its
                // tallest content and never shrinks back, leaving an empty frame.
                ScrollView {
                    Group {
                        switch tab {
                        case .lighting: LightingView()
                        case .patterns: PatternsView()
                        case .keys: KeysView()
                        case .system: SystemView()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .disabled(model.busy && tab == .keys)
                }
                .frame(height: 600)
            } else {
                disconnected
            }
            footer
        }
        .padding(14)
        .frame(width: 540)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "keyboard.fill").font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text("AULA F75").font(.headline)
                HStack(spacing: 4) {
                    Circle().fill(model.connected || model.battery != nil ? Color.green : Color.secondary).frame(width: 7, height: 7)
                    Text(statusText).font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
            if model.busy { ProgressView().controlSize(.small) }
            batteryBadge
            if model.connected || model.battery != nil {
                Button {
                    if model.connected { model.refresh() } else { model.refreshBattery() }
                } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless)
                    .help(model.connected ? "Ler o teclado de novo" : "Ler a bateria de novo")
            }
        }
    }

    private var statusText: String {
        if model.connected { return "Conectado pelo cabo" }
        if let b = model.battery { return "Conectado por \(b.link)" }
        return "Desconectado"
    }

    @ViewBuilder private var batteryBadge: some View {
        if let b = model.battery {
            HStack(spacing: 4) {
                Image(systemName: b.externalPower ? "battery.100.bolt" : Self.batteryIcon(b.level))
                    .foregroundColor(b.level <= 15 && !b.externalPower ? .red : .primary)
                Text(b.externalPower ? "Na tomada" : "\(b.level)%").monospacedDigit()
            }
            .font(.callout)
            .help("Bateria do teclado, lida pelo \(b.link)")
        } else if model.connected {
            Label("Carregando", systemImage: "battery.100.bolt").font(.caption).foregroundColor(.secondary)
                .help("Pelo cabo o teclado não informa a porcentagem. Use Bluetooth ou o receptor 2.4 GHz para ver o nível.")
        }
    }

    private static func batteryIcon(_ level: Int) -> String {
        switch level {
        case ..<13: return "battery.0"
        case ..<38: return "battery.25"
        case ..<63: return "battery.50"
        case ..<88: return "battery.75"
        default: return "battery.100"
        }
    }

    private var disconnected: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.needsPermission {
                Text("O macOS precisa liberar o acesso ao teclado.").font(.subheadline.weight(.semibold))
                Text("Abra Ajustes do Sistema › Privacidade e Segurança › Monitoramento de Entrada, ative \"F75 Control\" e abra o app de novo.")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Abrir Monitoramento de Entrada") { model.openPrivacySettings() }
            } else if model.battery != nil {
                Text("Pelo \(model.battery!.link) o app mostra só a bateria.").font(.subheadline.weight(.semibold))
                Text("Para mudar cores, efeitos e teclas, conecte o cabo USB-C com a chave de trás na posição de cabo. Pelo sem fio o app não grava nada no teclado, por segurança.")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Conecte o F75 pelo cabo USB-C com a chave de trás na posição de cabo.")
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                Text("O app detecta o teclado sozinho quando ele é conectado.").font(.caption).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            if let m = model.message, !(model.needsPermission && !model.connected) {
                Image(systemName: model.messageIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundColor(model.messageIsError ? .orange : .green)
                Text(m).font(.caption).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Sair") { NSApp.terminate(nil) }.controlSize(.small)
        }
    }
}

// MARK: - Lighting

struct LightingView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var brightness = Box(5.0)
    @StateObject private var speed = Box(2.0)
    @StateObject private var customColor = Box(RGB(0, 120, 255))
    @StateObject private var editingColor = Box(false)

    private var effect: Int { model.lighting?.effect ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Efeito")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(Effect.all) { e in
                    Button { model.setEffect(e.id) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: e.symbol).font(.system(size: 14))
                            Text(e.name).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 6).fill(e.id == effect ? Color.accentColor.opacity(0.85) : Color.secondary.opacity(0.12)))
                        .foregroundColor(e.id == effect ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            let info = Effect.named(effect)
            HStack {
                Text("Brilho").frame(width: 80, alignment: .leading)
                Slider(value: $brightness.value, in: 0...100, step: 1) { editing in
                    if !editing { model.setBrightnessPercent(Int(brightness.value)) }
                }
                Text("\(Int(brightness.value))%").monospacedDigit().frame(width: 38, alignment: .trailing)
                Button { brightness.value = 0; model.setBrightnessPercent(0) } label: { Image(systemName: "lightbulb.slash") }
                    .buttonStyle(.borderless).help("Apagar as luzes")
            }
            if !model.canDimBelowMinimum {
                Text("Neste efeito o mínimo é o do próprio teclado. Para ficar mais fraco, use uma cor fixa (não multicolor) ou o modo Por tecla.")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if Int(brightness.value) > 0, Int(brightness.value) <= Dimming.lowTop {
                Text("Abaixo de \(Dimming.lowTop + 1)% o app escurece a própria cor; em cores misturadas, o tom pode mudar um pouco.")
                    .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if info?.hasSpeed == true {
                HStack {
                    Text("Velocidade").frame(width: 80, alignment: .leading)
                    Slider(value: $speed.value, in: 0...4, step: 1) { editing in
                        if !editing { model.setSpeed(Int(speed.value)) }
                    }
                    Text("\(Int(speed.value))").monospacedDigit().frame(width: 18)
                    Spacer().frame(width: 20)
                }
            }
            if info?.hasColor == true, let l = model.lighting {
                let idx = l.colorIndex(of: effect)
                SectionTitle("Cor do efeito")
                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { i in
                        let c = model.fullPaletteColor(effect: effect, index: i) ?? .white
                        Circle().fill(c.color).frame(width: 24, height: 24)
                            .overlay(Circle().strokeBorder(idx == i ? Color.primary : Color.secondary.opacity(0.3), lineWidth: idx == i ? 2.5 : 0.5))
                            .onTapGesture { model.setColorIndex(i) }
                    }
                    Circle()
                        .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                        .frame(width: 24, height: 24)
                        .overlay(Circle().strokeBorder(idx == 7 ? Color.primary : Color.clear, lineWidth: 2.5))
                        .onTapGesture { model.setColorIndex(7) }
                        .help("Multicolor")
                    Spacer()
                    if idx < 7 {
                        Button(editingColor.value ? "Fechar" : "Personalizar cor…") {
                            customColor.value = model.fullPaletteColor(effect: effect, index: idx) ?? customColor.value
                            editingColor.value.toggle()
                        }
                        .controlSize(.small)
                    }
                }
                if editingColor.value, idx < 7 {
                    ColorChooser(color: $customColor.value)
                    HStack {
                        Spacer()
                        Button("Aplicar esta cor") { model.setPaletteColor(customColor.value) }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            if effect == Effect.custom {
                Text("Mostrando seu padrão de cores por tecla. Edite na aba Padrões.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .onAppear(perform: sync)
        .onChange(of: model.lighting) { _ in sync() }
    }

    private func sync() {
        guard let l = model.lighting else { return }
        brightness.value = Double(model.brightnessPercent)
        speed.value = Double(l.speed(of: l.effect))
        if l.colorIndex(of: l.effect) >= 7 { editingColor.value = false }
    }
}

// MARK: - Patterns

struct PatternsView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var brush = Box(RGB(0, 120, 255))
    @StateObject private var accent = Box(RGB(255, 0, 150))
    @StateObject private var newName = Box("")
    @StateObject private var showAccent = Box(false)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KeyboardCanvas(width: 512, fill: { model.editorColors[$0.id] }, paintOnDrag: true) { k in
                if model.editorColors[k.id] != brush.value { model.editorColors[k.id] = brush.value }
            }
            Text("Clique ou arraste sobre as teclas para pintar com a cor escolhida.")
                .font(.caption).foregroundColor(.secondary)

            ColorChooser(color: $brush.value)

            HStack(spacing: 6) {
                Text("Prontos:").font(.caption)
                Button("Tudo") { model.editorColors = PatternPresets.solid(brush.value) }
                Button("Gradiente") { model.editorColors = PatternPresets.gradient(brush.value, accent.value) }
                Button("Vertical") { model.editorColors = PatternPresets.vertical(brush.value, accent.value) }
                Button("Arco-íris") { model.editorColors = PatternPresets.rainbow() }
                Button("WASD") { model.editorColors = PatternPresets.gamer(base: brush.value, accent: accent.value) }
                Button("Dois tons") { model.editorColors = PatternPresets.twoTone(base: brush.value, accent: accent.value) }
            }
            .controlSize(.small)

            DisclosureGroup(isExpanded: $showAccent.value) {
                ColorChooser(color: $accent.value)
            } label: {
                HStack {
                    Text("Segunda cor (gradiente e destaque)").font(.caption)
                    Circle().fill(accent.value.color).frame(width: 12, height: 12)
                }
            }

            HStack {
                Button("Ler do teclado") { model.editorColors = model.fullCustomColors }
                    .disabled(model.deviceColors.isEmpty)
                Spacer()
                Button("Aplicar no teclado") { model.applyColors(model.editorColors) }
                    .buttonStyle(.borderedProminent)
            }

            Divider()
            SectionTitle("Meus padrões")
            HStack {
                TextField("Nome do padrão", text: $newName.value).textFieldStyle(.roundedBorder)
                Button("Salvar atual") {
                    model.saveCurrentPattern(named: newName.value)
                    newName.value = ""
                }
            }
            if model.patterns.isEmpty {
                Text("Nenhum padrão salvo ainda.").font(.caption).foregroundColor(.secondary)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(model.patterns) { p in patternRow(p) }
                    }
                }
                .frame(maxHeight: 120)
            }
            Toggle("Aplicar meu padrão principal sempre que o teclado conectar", isOn: $model.autoApplyDefault)
                .font(.caption)
        }
    }

    private func patternRow(_ p: ColorPattern) -> some View {
        HStack(spacing: 8) {
            Button {
                model.defaultPatternID = p.id
            } label: {
                Image(systemName: model.defaultPatternID == p.id ? "star.fill" : "star")
                    .foregroundColor(model.defaultPatternID == p.id ? .yellow : .secondary)
            }
            .buttonStyle(.borderless)
            .help("Definir como padrão principal")
            HStack(spacing: 0) {
                ForEach(Array(stride(from: 0, to: Layout.keys.count, by: 6)), id: \.self) { i in
                    Rectangle().fill(p.colors[Layout.keys[i].id].color)
                }
            }
            .frame(width: 70, height: 12)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            Text(p.name).lineLimit(1)
            Spacer()
            Button("Editar") { model.editorColors = p.colors }.controlSize(.small)
            Button("Aplicar") {
                model.editorColors = p.colors
                model.applyColors(p.colors, note: "Padrão \"\(p.name)\" aplicado.")
            }
            .controlSize(.small)
            Button { model.deletePattern(p) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
        }
    }
}

// MARK: - Keys

struct KeysView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var selected = Box<Int?>(nil)

    private var changedKeys: Set<Int> {
        Set(Layout.keys.map(\.id).filter { i in
            guard let a = model.action(at: i), let o = model.originalAction(at: i) else { return false }
            return a != o
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            KeyboardCanvas(
                width: 512,
                fill: { _ in nil },
                label: { k in model.action(at: k.id).map(Keycodes.label) ?? k.legend },
                highlighted: selected.value.map { [$0] } ?? [],
                marked: changedKeys
            ) { k in selected.value = k.id }

            Text("Clique numa tecla para mudar o que ela faz. Teclas com borda laranja estão diferentes do original.")
                .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)

            if let i = selected.value, let key = Layout.key(i) {
                let current = model.action(at: i).map(Keycodes.label) ?? "?"
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tecla \(key.legend) — faz: \(current)").font(.subheadline.weight(.semibold))
                    if i == F75.fnIndex {
                        Text("A tecla Fn não pode ser alterada: sem ela os atalhos do teclado (Fn+E, luzes, Bluetooth) ficam inacessíveis.")
                            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack {
                            Menu("Mudar para…") {
                                ForEach(Keycodes.groups) { g in
                                    Menu(g.name) {
                                        ForEach(g.options) { o in
                                            Button(o.name) { model.remap(i, to: o.action) }
                                        }
                                    }
                                }
                            }
                            .frame(width: 170)
                            if let o = model.originalAction(at: i), o != model.action(at: i) {
                                Button("Voltar ao original (\(Keycodes.label(o)))") { model.remap(i, to: o) }
                            }
                        }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
            }

            HStack {
                Text("A camada Fn (atalhos de fábrica) não é alterada.").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("Restaurar todas as teclas") { model.restoreAllKeys() }
                    .disabled(changedKeys.isEmpty)
            }
        }
    }
}

// MARK: - Mac & system

struct SystemView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var confirmRestore = Box(false)

    static let sleepChoices = [60, 120, 300, 600, 1200]

    var body: some View {
        if let l = model.lighting {
            Form {
                Section {
                    Picker("Modo do sistema", selection: Binding(get: { l.os }, set: { model.setOS($0) })) {
                        ForEach(OSMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Mac deixa as teclas de função e mídia no jeito do macOS. É o mesmo que Fn+E no teclado (Fn+W volta para Windows).")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    Toggle("Ordem de Mac nos modificadores (⌃ ⌥ ⌘ ao lado do espaço)", isOn: Binding(
                        get: { model.macModifierOrder }, set: { model.setMacModifierOrder($0) }))
                    Text("Troca as teclas Win e Alt de lugar: Alt vira ⌥ Option e Win vira ⌘ Command, colado no espaço como num teclado Apple.")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    Toggle("Travar a tecla Win / ⌘", isOn: Binding(get: { l.winLock }, set: { model.setWinLock($0) }))
                }
                Section {
                    Picker("Botão giratório", selection: Binding(get: { l.knob }, set: { model.setKnob($0) })) {
                        ForEach(KnobMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker("Barra ao lado do Esc", selection: Binding(get: { l.sideLight }, set: { model.setSideLight($0) })) {
                        ForEach(SideLight.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Text("A barra só tem luz branca, sem ajuste de cor ou intensidade. Com o cabo ligado, o próprio teclado a acende para mostrar a carga da bateria, mesmo desligada aqui; isso não dá para mudar por software.")
                        .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                    Picker("Apagar após (sem fio)", selection: Binding(get: { l.sleepSeconds }, set: { model.setSleep($0) })) {
                        ForEach(Self.sleepChoices, id: \.self) { Text("\($0 / 60) min").tag($0) }
                        if !Self.sleepChoices.contains(l.sleepSeconds) {
                            Text(l.sleepSeconds == 0 ? "Nunca" : "\(l.sleepSeconds / 30 * 30) s").tag(l.sleepSeconds)
                        }
                    }
                }
                Section {
                    HStack {
                        Button("Salvar backup agora") { model.saveBackupNow() }
                        Button("Restaurar estado original…") { confirmRestore.value = true }
                            .disabled(model.originalBackup == nil)
                        Spacer()
                        Button { model.revealSupportFolder() } label: { Image(systemName: "folder") }
                            .buttonStyle(.borderless).help("Abrir a pasta de backups")
                    }
                    if let d = model.originalBackup?.created {
                        Text("O estado original foi salvo em \(d.formatted(date: .abbreviated, time: .shortened)), na primeira conexão.")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 560)
            .alert("Restaurar o estado original?", isPresented: $confirmRestore.value) {
                Button("Restaurar", role: .destructive) { model.restoreOriginal() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Volta as teclas, cores, paletas e iluminação para como estavam na primeira vez que o app conectou.")
            }
        }
    }
}

// Умный дом Yandex для Mac — приложение в строке меню macOS для управления Умным домом Яндекса.
// API: https://yandex.ru/dev/dialogs/smart-home/doc/ru/concepts/platform-protocol

import SwiftUI
import AppKit
import Security
import ServiceManagement

// MARK: - JSON helpers

func isJSONBool(_ v: Any?) -> Bool {
    guard let n = v as? NSNumber else { return false }
    return CFGetTypeID(n) == CFBooleanGetTypeID()
}
func asBool(_ v: Any?) -> Bool? { isJSONBool(v) ? (v as! NSNumber).boolValue : nil }
func asDouble(_ v: Any?) -> Double? {
    guard let n = v as? NSNumber, !isJSONBool(n) else { return nil }
    return n.doubleValue
}

// MARK: - Models

struct Capability: Identifiable {
    var type: String
    var instance: String?
    var value: Any?
    var parameters: [String: Any]
    var id: String { type + "|" + (instance ?? "") }
    var shortType: String { type.replacingOccurrences(of: "devices.capabilities.", with: "") }

    init(_ d: [String: Any]) {
        type = d["type"] as? String ?? ""
        parameters = d["parameters"] as? [String: Any] ?? [:]
        let state = d["state"] as? [String: Any]
        instance = (state?["instance"] as? String) ?? (parameters["instance"] as? String)
        value = state?["value"]
    }
}

struct DeviceProperty: Identifiable {
    var type: String
    var instance: String
    var value: Any?
    var unit: String?
    var id: String { type + "|" + instance }

    init(_ d: [String: Any]) {
        type = d["type"] as? String ?? ""
        let p = d["parameters"] as? [String: Any] ?? [:]
        let s = d["state"] as? [String: Any]
        instance = (s?["instance"] as? String) ?? (p["instance"] as? String) ?? ""
        value = s?["value"]
        unit = p["unit"] as? String
    }

    var display: String? {
        if let d = asDouble(value) {
            let num = d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d)
            return num + L.unit(unit)
        }
        if let s = value as? String { return L.events[s] ?? s }
        return nil
    }
}

struct Device: Identifiable {
    var id: String
    var name: String
    var type: String
    var room: String?
    var capabilities: [Capability]
    var properties: [DeviceProperty]
    var state: String?

    init(_ d: [String: Any]) {
        id = d["id"] as? String ?? UUID().uuidString
        name = d["name"] as? String ?? "Устройство"
        type = d["type"] as? String ?? ""
        room = d["room"] as? String
        capabilities = (d["capabilities"] as? [[String: Any]] ?? []).map { Capability($0) }
        properties = (d["properties"] as? [[String: Any]] ?? []).map { DeviceProperty($0) }
        state = d["state"] as? String
    }

    var onOff: Capability? { capabilities.first { $0.type == "devices.capabilities.on_off" } }
    var isOn: Bool { asBool(onOff?.value) ?? false }
    var isOffline: Bool { state == "offline" }
    var extraCapabilities: [Capability] {
        capabilities.filter { ["range", "color_setting", "mode", "toggle"].contains($0.shortType) }
    }
}

struct Room: Identifiable { let id: String; let name: String }
struct Scenario: Identifiable { let id: String; let name: String; let isActive: Bool }
struct DeviceSection: Identifiable { let id: String; let title: String; let devices: [Device] }

// MARK: - Labels

enum L {
    static let unitMap: [String: String] = [
        "unit.percent": "%", "unit.temperature.celsius": "°C", "unit.temperature.kelvin": " K",
        "unit.ppm": " ppm", "unit.watt": " Вт", "unit.volt": " В", "unit.ampere": " А",
        "unit.illumination.lux": " лк", "unit.kilowatt_hour": " кВт·ч",
        "unit.pressure.mmhg": " мм рт. ст.", "unit.density.mcg_m3": " мкг/м³",
    ]
    static func unit(_ u: String?) -> String { u.flatMap { unitMap[$0] } ?? "" }

    static let instances: [String: String] = [
        "brightness": "Яркость", "temperature": "Температура", "volume": "Громкость",
        "channel": "Канал", "humidity": "Влажность", "open": "Открытие",
        "thermostat": "Режим", "fan_speed": "Скорость вентилятора", "work_speed": "Скорость",
        "cleanup_mode": "Режим уборки", "program": "Программа", "input_source": "Источник",
        "swing": "Направление обдува", "heat": "Нагрев", "coffee_mode": "Кофе", "tea_mode": "Чай",
        "mute": "Без звука", "backlight": "Подсветка", "controls_locked": "Блокировка",
        "ionization": "Ионизация", "keep_warm": "Подогрев", "oscillation": "Вращение", "pause": "Пауза",
    ]
    static func inst(_ i: String?) -> String { i.flatMap { instances[$0] } ?? (i ?? "") }

    static let modes: [String: String] = [
        "auto": "Авто", "cool": "Охлаждение", "heat": "Обогрев", "dry": "Осушение",
        "fan_only": "Вентиляция", "eco": "Эко", "quiet": "Тихий", "low": "Низкая",
        "medium": "Средняя", "high": "Высокая", "max": "Максимум", "min": "Минимум",
        "turbo": "Турбо", "normal": "Обычный", "night": "Ночной",
    ]
    static func mode(_ m: String) -> String { modes[m] ?? m }

    static let events: [String: String] = [
        "detected": "есть движение", "not_detected": "нет движения", "opened": "открыто",
        "closed": "закрыто", "leak": "протечка!", "dry": "сухо", "low": "низкий",
        "normal": "норма", "high": "высокий", "click": "нажатие",
        "double_click": "двойное нажатие", "long_press": "долгое нажатие",
    ]

    static func icon(_ t: String) -> String {
        let s = t.replacingOccurrences(of: "devices.types.", with: "")
        let table: [(String, String)] = [
            ("light", "lightbulb.fill"), ("socket", "powerplug.fill"), ("switch", "switch.2"),
            ("thermostat.ac", "air.conditioner.horizontal.fill"), ("thermostat", "thermometer.medium"),
            ("media_device.tv", "tv.fill"), ("media_device", "hifispeaker.fill"),
            ("smart_speaker", "homepod.fill"), ("sensor", "sensor.fill"),
            ("humidifier", "humidifier.fill"), ("purifier", "air.purifier.fill"),
            ("vacuum_cleaner", "fan.fill"), ("openable.curtain", "curtains.closed"),
            ("openable", "door.left.hand.closed"), ("cooking.kettle", "cup.and.saucer.fill"),
            ("cooking", "frying.pan.fill"), ("washing_machine", "washer.fill"),
            ("dishwasher", "dishwasher.fill"), ("camera", "video.fill"),
        ]
        let name = table.first { s.hasPrefix($0.0) }?.1 ?? "square.grid.2x2.fill"
        return NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil ? name : "square.grid.2x2.fill"
    }
}

// MARK: - Keychain

enum Keychain {
    static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "kg.tem.yandexhome",
        kSecAttrAccount as String: "oauth-token",
    ]
    static func save(_ v: String) {
        SecItemDelete(base as CFDictionary)
        var q = base
        q[kSecValueData as String] = Data(v.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
    static func load() -> String? {
        var q = base
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete() { SecItemDelete(base as CFDictionary) }
}

// MARK: - API

enum APIError: LocalizedError {
    case unauthorized
    case server(String)
    var errorDescription: String? {
        switch self {
        case .unauthorized: return "Токен недействителен или истёк. Получите новый в настройках."
        case .server(let m): return m
        }
    }
}

struct YandexAPI {
    let token: String

    func call(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> [String: Any] {
        guard let url = URL(string: "https://api.iot.yandex.net/v1.0/" + path) else {
            throw APIError.server("Неверный адрес запроса")
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 15
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 || code == 403 { throw APIError.unauthorized }
        let json = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
        if code >= 400 || (json["status"] as? String) == "error" {
            throw APIError.server((json["message"] as? String) ?? "Ошибка сервера (\(code))")
        }
        return json
    }
}

// MARK: - Store

@MainActor
final class HomeStore: ObservableObject {
    @Published var devices: [Device] = []
    @Published var rooms: [Room] = []
    @Published var scenarios: [Scenario] = []
    @Published var isLoading = false
    @Published var errorText: String?
    @Published var lastUpdate: Date?
    @Published var token: String? = Keychain.load()
    @Published var runningScenario: String?
    private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        Task { await refresh() }
    }

    var sections: [DeviceSection] {
        var used = Set<String>()
        var out: [DeviceSection] = []
        for r in rooms {
            let ds = devices.filter { $0.room == r.id }
            ds.forEach { used.insert($0.id) }
            if !ds.isEmpty { out.append(DeviceSection(id: r.id, title: r.name, devices: ds)) }
        }
        let rest = devices.filter { !used.contains($0.id) }
        if !rest.isEmpty { out.append(DeviceSection(id: "_none", title: "Без комнаты", devices: rest)) }
        return out
    }

    func setToken(_ t: String) {
        let clean = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        Keychain.save(clean)
        token = clean
        errorText = nil
        Task { await refresh() }
    }

    func logout() {
        Keychain.delete()
        token = nil
        devices = []; rooms = []; scenarios = []
    }

    func refresh() async {
        guard let token = token, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let j = try await YandexAPI(token: token).call("user/info")
            devices = (j["devices"] as? [[String: Any]] ?? []).map { Device($0) }
            rooms = (j["rooms"] as? [[String: Any]] ?? []).map {
                Room(id: $0["id"] as? String ?? "", name: $0["name"] as? String ?? "Комната")
            }
            scenarios = (j["scenarios"] as? [[String: Any]] ?? []).map {
                Scenario(id: $0["id"] as? String ?? "",
                         name: $0["name"] as? String ?? "Сценарий",
                         isActive: asBool($0["is_active"]) ?? true)
            }.filter { $0.isActive }
            errorText = nil
            lastUpdate = Date()
        } catch {
            errorText = error.localizedDescription
        }
    }

    func send(_ device: Device, type: String, state: [String: Any]) async {
        guard let token = token else { return }
        // Мгновенно показываем новое состояние, не дожидаясь ответа
        if state["relative"] == nil,
           let di = devices.firstIndex(where: { $0.id == device.id }),
           let ci = devices[di].capabilities.firstIndex(where: {
               $0.type == type && (type == "devices.capabilities.color_setting" || $0.instance == (state["instance"] as? String))
           }) {
            devices[di].capabilities[ci].value = state["value"]
            if let inst = state["instance"] as? String { devices[di].capabilities[ci].instance = inst }
        }
        let body: [String: Any] = ["devices": [["id": device.id, "actions": [["type": type, "state": state]]]]]
        do {
            let j = try await YandexAPI(token: token).call("devices/actions", method: "POST", body: body)
            if let ds = j["devices"] as? [[String: Any]],
               let caps = ds.first?["capabilities"] as? [[String: Any]],
               let st = caps.first?["state"] as? [String: Any],
               let ar = st["action_result"] as? [String: Any],
               (ar["status"] as? String) == "ERROR" {
                errorText = "\(device.name): " + ((ar["error_message"] as? String) ?? (ar["error_code"] as? String) ?? "не удалось выполнить")
            } else {
                errorText = nil
            }
        } catch {
            errorText = error.localizedDescription
        }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        await refresh()
    }

    func run(_ s: Scenario) async {
        guard let token = token else { return }
        runningScenario = s.id
        do {
            _ = try await YandexAPI(token: token).call("scenarios/\(s.id)/actions", method: "POST")
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        runningScenario = nil
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        await refresh()
    }
}

// MARK: - App

@main
struct YandexHomeApp: App {
    @StateObject private var store = HomeStore()

    var body: some Scene {
        MenuBarExtra {
            RootView().environmentObject(store)
        } label: {
            Image(systemName: "house.fill")
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Views

struct RootView: View {
    @EnvironmentObject var store: HomeStore
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if store.token == nil || showSettings {
                SettingsView(close: { showSettings = false })
            } else {
                HomeView()
            }
            AgencyBanner()
            DeveloperCredit()
            if let e = store.errorText {
                Divider()
                Text(e).font(.caption).foregroundColor(.red)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 360)
        .onAppear { Task { await store.refresh() } }
    }

    var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "house.fill").foregroundColor(.accentColor)
            Text("Умный дом Yandex").font(.headline)
            Spacer()
            if store.isLoading { ProgressView().controlSize(.small) }
            Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.borderless).help("Обновить")
            Button { showSettings.toggle() } label: { Image(systemName: "gearshape") }
                .buttonStyle(.borderless).help("Настройки")
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .buttonStyle(.borderless).help("Выйти из программы")
        }
        .padding(10)
    }
}

struct AgencyBanner: View {
    static let url = URL(string: "https://dobroe.agency/?utm_source=yandex_home_mac&utm_medium=app&utm_campaign=menubar_banner")!
    @State private var hover = false

    var body: some View {
        Button { NSWorkspace.shared.open(Self.url) } label: {
            HStack(spacing: 10) {
                Text("🕊").font(.system(size: 22))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Нужно больше заявок?").font(.system(size: 12, weight: .semibold))
                    Text("Агентство Добрых Дел: SEO и таргет с фокусом на продажи. Отвечаем за 20 минут.")
                        .font(.caption2).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Text("dobroe.agency →").font(.caption).fontWeight(.semibold).foregroundColor(.accentColor)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(hover ? 0.16 : 0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Открыть dobroe.agency")
        .padding(.horizontal, 10).padding(.bottom, 4).padding(.top, 4)
    }
}

struct DeveloperCredit: View {
    static let url = URL(string: "https://produmano.kg/?utm_source=yandex_home_mac&utm_medium=app&utm_campaign=developer_credit")!
    @State private var hover = false

    var body: some View {
        Button { NSWorkspace.shared.open(Self.url) } label: {
            HStack(spacing: 4) {
                Text("Разработано").foregroundColor(.secondary)
                Text("produmano.kg").fontWeight(.semibold)
                    .foregroundColor(hover ? .accentColor : .primary)
                    .underline(hover)
            }
            .font(.caption2)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Открыть produmano.kg")
        .padding(.bottom, 10)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text.uppercased()).font(.caption).fontWeight(.semibold).foregroundColor(.secondary)
    }
}

struct HomeView: View {
    @EnvironmentObject var store: HomeStore

    var estimatedHeight: CGFloat {
        let scen = store.scenarios.isEmpty ? 0 : CGFloat((store.scenarios.count + 1) / 2) * 38 + 24
        let devs = CGFloat(store.devices.count) * 58 + CGFloat(store.sections.count) * 28
        return min(560, max(160, scen + devs + 50))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !store.scenarios.isEmpty {
                    SectionTitle("Сценарии")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(store.scenarios) { s in
                            Button { Task { await store.run(s) } } label: {
                                HStack(spacing: 6) {
                                    if store.runningScenario == s.id {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "play.fill").font(.caption2)
                                    }
                                    Text(s.name).lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 7)
                                .frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.14)))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                ForEach(store.sections) { sec in
                    SectionTitle(sec.title).padding(.top, 4)
                    VStack(spacing: 4) {
                        ForEach(sec.devices) { d in DeviceRow(device: d) }
                    }
                }
                if store.devices.isEmpty && !store.isLoading && store.errorText == nil {
                    Text("Устройств пока нет").foregroundColor(.secondary)
                        .frame(maxWidth: .infinity).padding()
                }
                if let t = store.lastUpdate {
                    Text("Обновлено в \(t.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(10)
        }
        .frame(height: estimatedHeight)
    }
}

struct DeviceRow: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    @State private var expanded = false

    var subtitle: String? {
        if device.isOffline { return "не в сети" }
        let parts = device.properties.compactMap { $0.display }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: L.icon(device.type))
                        .font(.system(size: 15))
                        .foregroundColor(device.isOn ? .orange : .secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(device.name).lineLimit(1)
                        if let sub = subtitle {
                            Text(sub).font(.caption)
                                .foregroundColor(device.isOffline ? .red : .secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if !device.extraCapabilities.isEmpty {
                        withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
                    }
                }
                if !device.extraCapabilities.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
                    } label: {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                if let cap = device.onOff {
                    Toggle("", isOn: Binding(
                        get: { device.isOn },
                        set: { v in Task { await store.send(device, type: cap.type, state: ["instance": "on", "value": v]) } }
                    ))
                    .toggleStyle(.switch).labelsHidden().controlSize(.small)
                    .disabled(device.isOffline)
                }
            }
            if expanded {
                ForEach(device.extraCapabilities) { c in
                    CapabilityControl(device: device, cap: c)
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
    }
}

struct CapabilityControl: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    let cap: Capability

    var body: some View {
        switch cap.shortType {
        case "range":
            RangeControl(device: device, cap: cap)
        case "color_setting":
            ColorControl(device: device, cap: cap)
        case "mode":
            ModeControl(device: device, cap: cap)
        case "toggle":
            Toggle(L.inst(cap.instance), isOn: Binding(
                get: { asBool(cap.value) ?? false },
                set: { v in Task { await store.send(device, type: cap.type, state: ["instance": cap.instance ?? "", "value": v]) } }
            ))
            .toggleStyle(.switch).controlSize(.mini).font(.caption)
        default:
            EmptyView()
        }
    }
}

struct RangeControl: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    let cap: Capability
    @State private var value: Double = 0
    @State private var editing = false

    var bounds: (min: Double, max: Double, step: Double) {
        let r = cap.parameters["range"] as? [String: Any] ?? [:]
        let mn = asDouble(r["min"]) ?? 0
        let mx = asDouble(r["max"]) ?? 100
        let st = asDouble(r["precision"]) ?? 1
        return (mn, max(mx, mn + 1), st > 0 ? st : 1)
    }
    var randomAccess: Bool { asBool(cap.parameters["random_access"]) ?? true }
    var unit: String { L.unit(cap.parameters["unit"] as? String) }
    var current: Double { asDouble(cap.value) ?? bounds.min }

    func format(_ v: Double) -> String {
        bounds.step >= 1 ? String(Int(v.rounded())) : String(format: "%.1f", v)
    }
    func send(_ s: [String: Any]) {
        Task { await store.send(device, type: cap.type, state: s) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(L.inst(cap.instance)).font(.caption).foregroundColor(.secondary)
                Spacer()
                if randomAccess {
                    Text(format(value) + unit).font(.caption).monospacedDigit()
                } else {
                    Button { send(["instance": cap.instance ?? "", "value": -bounds.step, "relative": true]) } label: {
                        Image(systemName: "minus")
                    }
                    Button { send(["instance": cap.instance ?? "", "value": bounds.step, "relative": true]) } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            if randomAccess {
                Slider(value: $value, in: bounds.min...bounds.max, step: bounds.step, onEditingChanged: { e in
                    editing = e
                    if !e { send(["instance": cap.instance ?? "", "value": value]) }
                })
                .controlSize(.small)
            }
        }
        .onAppear { value = current }
        .onChange(of: current) { v in if !editing { value = v } }
    }
}

struct ColorControl: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    let cap: Capability
    @State private var kelvin: Double = 4000
    static let hues: [Double] = [0, 30, 55, 120, 180, 220, 275, 320]

    var tempRange: (min: Double, max: Double)? {
        guard let t = cap.parameters["temperature_k"] as? [String: Any] else { return nil }
        let mn = asDouble(t["min"]) ?? 2700
        let mx = asDouble(t["max"]) ?? 6500
        return (mn, max(mx, mn + 100))
    }
    var colorModel: String? { cap.parameters["color_model"] as? String }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let tr = tempRange {
                HStack {
                    Text("Тёплый ↔ холодный").font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(kelvin)) K").font(.caption).monospacedDigit()
                }
                Slider(value: $kelvin, in: tr.min...tr.max, step: 100, onEditingChanged: { e in
                    if !e {
                        Task { await store.send(device, type: cap.type, state: ["instance": "temperature_k", "value": Int(kelvin)]) }
                    }
                })
                .controlSize(.small)
            }
            if colorModel != nil {
                HStack(spacing: 8) {
                    Text("Цвет").font(.caption).foregroundColor(.secondary)
                    ForEach(Self.hues, id: \.self) { h in
                        Circle()
                            .fill(Color(hue: h / 360, saturation: 1, brightness: 1))
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Color.primary.opacity(0.2)))
                            .onTapGesture { setColor(h) }
                    }
                }
            }
        }
        .onAppear {
            if cap.instance == "temperature_k", let v = asDouble(cap.value) {
                kelvin = v
            } else if let tr = tempRange {
                kelvin = ((tr.min + tr.max) / 2 / 100).rounded() * 100
            }
        }
    }

    func setColor(_ h: Double) {
        let state: [String: Any]
        if colorModel == "rgb" {
            let c = NSColor(hue: h / 360, saturation: 1, brightness: 1, alpha: 1)
            let r = Int(c.redComponent * 255), g = Int(c.greenComponent * 255), b = Int(c.blueComponent * 255)
            state = ["instance": "rgb", "value": (r << 16) | (g << 8) | b]
        } else {
            state = ["instance": "hsv", "value": ["h": Int(h), "s": 100, "v": 100]]
        }
        Task { await store.send(device, type: cap.type, state: state) }
    }
}

struct ModeControl: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    let cap: Capability

    var modes: [String] {
        (cap.parameters["modes"] as? [[String: Any]] ?? []).compactMap { $0["value"] as? String }
    }

    var body: some View {
        HStack {
            Text(L.inst(cap.instance)).font(.caption).foregroundColor(.secondary)
            Spacer()
            Menu(L.mode((cap.value as? String) ?? "—")) {
                ForEach(modes, id: \.self) { m in
                    Button(L.mode(m)) {
                        Task { await store.send(device, type: cap.type, state: ["instance": cap.instance ?? "", "value": m]) }
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: HomeStore
    var close: () -> Void
    @AppStorage("clientId") private var clientId = ""
    @State private var tokenInput = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    func pasted() -> String {
        (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Подключение к Яндексу").font(.headline)

            Text("1. Создайте приложение в Яндекс OAuth. Платформа: «Для доступа к API или отладки». Доступы: «Умный дом» → iot:view и iot:control. Сохраните и скопируйте ClientID.")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            Button("Открыть oauth.yandex.ru") {
                NSWorkspace.shared.open(URL(string: "https://oauth.yandex.ru/client/new")!)
            }

            Text("2. Вставьте ClientID и нажмите «Получить токен»:")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField("ClientID", text: $clientId).textFieldStyle(.roundedBorder)
                Button("Вставить") { clientId = pasted() }
            }
            Button("Получить токен") {
                var c = URLComponents(string: "https://oauth.yandex.ru/authorize")!
                c.queryItems = [
                    URLQueryItem(name: "response_type", value: "token"),
                    URLQueryItem(name: "client_id", value: clientId.trimmingCharacters(in: .whitespacesAndNewlines)),
                ]
                if let u = c.url { NSWorkspace.shared.open(u) }
            }
            .disabled(clientId.trimmingCharacters(in: .whitespaces).isEmpty)

            Text("3. Скопируйте токен со страницы Яндекса и вставьте сюда:")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            HStack {
                SecureField("OAuth-токен", text: $tokenInput).textFieldStyle(.roundedBorder)
                Button("Вставить") { tokenInput = pasted() }
            }
            HStack {
                Button("Сохранить") {
                    store.setToken(tokenInput)
                    tokenInput = ""
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if store.token != nil {
                    Button("Отключить аккаунт") { store.logout() }
                }
                Spacer()
                if store.token != nil {
                    Button("Готово") { close() }
                }
            }
            if store.token != nil {
                Text("Аккаунт подключён. Токен хранится в Связке ключей этого Мака.")
                    .font(.caption).foregroundColor(.green)
            }

            Divider()
            Toggle("Запускать при входе в систему", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { v in
                    do {
                        if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        store.errorText = "Автозапуск: \(error.localizedDescription)"
                    }
                }
        }
        .padding(12)
    }
}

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
    func propertyValue(_ instance: String) -> Double? {
        properties.first { $0.instance == instance }.flatMap { asDouble($0.value) }
    }
    var temperature: Double? { propertyValue("temperature") }
    var humidity: Double? { propertyValue("humidity") }
    var brightness: Int? {
        capabilities.first { $0.shortType == "range" && $0.instance == "brightness" }
            .flatMap { asDouble($0.value) }.map { Int($0.rounded()) }
    }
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

    static let props: [String: String] = [
        "temperature": "Температура", "humidity": "Влажность", "co2_level": "CO₂",
        "battery_level": "Батарея", "power": "Мощность", "voltage": "Напряжение",
        "amperage": "Ток", "illumination": "Освещённость", "pm2.5_density": "PM2.5",
        "pm10_density": "PM10", "pm1_density": "PM1", "tvoc": "TVOC", "pressure": "Давление",
        "water_level": "Уровень воды", "food_level": "Корм", "meter": "Счётчик",
        "motion": "Движение", "open": "Открытие", "water_leak": "Протечка", "smoke": "Дым",
        "gas": "Газ", "vibration": "Вибрация", "button": "Кнопка",
    ]
    static func prop(_ i: String) -> String { props[i] ?? inst(i) }

    static func temp(_ t: Double) -> String {
        t == t.rounded() ? "\(Int(t))°" : String(format: "%.1f°", t)
    }
    static func tempColor(_ t: Double) -> Color {
        if t < 18 { return .blue }
        if t < 26 { return .green }
        return .orange
    }

    static func tint(_ t: String) -> Color {
        let s = t.replacingOccurrences(of: "devices.types.", with: "")
        if s.hasPrefix("light") { return .orange }
        if s.hasPrefix("socket") || s.hasPrefix("switch") { return .green }
        if s.hasPrefix("thermostat") { return .blue }
        if s.hasPrefix("media_device") || s.hasPrefix("smart_speaker") { return .purple }
        if s.hasPrefix("humidifier") || s.hasPrefix("purifier") { return .teal }
        if s.hasPrefix("openable") { return .indigo }
        if s.hasPrefix("cooking") { return .red }
        return .accentColor
    }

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
    static let shared = HomeStore()
    @Published var devices: [Device] = []
    @Published var rooms: [Room] = []
    @Published var scenarios: [Scenario] = []
    @Published var isLoading = false
    @Published var errorText: String?
    @Published var lastUpdate: Date?
    @Published var token: String? = Keychain.load()
    @Published var runningScenario: String?
    @Published var favorites: [String] = UserDefaults.standard.stringArray(forKey: "favorites") ?? [] {
        didSet { UserDefaults.standard.set(favorites, forKey: "favorites") }
    }
    @Published var hidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "hidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(hidden), forKey: "hidden") }
    }
    private var timer: Timer?

    func device(_ id: String) -> Device? { devices.first { $0.id == id } }
    var favoriteDevices: [Device] { favorites.compactMap { device($0) } }
    func visible(_ ds: [Device], includeHidden: Bool) -> [Device] {
        includeHidden ? ds : ds.filter { !hidden.contains($0.id) }
    }
    func toggleFavorite(_ id: String) {
        if let i = favorites.firstIndex(of: id) {
            favorites.remove(at: i)
        } else {
            favorites.append(id)
            hidden.remove(id)
        }
    }
    @Published var pinnedSensors: [String] = UserDefaults.standard.stringArray(forKey: "pinnedSensors") ?? [] {
        didSet { UserDefaults.standard.set(pinnedSensors, forKey: "pinnedSensors") }
    }
    @Published var menuBarSensor: String = UserDefaults.standard.string(forKey: "menuBarSensor") ?? "" {
        didSet { UserDefaults.standard.set(menuBarSensor, forKey: "menuBarSensor") }
    }
    var temperatureDevices: [Device] { devices.filter { $0.temperature != nil } }
    var pinnedSensorDevices: [Device] { pinnedSensors.compactMap { device($0) }.filter { $0.temperature != nil } }
    var menuBarText: String? {
        guard !menuBarSensor.isEmpty, let t = device(menuBarSensor)?.temperature else { return nil }
        return L.temp(t)
    }
    func togglePinned(_ id: String) {
        if let i = pinnedSensors.firstIndex(of: id) { pinnedSensors.remove(at: i) } else { pinnedSensors.append(id) }
    }
    func toggleMenuBar(_ id: String) {
        menuBarSensor = menuBarSensor == id ? "" : id
    }

    func toggleHidden(_ id: String) {
        if hidden.contains(id) {
            hidden.remove(id)
        } else {
            hidden.insert(id)
            favorites.removeAll { $0 == id }
        }
    }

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
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = HomeStore.shared

    var body: some Scene {
        MenuBarExtra {
            RootView().environmentObject(store)
        } label: {
            if let t = store.menuBarText {
                Text("\(Image(systemName: "house.fill")) \(t)")
            } else {
                Image(systemName: "house.fill")
            }
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Display modes (строка меню / панель / виджет)

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let mode = UserDefaults.standard.string(forKey: "displayMode") ?? "menubar"
        PanelController.shared.apply(mode: mode)
    }
}

struct DisplayMode: Identifiable {
    let id: String
    let title: String
    static let all: [DisplayMode] = [
        DisplayMode(id: "menubar", title: "В строке меню"),
        DisplayMode(id: "panel", title: "Панель справа, поверх окон"),
        DisplayMode(id: "desktop", title: "Виджет на рабочем столе"),
    ]
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

@MainActor
final class PanelController {
    static let shared = PanelController()
    private var panel: NSPanel?
    private let frameKey = "YandexHomePanelFrame"

    func apply(mode: String) {
        guard mode == "panel" || mode == "desktop" else {
            panel?.orderOut(nil)
            return
        }
        let p = panel ?? makePanel()
        panel = p
        if mode == "desktop" {
            // Под всеми окнами, как виджет на рабочем столе
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            p.hasShadow = false
        } else {
            // Поверх окон, на всех рабочих столах
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            p.hasShadow = true
        }
        p.orderFrontRegardless()
    }

    func resetPosition() {
        UserDefaults.standard.removeObject(forKey: "NSWindow Frame " + frameKey)
        if let p = panel { placeAtRight(p) }
    }

    private func makePanel() -> NSPanel {
        let content = RootView()
            .environmentObject(HomeStore.shared)
            .background(VisualEffectBackground().ignoresSafeArea())
            .ignoresSafeArea()
        let hc = NSHostingController(rootView: AnyView(content))
        hc.sizingOptions = [.preferredContentSize]

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 680),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false)
        p.contentViewController = hc
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.standardWindowButton(.closeButton)?.isHidden = true
        p.standardWindowButton(.miniaturizeButton)?.isHidden = true
        p.standardWindowButton(.zoomButton)?.isHidden = true
        p.isMovableByWindowBackground = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        if !p.setFrameUsingName(frameKey) { placeAtRight(p) }
        p.setFrameAutosaveName(frameKey)
        return p
    }

    private func placeAtRight(_ p: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame
        let size = p.frame.size
        p.setFrameOrigin(NSPoint(x: vf.maxX - size.width - 16, y: vf.maxY - size.height - 16))
    }
}

// MARK: - Views

struct RootView: View {
    @EnvironmentObject var store: HomeStore
    @State private var showSettings = false
    @State private var editMode = false
    @State private var detailId: String?
    @AppStorage("selectedTab") private var tab = "all"

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if store.token == nil || showSettings {
                SettingsView(close: { showSettings = false })
            } else if let id = detailId, let d = store.device(id) {
                DeviceDetailView(device: d, back: { withAnimation(.easeInOut(duration: 0.15)) { detailId = nil } })
            } else {
                DashboardView(tab: $tab, editMode: $editMode, openDetail: { id in
                    withAnimation(.easeInOut(duration: 0.15)) { detailId = id }
                })
            }
            Divider()
            AgencyBanner().padding(.top, 6)
            SupportLink()
            DeveloperCredit()
            if let e = store.errorText {
                Divider()
                Text(e).font(.caption).foregroundColor(.red)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 400)
        .onAppear { Task { await store.refresh() } }
    }

    var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 7).fill(Color.accentColor).frame(width: 26, height: 26)
                Image(systemName: "house.fill").font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Умный дом Yandex").font(.headline)
                if let t = store.lastUpdate {
                    Text("обновлено в \(t.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2).foregroundColor(.secondary)
                }
            }
            Spacer()
            if store.isLoading { ProgressView().controlSize(.small) }
            if store.token != nil && !showSettings && detailId == nil {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { editMode.toggle() }
                } label: {
                    if editMode {
                        Text("Готово").font(.system(size: 12, weight: .semibold))
                    } else {
                        Image(systemName: "pencil")
                    }
                }
                .buttonStyle(.borderless)
                .help(editMode ? "Закончить настройку" : "Избранное и скрытые устройства")
            }
            Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(.borderless).help("Обновить")
            Button { showSettings.toggle() } label: { Image(systemName: "gearshape") }
                .buttonStyle(.borderless).help("Настройки")
            Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                .buttonStyle(.borderless).help("Выйти из программы")
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    @EnvironmentObject var store: HomeStore
    @Binding var tab: String
    @Binding var editMode: Bool
    var openDetail: (String) -> Void

    var roomsWithDevices: [Room] {
        store.rooms.filter { r in store.devices.contains { $0.room == r.id } }
    }
    var currentTab: String {
        if tab == "fav" || tab == "all" { return tab }
        return roomsWithDevices.contains { $0.id == tab } ? tab : "all"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    RoomChip(title: "Избранное", symbol: "star.fill", selected: currentTab == "fav") { tab = "fav" }
                    RoomChip(title: "Все", symbol: "square.grid.2x2.fill", selected: currentTab == "all") { tab = "all" }
                    ForEach(roomsWithDevices) { r in
                        RoomChip(title: r.name, symbol: nil, selected: currentTab == r.id) { tab = r.id }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if editMode { editHint }
                    if !editMode && !store.pinnedSensorDevices.isEmpty {
                        ClimateStrip(openDetail: openDetail)
                    }
                    if (currentTab == "fav" || currentTab == "all") && !store.scenarios.isEmpty && !editMode {
                        scenariosStrip
                    }
                    content
                    hiddenFooter
                }
                .padding(.horizontal, 12).padding(.bottom, 12)
            }
        }
        .frame(height: 450)
    }

    @ViewBuilder var content: some View {
        switch currentTab {
        case "fav":
            let favs = store.favoriteDevices
            if favs.isEmpty {
                EmptyFavoritesView(editMode: $editMode)
            } else {
                TileGrid(devices: favs, editMode: editMode, openDetail: openDetail)
            }
        case "all":
            ForEach(store.sections) { sec in
                let ds = store.visible(sec.devices, includeHidden: editMode)
                if !ds.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionTitle(sec.title)
                        TileGrid(devices: ds, editMode: editMode, openDetail: openDetail)
                    }
                }
            }
            if store.devices.isEmpty && !store.isLoading {
                Text("Устройств пока нет").foregroundColor(.secondary)
                    .frame(maxWidth: .infinity).padding(.top, 40)
            }
        default:
            let ds = store.visible(store.devices.filter { $0.room == currentTab }, includeHidden: editMode)
            if ds.isEmpty {
                Text("В этой комнате все устройства скрыты").foregroundColor(.secondary)
                    .frame(maxWidth: .infinity).padding(.top, 40)
            } else {
                TileGrid(devices: ds, editMode: editMode, openDetail: openDetail)
            }
        }
    }

    var scenariosStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Сценарии")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.scenarios) { s in
                        Button { Task { await store.run(s) } } label: {
                            HStack(spacing: 6) {
                                if store.runningScenario == s.id {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "play.fill").font(.system(size: 9))
                                }
                                Text(s.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            }
                            .padding(.horizontal, 11).padding(.vertical, 7)
                            .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    var editHint: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "hand.tap.fill").foregroundColor(.accentColor)
            Text("Нажмите ★, чтобы добавить устройство в избранное, и 👁, чтобы скрыть лишнее. Скрытые показаны бледными, их можно вернуть. Значок 📌 у датчиков закрепляет температуру вверху.")
                .font(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.10)))
    }

    @ViewBuilder var hiddenFooter: some View {
        let scope: [Device] = currentTab == "all" ? store.devices
            : currentTab == "fav" ? [] : store.devices.filter { $0.room == currentTab }
        let n = scope.filter { store.hidden.contains($0.id) }.count
        if n > 0 && !editMode {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { editMode = true }
            } label: {
                Label("Скрыто устройств: \(n) · показать", systemImage: "eye.slash")
                    .font(.caption).foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
        }
    }
}

struct ClimateStrip: View {
    @EnvironmentObject var store: HomeStore
    let openDetail: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.pinnedSensorDevices) { d in
                    let t = d.temperature ?? 0
                    Button { openDetail(d.id) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Image(systemName: "thermometer.medium")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(L.tempColor(t))
                                Text(d.name).font(.caption2).foregroundColor(.secondary).lineLimit(1)
                            }
                            Text(L.temp(t))
                                .font(.system(size: 26, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                            if let h = d.humidity {
                                Label("\(Int(h.rounded()))%", systemImage: "drop.fill")
                                    .font(.caption2).foregroundColor(.secondary)
                            }
                        }
                        .padding(10)
                        .frame(minWidth: 112, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(L.tempColor(t).opacity(0.12)))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(L.tempColor(t).opacity(0.35), lineWidth: 1))
                        .contentShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Открепить") { store.togglePinned(d.id) }
                        Button(store.menuBarSensor == d.id ? "Убрать из строки меню" : "Показывать в строке меню") { store.toggleMenuBar(d.id) }
                    }
                }
            }
        }
    }
}

struct RoomChip: View {
    let title: String
    let symbol: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let s = symbol { Image(systemName: s).font(.system(size: 10, weight: .semibold)) }
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(selected ? .white : .primary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(selected ? Color.accentColor : Color.primary.opacity(0.07)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct EmptyFavoritesView: View {
    @Binding var editMode: Bool
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "star.circle").font(.system(size: 40)).foregroundColor(.yellow)
            Text("Здесь будут избранные устройства").font(.headline)
            Text("Нажмите ✎ вверху и отметьте звёздочкой то, чем пользуетесь чаще всего.")
                .font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
            if !editMode {
                Button("Выбрать избранное") {
                    withAnimation(.easeInOut(duration: 0.15)) { editMode = true }
                }
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 50)
    }
}

struct TileGrid: View {
    let devices: [Device]
    let editMode: Bool
    let openDetail: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(devices) { d in
                DeviceTile(device: d, editMode: editMode, openDetail: openDetail)
            }
        }
    }
}

struct DeviceTile: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    let editMode: Bool
    let openDetail: (String) -> Void
    @State private var hover = false

    var isFav: Bool { store.favorites.contains(device.id) }
    var isHidden: Bool { store.hidden.contains(device.id) }
    var isPinned: Bool { store.pinnedSensors.contains(device.id) }
    var tint: Color { L.tint(device.type) }
    var active: Bool { device.onOff != nil && device.isOn && !device.isOffline }

    var status: String {
        if device.isOffline { return "Не в сети" }
        var parts: [String] = []
        if device.onOff != nil { parts.append(device.isOn ? "Вкл" : "Выкл") }
        if device.isOn, let b = device.brightness { parts.append("\(b)%") }
        parts.append(contentsOf: device.properties.compactMap { $0.display }.prefix(2))
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 4) {
                ZStack {
                    Circle().fill(active ? tint : Color.primary.opacity(0.08)).frame(width: 34, height: 34)
                    Image(systemName: L.icon(device.type))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(active ? .white : .secondary)
                }
                Spacer(minLength: 0)
                if editMode {
                    Button { store.toggleFavorite(device.id) } label: {
                        Image(systemName: isFav ? "star.fill" : "star")
                            .foregroundColor(isFav ? .yellow : .secondary)
                    }
                    .buttonStyle(.borderless)
                    .help(isFav ? "Убрать из избранного" : "В избранное")
                    Button { store.toggleHidden(device.id) } label: {
                        Image(systemName: isHidden ? "eye.slash.fill" : "eye")
                            .foregroundColor(isHidden ? .red : .secondary)
                    }
                    .buttonStyle(.borderless)
                    .help(isHidden ? "Показать" : "Скрыть")
                    if device.temperature != nil {
                        Button { store.togglePinned(device.id) } label: {
                            Image(systemName: isPinned ? "pin.fill" : "pin")
                                .foregroundColor(isPinned ? .orange : .secondary)
                        }
                        .buttonStyle(.borderless)
                        .help(isPinned ? "Открепить температуру" : "Закрепить температуру вверху")
                    }
                } else {
                    if isFav {
                        Image(systemName: "star.fill").font(.system(size: 9)).foregroundColor(.yellow)
                    }
                    if !device.extraCapabilities.isEmpty || !device.properties.isEmpty {
                        Button { openDetail(device.id) } label: {
                            Image(systemName: "slider.horizontal.3").font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Подробнее")
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Text(status).font(.caption2)
                    .foregroundColor(device.isOffline ? .red : .secondary).lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(active ? tint.opacity(0.16) : Color.primary.opacity(hover ? 0.09 : 0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(active ? tint.opacity(0.45) : Color.primary.opacity(0.07), lineWidth: 1)
        )
        .opacity(isHidden ? 0.4 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onHover { hover = $0 }
        .onTapGesture { tap() }
        .contextMenu {
            Button(isFav ? "Убрать из избранного" : "Добавить в избранное") { store.toggleFavorite(device.id) }
            Button(isHidden ? "Показать" : "Скрыть") { store.toggleHidden(device.id) }
            if device.temperature != nil {
                Button(isPinned ? "Открепить температуру" : "Закрепить температуру вверху") { store.togglePinned(device.id) }
                Button(store.menuBarSensor == device.id ? "Убрать из строки меню" : "Показывать в строке меню") { store.toggleMenuBar(device.id) }
            }
            Button("Подробнее") { openDetail(device.id) }
        }
        .animation(.easeInOut(duration: 0.15), value: active)
    }

    func tap() {
        if editMode { store.toggleFavorite(device.id); return }
        if device.isOffline { return }
        if let cap = device.onOff {
            Task { await store.send(device, type: cap.type, state: ["instance": "on", "value": !device.isOn]) }
        } else {
            openDetail(device.id)
        }
    }
}

// MARK: - Device detail

struct DeviceDetailView: View {
    @EnvironmentObject var store: HomeStore
    let device: Device
    let back: () -> Void

    var isFav: Bool { store.favorites.contains(device.id) }
    var isHidden: Bool { store.hidden.contains(device.id) }
    var tint: Color { L.tint(device.type) }
    var active: Bool { device.onOff != nil && device.isOn && !device.isOffline }
    var roomName: String? { store.rooms.first { $0.id == device.room }?.name }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button(action: back) {
                        Label("Назад", systemImage: "chevron.left").font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                    Button { store.toggleFavorite(device.id) } label: {
                        Image(systemName: isFav ? "star.fill" : "star").foregroundColor(isFav ? .yellow : .secondary)
                    }
                    .buttonStyle(.borderless).help(isFav ? "Убрать из избранного" : "В избранное")
                    Button { store.toggleHidden(device.id) } label: {
                        Image(systemName: isHidden ? "eye.slash.fill" : "eye").foregroundColor(isHidden ? .red : .secondary)
                    }
                    .buttonStyle(.borderless).help(isHidden ? "Показать" : "Скрыть")
                }

                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(active ? tint : Color.primary.opacity(0.08)).frame(width: 52, height: 52)
                        Image(systemName: L.icon(device.type))
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(active ? .white : .secondary)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name).font(.title3).fontWeight(.semibold).lineLimit(2)
                        if let r = roomName { Text(r).font(.caption).foregroundColor(.secondary) }
                        if device.isOffline { Text("Не в сети").font(.caption).foregroundColor(.red) }
                    }
                    Spacer()
                    if let cap = device.onOff {
                        Toggle("", isOn: Binding(
                            get: { device.isOn },
                            set: { v in Task { await store.send(device, type: cap.type, state: ["instance": "on", "value": v]) } }
                        ))
                        .toggleStyle(.switch).labelsHidden()
                        .disabled(device.isOffline)
                    }
                }

                if !device.properties.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(device.properties) { p in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L.prop(p.instance)).font(.caption2).foregroundColor(.secondary)
                                Text(p.display ?? "—").font(.system(size: 16, weight: .semibold)).monospacedDigit()
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                        }
                    }
                }

                if device.temperature != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Закрепить температуру вверху дашборда", isOn: Binding(
                            get: { store.pinnedSensors.contains(device.id) },
                            set: { _ in store.togglePinned(device.id) }))
                        Toggle("Показывать температуру в строке меню", isOn: Binding(
                            get: { store.menuBarSensor == device.id },
                            set: { _ in store.toggleMenuBar(device.id) }))
                    }
                    .toggleStyle(.switch).controlSize(.small).font(.caption)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                }

                ForEach(device.extraCapabilities) { c in
                    CapabilityControl(device: device, cap: c)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                }
            }
            .padding(12)
        }
        .frame(height: 494)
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

struct SupportLink: View {
    static let url = URL(string: "https://t.me/dobroeagency")!
    @State private var hover = false

    var body: some View {
        Button { NSWorkspace.shared.open(Self.url) } label: {
            HStack(spacing: 6) {
                Image(systemName: "paperplane.fill").font(.system(size: 10))
                Text("Поддержка или хотите сказать спасибо?").foregroundColor(.secondary)
                Text("Telegram").fontWeight(.semibold)
                    .underline(hover)
            }
            .font(.caption2)
            .foregroundColor(hover ? .accentColor : .primary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Написать в t.me/dobroeagency")
        .padding(.bottom, 4)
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
    @AppStorage("displayMode") private var displayMode = "menubar"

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
            Text("Где показывать").font(.headline)
            Picker("", selection: $displayMode) {
                ForEach(DisplayMode.all) { m in
                    Text(m.title).tag(m.id)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .onChange(of: displayMode) { m in PanelController.shared.apply(mode: m) }
            if displayMode != "menubar" {
                HStack {
                    Text("Панель можно перетаскивать за любое пустое место.")
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Button("К правому краю") { PanelController.shared.resetPosition() }
                        .controlSize(.small)
                }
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

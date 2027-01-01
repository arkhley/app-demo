import SwiftUI

struct Cobro: Identifiable, Equatable {
    let id: String
    let fecha: String
    let plataforma: String
    let nombre: String
    let euros: Double
    let detalle: String
    let tokens: Int
    let estimado: Bool
    let llegado: Bool
    
    let total: Double

    let faltaUSD: Double

    init(_ j: [String: Any]) {
        id = j["id"] as? String ?? UUID().uuidString
        fecha = j["fecha"] as? String ?? ""
        plataforma = j["plataforma"] as? String ?? ""
        nombre = j["nombre"] as? String ?? ""
        euros = j["euros"] as? Double ?? Double(j["euros"] as? Int ?? 0)
        detalle = j["detalle"] as? String ?? ""
        tokens = j["tokens"] as? Int ?? 0
        estimado = j["estimado"] as? Bool ?? false
        llegado = j["llegado"] as? Bool ?? true
        total = (j["total"] as? Double) ?? euros
        faltaUSD = (j["falta_usd"] as? NSNumber)?.doubleValue ?? 0
    }

    var sinFecha: String {
        faltaUSD > 0.004 ? "cuando junte el mínimo · faltan \(Formato.dolares(faltaUSD))"
                         : "cuando junte el mínimo"
    }

    var color: Color { Diseno.colorDePlataforma(plataforma) }
}

enum Fechas {
    private static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    static func fecha(_ iso: String) -> Date? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static func iso(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func dias(de a: String, a b: String) -> Int {
        guard let x = fecha(a), let y = fecha(b) else { return 0 }
        return cal.dateComponents([.day], from: x, to: y).day ?? 0
    }

    static func mas(_ iso: String, _ dias: Int) -> String {
        guard let f = fecha(iso), let g = cal.date(byAdding: .day, value: dias, to: f) else {
            return iso
        }
        let c = cal.dateComponents([.year, .month, .day], from: g)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func diaDeLaSemana(_ iso: String) -> String {
        guard let f = fecha(iso) else { return "" }
        let n = cal.component(.weekday, from: f)          
        return ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"][n - 1]
    }

    static func larga(_ iso: String) -> String { "\(diaDeLaSemana(iso)) \(Formato.diaCorto(iso))" }

    static func corta(_ iso: String) -> String {
        let d = Formato.diaCorto(iso).split(separator: " ")
        guard d.count == 3 else { return iso }
        return "\(d[0]) \(d[2].prefix(3))"
    }

    static func cuando(_ iso: String, hoy: String) -> String {
        let n = dias(de: hoy, a: iso)
        switch n {
        case 0: return "hoy"
        case 1: return "mañana"
        case -1: return "ayer"
        case let x where x > 1: return "en \(x) días"
        default: return "hace \(-n) días"
        }
    }
}

struct PantallaCobros: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.scenePhase) private var fase
    @Environment(Navegador.self) private var navegador

    @State private var hoy = ""
    @State private var llegados: [Cobro] = []
    @State private var proximos: [Cobro] = []
    @State private var filas = DatosDeDinero()
    @State private var estado: Carga<Bool> = .cargando
    
    @State private var rastreando = false

    var body: some View {
        contenido
            .navigationTitle("Dinero")
            .toolbar { AvatarEnLaBarra() }
            .navigationDestination(for: DestinoDinero.self) { VistaDeDinero(destino: $0) }
            .task(id: "\(fase)-\(navegador.caminoDinero.count)") {
                
                guard fase == .active, navegador.caminoDinero.isEmpty else { return }
                await cargar()
            }
    }

    @ViewBuilder
    private var contenido: some View {
        ScrollView {
            marcador
        }
        .refreshable { await cargar() }
        .scrollDisabled(rastreando)
        .scrollEdgeEffectStyle(.soft, for: .top)
        #if MAQUETA
        .defaultScrollAnchor(Maqueta.anclaSala)
        #endif
        .background { campo }
    }

    @ViewBuilder
    private var marcador: some View {
        switch estado {
        case .cargando:
            Vacio(icono: "eurosign.circle", titulo: "Cargando…")
                .redacted(reason: .placeholder)
                .frame(maxWidth: .infinity)
                .padding(.top, Diseno.hueco5)
        case .error(let qué):
            Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: qué)
                .frame(maxWidth: .infinity)
                .padding(.top, Diseno.hueco5)
        default:
            CobrosMarcador(hoy: hoy, llegados: llegados, proximos: proximos, filas: filas,
                           rastreando: $rastreando)
        }
    }

    private var campo: some View {
        CampoJoya(joya: .cobros)
    }

    private func cargarFilas() async {
        let t = sesion.testigo
        async let historial = API.pedir("api/historial/todo", testigo: t)

        async let hucha = API.pedir("api/hucha/cobros?falta_mas=1", testigo: t)
        async let impuestos = API.pedir("api/impuestos", testigo: t)
        async let gastos = API.pedir("api/gastos", testigo: t)
        async let monedero = API.pedir("api/monedero", testigo: t)
        func n(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
        var f = filas
        if let j = try? await historial, let m = PantallaHistorial.leerMeses(j["meses"]).first {
            f.mes = m.clave
            f.ganado = m.euros
        }
        if let j = try? await hucha {
            f.faltaApartar = (j["hay_objetivo"] as? Bool ?? false)
                ? n((j["pendiente"] as? [String: Any])?["total"]) ?? 0 : nil
        }
        if let j = try? await impuestos, let c = j["calculo"] as? [String: Any] {
            f.impuestos = n(c["total"])
            f.plazo = c["plazo"] as? String ?? ""
        }
        if let j = try? await gastos { f.gastosFijos = n((j["este_mes"] as? [String: Any])?["total"]) }
        if let j = try? await monedero {
            f.monederoHasta = ((j["movimientos"] as? [[String: Any]]) ?? []).compactMap { $0["fecha"] as? String }.max()
        }
        withAnimation(Diseno.suave) { filas = f }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/cobros", testigo: sesion.testigo)
            hoy = j["hoy"] as? String ?? ""
            llegados = ((j["llegados"] as? [[String: Any]]) ?? []).map(Cobro.init)
            proximos = ((j["proximos"] as? [[String: Any]]) ?? []).map(Cobro.init)

            proximos += ((j["juntando"] as? [[String: Any]]) ?? []).map(Cobro.init)
            
            estado = .listo(true)
            await cargarFilas()
        } catch {
            if (error as NSError).code == NSURLErrorCancelled || error is CancellationError { return }
            estado.fallar(error)
        }
    }
}

struct VistaDeDinero: View {
    let destino: DestinoDinero

    var body: some View {
        switch destino {
        case .meses(let mes): PantallaMeses(mes: mes)
        case .reserva: PantallaHuchaNueva()
        case .impuestos: PantallaImpuestos()
        case .gastosFijos: PantallaGastosFijos()
        case .monedero: PantallaMonedero()
        }
    }
}

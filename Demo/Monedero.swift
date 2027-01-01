import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct MovimientoMonedero: Identifiable, Equatable {
    let clave: String
    let ident: String
    let tipo: String
    let fecha: String
    let usd: Double
    let eur: Double
    let quien: String
    var id: String { clave }

    init(_ j: [String: Any]) {
        clave = j["clave"] as? String ?? ""
        ident = j["id"] as? String ?? ""
        tipo = j["tipo"] as? String ?? "otro"
        fecha = j["fecha"] as? String ?? ""
        usd = (j["usd"] as? NSNumber)?.doubleValue ?? 0
        eur = (j["eur"] as? NSNumber)?.doubleValue ?? 0
        quien = j["quien"] as? String ?? ""
    }

    var cuerpo: [String: any Sendable] {
        ["id": ident, "tipo": tipo, "fecha": fecha, "usd": usd, "eur": eur, "quien": quien]
    }

    var nombre: String {
        switch tipo {
        case "cobro": "Plataforma 1"
        case "entrada": quien.isEmpty ? "Dinero recibido" : quien
        case "banco": "Al banco"
        case "comision": "Comisión"
        default: quien.isEmpty ? "Otro movimiento" : quien
        }
    }

    var simbolo: String {
        switch tipo {
        case "cobro", "entrada": "arrow.down.left"
        case "banco": "building.columns.fill"
        case "comision": "percent"
        default: "arrow.left.arrow.right"
        }
    }
}

struct CambioMonedero: Identifiable, Equatable {
    let id: String
    let titulo: String
    let detalle: String

    init(_ j: [String: Any]) {
        func n(_ k: String) -> Double { (j[k] as? NSNumber)?.doubleValue ?? 0 }
        func t(_ k: String) -> String { j[k] as? String ?? "" }
        id = t("clave")
        let dia = Formato.diaCorto(t("fecha"))
        if t("que") == "llegada" {
            titulo = "\(Formato.dolares(n("usd"))) de Plataforma 1, el \(dia)"
            let antes = t("antes").isEmpty ? "" : "La app tenía el \(Formato.diaCorto(t("antes")))"
            detalle = [t("etiqueta"), antes].filter { !$0.isEmpty }.joined(separator: " · ")
        } else {
            titulo = "Cambio de Monedero: \(Self.cambio(n("cambio")))"
            detalle = "\(Formato.euros(n("eur"))) por \(Formato.dolares(n("usd"))), el \(dia)"
                + (n("antes") > 0 ? " · La app tenía \(Self.cambio(n("antes")))" : "")
        }
    }

    static func cambio(_ v: Double) -> String {
        v.formatted(.number.precision(.fractionLength(4)).locale(Locale(identifier: "es_ES"))) + " € por dólar"
    }
}

struct FilaMovimientoMonedero: View {
    let m: MovimientoMonedero

    var body: some View {
        HStack(spacing: Diseno.hueco2) {
            Image(systemName: m.simbolo)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(m.usd > 0 ? AnyShapeStyle(Diseno.verde) : AnyShapeStyle(.apoyo))
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(m.nombre).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(Formato.diaCorto(m.fecha)).font(.footnote).foregroundStyle(.apoyo)
            }
            Spacer(minLength: Diseno.hueco1)
            VStack(alignment: .trailing, spacing: 1) {
                Text(m.usd == 0 ? Formato.euros(-m.eur) : Formato.dolares(m.usd))
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                if m.eur > 0, m.usd != 0 {
                    Text(Formato.euros(m.eur)).font(.caption).foregroundStyle(.apoyo)
                }
            }
            .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

struct PantallaMonedero: View {
    @Environment(Sesion.self) private var sesion

    @State private var movimientos: [MovimientoMonedero] = []
    @State private var estado: Carga<Bool> = .cargando
    @State private var leyendo = false
    @State private var borrando: MovimientoMonedero?
    @State private var aviso: String?

    var body: some View {
        List {
            if let aviso {
                Text(aviso).font(.footnote).foregroundStyle(Diseno.rojo)
            }
            switch estado {
            case .cargando:
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            case .error(let que):
                Vacio(icono: "wifi.exclamationmark", titulo: "No se ha podido cargar", detalle: que)
                    .listRowBackground(Color.clear)
            case .vacio:
                Vacio(icono: "text.viewfinder", titulo: "Ningún movimiento todavía",
                      detalle: "Sube una captura del historial de Monedero o su extracto en PDF.")
                    .listRowBackground(Color.clear)
            default:
                ForEach(meses, id: \.mes) { grupo in
                    Section(CobrosHucha.nombreDelMes(grupo.mes, conAño: true).capitalizandoPrimera) {
                        ForEach(grupo.lista) { m in
                            FilaMovimientoMonedero(m: m)
                                .swipeActions {
                                    Button("Borrar", role: .destructive) { borrando = m }
                                }
                        }
                    }
                }
            }
        }
        .navigationTitle("Monedero")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Leer el extracto") { leyendo = true }
            }
        }
        .task { await cargar() }
        .refreshable { await cargar() }
        .sheet(isPresented: $leyendo) {
            HojaCapturaMonedero { await cargar() }
        }
        .confirmationDialog("¿Borrar este movimiento?",
                            isPresented: Binding(get: { borrando != nil }, set: { if !$0 { borrando = nil } }),
                            titleVisibility: .visible, presenting: borrando) { m in
            Button("Borrar", role: .destructive) { Task { await borrar(m) } }
        } message: { _ in
            Text("Se quita de esta lista. El día del cobro y el cambio que se apuntaron con él no cambian.")
        }
    }

    private var meses: [(mes: String, lista: [MovimientoMonedero])] {
        Dictionary(grouping: movimientos) { String($0.fecha.prefix(7)) }
            .map { (mes: $0.key, lista: $0.value) }
            .sorted { $0.mes > $1.mes }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/monedero", testigo: sesion.testigo)
            movimientos = (j["movimientos"] as? [[String: Any]] ?? []).map(MovimientoMonedero.init)
            estado = movimientos.isEmpty ? .vacio : .listo(true)
        } catch {
            if movimientos.isEmpty { estado = .error(error.localizedDescription) }
        }
    }

    private func borrar(_ m: MovimientoMonedero) async {
        aviso = nil
        do {
            _ = try await API.pedir("api/monedero/borrar", metodo: "POST", cuerpo: ["clave": m.clave],
                                    testigo: sesion.testigo)
            await cargar()
        } catch {
            aviso = error.localizedDescription
        }
    }
}

struct HojaCapturaMonedero: View {
    let alGuardar: () async -> Void

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @Environment(\.openURL) private var abrir
    @Environment(\.scenePhase) private var fase

    private static let appDeMonedero = URL(string: "pax://deeplink.monedero.com/params")!
    private static let webDeMonedero = URL(string: "https://example.com")!

    private enum Paso: Equatable { case elegir, leyendo, revisar }

    @State private var paso = Paso.elegir
    @State private var foto: PhotosPickerItem?
    @State private var eligiendoArchivo = false

    @State private var esperando = false
    @State private var salio = false
    @State private var lectura: Task<Void, Never>?
    @State private var aviso: String?
    @State private var trabajando = false
    @State private var movimientos: [MovimientoMonedero] = []
    @State private var cambios: [CambioMonedero] = []
    @State private var avisos: [String] = []
    
    @State private var sin: Set<String> = []

    var body: some View {
        NavigationStack {
            Form {
                if let aviso {
                    Text(aviso).font(.footnote).foregroundStyle(Diseno.rojo)
                }
                switch paso {
                case .elegir: seccionElegir
                case .leyendo:
                    HStack(spacing: Diseno.hueco2) {
                        ProgressView()
                        Text("Leyendo los movimientos…").foregroundStyle(.apoyo)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Diseno.hueco2)
                case .revisar: seccionesRevisar
                }
            }
            .navigationTitle("Leer de Monedero")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }
                }
                if paso == .revisar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { Task { await apuntar() } } label: { MarcaConfirmar(trabajando: trabajando) }
                            .disabled(trabajando || movimientos.isEmpty)
                            .accessibilityLabel("Apuntar")
                    }
                }
            }
            .onChange(of: foto) { _, nueva in
                guard let nueva else { return }
                foto = nil          
                leer { try await nueva.loadTransferable(type: Data.self) }
            }
            .fileImporter(isPresented: $eligiendoArchivo, allowedContentTypes: [.pdf, .image]) { r in
                switch r {
                case .success(let url): leer { HojaDeclararGasto.contenido(de: url) }
                case .failure(let e): aviso = e.localizedDescription
                }
            }
            .onChange(of: fase) { _, nueva in
                if nueva == .background, esperando { salio = true }
                if nueva == .active, esperando, salio {
                    esperando = false
                    salio = false
                    eligiendoArchivo = true
                }
            }
            .onDisappear { lectura?.cancel() }
            #if MAQUETA
            .onAppear {
                if Maqueta.pantalla == "monederocaptura" { poner(Self.deMentira) }
            }
            #endif
        }
        .interactiveDismissDisabled(paso == .leyendo || paso == .revisar)
    }

    private func irAMonedero() {
        esperando = true
        salio = false
        abrir(Self.appDeMonedero) { abierta in
            guard !abierta else { return }
            Task { @MainActor in abrir(Self.webDeMonedero) }
        }
    }

    @ViewBuilder
    private var seccionElegir: some View {
        Section {
            Button(action: irAMonedero) {
                Label("Descargarlo de Monedero", systemImage: "arrow.up.right.square")
            }
        } footer: {
            Text("En Monedero: Actividad › Historial de transacciones. Descarga el extracto, guárdalo en Archivos "
                 + "y vuelve: aquí se abre la ventana para elegirlo.")
        }
        Section {
            PhotosPicker(selection: $foto, matching: .images) {
                Label("Captura", systemImage: "photo")
            }
            Button { eligiendoArchivo = true } label: {
                Label("Extracto en PDF", systemImage: "doc")
            }
        } header: {
            Text("Ya lo tengo")
        } footer: {
            Text("Del historial de Monedero, con la transferencia al banco a la vista: de ahí sale el cambio. "
                 + "Se envía al lector para leerlo y no se guarda.")
        }
    }

    @ViewBuilder
    private var seccionesRevisar: some View {
        if cambios.isEmpty {
            Label("Con esto no cambia nada en tus cobros.", systemImage: "checkmark.circle.fill")
                .font(.subheadline)
        } else {
            Section("Se va a apuntar") {
                ForEach(cambios) { c in
                    Toggle(isOn: Binding(get: { !sin.contains(c.id) },
                                         set: { if $0 { sin.remove(c.id) } else { sin.insert(c.id) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.titulo).font(.subheadline.weight(.semibold))
                            if !c.detalle.isEmpty {
                                Text(c.detalle).font(.footnote).foregroundStyle(.apoyo)
                            }
                        }
                    }
                }
            }
        }
        if !avisos.isEmpty {
            Section {
                ForEach(avisos, id: \.self) { texto in
                    Label {
                        Text(texto)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Diseno.naranja)
                    }
                }
            }
            .font(.subheadline)
        }
        if !movimientos.isEmpty {
            Section("Lo que se ha leído") {
                ForEach(movimientos) { FilaMovimientoMonedero(m: $0) }
            }
        }
        Section {
            Button("Leer otra cosa") { aviso = nil; paso = .elegir }
        }
    }

    private func poner(_ j: [String: Any]) {
        movimientos = (j["movimientos"] as? [[String: Any]] ?? []).map(MovimientoMonedero.init)
        cambios = (j["cambios"] as? [[String: Any]] ?? []).map(CambioMonedero.init)
        avisos = j["avisos"] as? [String] ?? []
        sin = []
        paso = .revisar
    }

    private func leer(_ traer: @escaping () async throws -> Data?) {
        lectura?.cancel()
        aviso = nil
        paso = .leyendo
        lectura = Task {
            do {
                guard let crudo = try await traer(),
                      let lista = HojaDeclararGasto.preparar(crudo) else {
                    throw API.Fallo.dijo("No se ha podido abrir.")
                }
                let j = try await API.leerMonedero(lista, testigo: sesion.testigo)
                guard !Task.isCancelled else { return }
                poner(j["lectura"] as? [String: Any] ?? [:])
            } catch is CancellationError {
                
            } catch {
                aviso = error.localizedDescription
                paso = .elegir
            }
        }
    }

    private func apuntar() async {
        trabajando = true
        aviso = nil
        defer { trabajando = false }
        do {
            _ = try await API.pedir("api/monedero/apuntar", metodo: "POST",
                                    cuerpo: ["movimientos": movimientos.map(\.cuerpo), "sin": Array(sin)],
                                    testigo: sesion.testigo)
            await alGuardar()
            cerrar()
        } catch {
            aviso = error.localizedDescription
        }
    }
}

#if MAQUETA
extension HojaCapturaMonedero {
    
    static var deMentira: [String: Any] {
        ["cambios": [
            ["clave": "2:cobro", "que": "llegada", "usd": 412.5, "fecha": "2026-12-16", "antes": "2026-12-17",
             "etiqueta": "1.ª quincena de diciembre"],
            ["clave": "3:banco", "que": "cambio", "usd": 409.75, "eur": 372.87, "cambio": 0.91,
             "fecha": "2026-12-17", "antes": 0.0]],
         "avisos": ["Monedero te cobró 3,00 $ de comisión el 17 dic, y la app no cuenta esa cifra: mírala en Ajustes."],
         "movimientos": [
            ["clave": "3:comision", "id": "3", "tipo": "comision", "fecha": "2026-12-17", "usd": -3.0],
            ["clave": "3:banco", "id": "3", "tipo": "banco", "fecha": "2026-12-17", "usd": -409.75, "eur": 372.87],
            ["clave": "2:comision", "id": "2", "tipo": "comision", "fecha": "2026-12-16", "usd": -0.25],
            ["clave": "2:cobro", "id": "2", "tipo": "cobro", "fecha": "2026-12-16", "usd": 412.5]]]
    }
}
#endif

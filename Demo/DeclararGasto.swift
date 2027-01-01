import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct HojaDeclararGasto: View {
    
    var subir: [String] = []
    let alGuardar: () async -> Void

    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var abrir

    private enum Paso: Equatable { case mirando, clave, elegir, leyendo, revisar }

    @State private var paso = Paso.mirando
    @State private var aviso: String?
    @State private var trabajando = false
    @State private var clave = ""
    @State private var hayClave = false
    @State private var foto: PhotosPickerItem?
    @State private var eligiendoArchivo = false
    @State private var lectura: Task<Void, Never>?
    @State private var gasto = GastoLeido([:])
    
    @State private var repetido = false
    @State private var enAsesoria = EnAsesoria.sinMirar
    @State private var haIdoAAsesoria = false
    
    @State private var turno = 0
    
    @State private var documento: Data?
    
    @State private var acceso: AccesoAsesoria?
    @State private var enSuWeb = false
    
    @State private var casillas: [CasillaAsesoria] = []
    @State private var copiadas: Set<String> = []
    
    @State private var idGasto = ""

    private enum EnAsesoria: Equatable {
        case sinMirar, mirando, noEsta(String), distinto([String]), bien(String)
        var bien: Bool { if case .bien = self { true } else { false } }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let aviso {
                    Text(aviso).font(.footnote).foregroundStyle(Diseno.rojo)
                }
                switch paso {
                case .mirando:
                    ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
                case .clave: seccionClave
                case .elegir: seccionElegir
                case .leyendo: seccionLeyendo
                case .revisar: seccionesRevisar
                }
            }
            .navigationTitle(subir.isEmpty ? "Declarar un gasto" : "Copiar en la gestoría")
            .navigationBarTitleDisplayMode(.inline)
            .salidaDelTeclado()
            .toolbar { barra }
            .task {
                if paso == .mirando { if subir.isEmpty { await mirarClave() } else { await traer() } }
                acceso = await AccesoAsesoria.pedir(testigo: sesion.testigo)
            }
            .fullScreenCover(isPresented: $enSuWeb, onDismiss: { Task { await comprobar() } }) {
                if let acceso {
                    PantallaAsesoria(acceso: acceso, trabajo: .gasto(gasto.paraSuWeb,
                                                                    documento.map(ArchivoDeGasto.init)))
                }
            }
            .onChange(of: foto) { _, nueva in
                guard let nueva else { return }
                foto = nil          
                leer { try await nueva.loadTransferable(type: Data.self) }
            }
            .fileImporter(isPresented: $eligiendoArchivo,
                          allowedContentTypes: [.pdf, .image]) { r in
                switch r {
                case .success(let url): leer { Self.contenido(de: url) }
                case .failure(let e): aviso = e.localizedDescription
                }
            }
            .onDisappear { lectura?.cancel() }
            .onChange(of: fase) { _, ahora in
                guard ahora == .active, haIdoAAsesoria else { return }
                
                if casillas.isEmpty || copiadas.count >= casillas.count(where: \.copiar) {
                    Task { await comprobar() }
                }
            }
            #if MAQUETA
            .defaultScrollAnchor(Maqueta.anclaSala)
            .onAppear {
                switch Maqueta.subImpuestos {
                case "declararClave": paso = .clave
                case "declararElegir": paso = .elegir
                case "declararCopiar":
                    gasto = GastoLeido(Self.deMentira); paso = .revisar
                    casillas = CasillaAsesoria.lista(Self.deMentira["casillas"])
                    copiadas = ["Proveedor", "NIF del proveedor"]
                    idGasto = "x"
                case "declararBien":
                    gasto = GastoLeido(Self.deMentira); paso = .revisar
                    enAsesoria = .bien("Está en la gestoría y en la app, y coincide.")
                case "declararMal":
                    gasto = GastoLeido(Self.deMentira); paso = .revisar
                    enAsesoria = .distinto(["Pagado: en la gestoría 65,00 €, aquí 55,00 €."])
                default: gasto = GastoLeido(Self.deMentira); paso = .revisar
                }
            }
            #endif
        }
        
        .interactiveDismissDisabled(paso == .leyendo || paso == .revisar)
    }

    @ToolbarContentBuilder
    private var barra: some ToolbarContent {
        if !(paso == .revisar && enAsesoria.bien) {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancelar") { cerrar() }
            }
        }
        if paso == .clave {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await guardarClave() } } label: {
                    MarcaConfirmar(trabajando: trabajando)
                }
                .disabled(trabajando || clave.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        if paso == .revisar, enAsesoria.bien {
            ToolbarItem(placement: .confirmationAction) {
                if turno + 1 < subir.count {
                    Button("Siguiente") { turno += 1; Task { await traer() } }
                } else {
                    Button { cerrar() } label: { MarcaConfirmar(trabajando: false) }
                }
            }
        }
    }

    @ViewBuilder
    private var seccionClave: some View {
        Section {
            SecureField("Clave del lector", text: $clave)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Link(destination: URL(string: "https://example.com")!) {
                Label("Crear la clave", systemImage: "safari")
            }
        } footer: {
            Text("Leer cada gasto cuesta unos céntimos del saldo de tu cuenta del lector.")
        }
        if hayClave {
            Button("Seguir con la que hay") { aviso = nil; paso = .elegir }
        }
    }

    @ViewBuilder
    private var seccionElegir: some View {
        Section {
            PhotosPicker(selection: $foto, matching: .images) {
                Label("Foto o captura", systemImage: "photo")
            }
            Button { eligiendoArchivo = true } label: {
                Label("PDF o archivo", systemImage: "doc")
            }
        } footer: {
            Text("El documento se envía al lector para leerlo y se guarda con el gasto.")
        }
        Section {
            Button("Cambiar la clave del lector") { aviso = nil; clave = ""; paso = .clave }
        }
    }

    private var seccionLeyendo: some View {
        HStack(spacing: Diseno.hueco2) {
            ProgressView()
            Text("Leyendo el documento…").foregroundStyle(.apoyo)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Diseno.hueco2)
    }

    @ViewBuilder
    private var seccionesRevisar: some View {
        seccionVista
        if !gasto.mensaje.isEmpty || !gasto.dudas.isEmpty {
            Section {
                if !gasto.mensaje.isEmpty {
                    Label(gasto.mensaje, systemImage: gasto.accion == .yaEsta
                          ? "checkmark.circle.fill" : "repeat")
                        .foregroundStyle(gasto.accion == .yaEsta ? Diseno.verde : .primary)
                }
                ForEach(gasto.dudas, id: \.self) { duda in
                    Label {
                        Text(duda)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Diseno.naranja)
                    }
                }
            }
            .font(.subheadline)
        }

        if casillas.isEmpty {
            seccionesDatos
        } else {
            CasillasParaCopiar(casillas: casillas, copiadas: $copiadas)
            if !idGasto.isEmpty {
                FacturaParaAdjuntar(documento: documento, nombre: gasto.proveedor) { await ponerFactura($0) }
            }
        }
        seccionesAcabar
    }

    @ViewBuilder
    private var seccionesDatos: some View {
        Section {
            FilaDato(nombre: "Proveedor", texto: $gasto.proveedor)
            FilaDato(nombre: "NIF", texto: $gasto.nif, mayusculas: true)
            FilaDato(nombre: "Número", texto: $gasto.numero, mayusculas: true)
            HStack {
                DatePicker("Fecha", selection: $gasto.fecha, displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "es_ES"))
                CopiarDato(nombre: "Fecha", texto: gasto.fechaParaPegar)
            }
            FilaDato(nombre: "Concepto", texto: $gasto.concepto)
        } header: {
            Text("Para Gestoría")
        } footer: {
            if !gasto.basadoEn.isEmpty { Text("Como el anterior: \(gasto.basadoEn).") }
        }

        Section {
            Picker("Documento", selection: $gasto.documento) {
                Text("Factura").tag("factura")
                Text("Ticket").tag("ticket")
            }
            .pickerStyle(.segmented)
            if gasto.documento == "factura" {
                Picker("IVA", selection: $gasto.iva) {
                    Text("21 %").tag(21)
                    Text("10 %").tag(10)
                    Text("4 %").tag(4)
                    Text("Exento").tag(0)
                }
                .pickerStyle(.segmented)
            }
            FilaDato(nombre: "Pagado", texto: $gasto.total, importe: true)
            if gasto.cuenta.iva != 0 {
                FilaCifra(nombre: "Base", valor: gasto.cuenta.base)
                FilaCifra(nombre: "IVA", valor: gasto.cuenta.iva)
            }
            LabeledContent("Tipo de gasto") {
                HStack {
                    Text(gasto.tipoDeGasto).multilineTextAlignment(.trailing)
                    if !gasto.codigoNombre.isEmpty {
                        CopiarDato(nombre: "Tipo de gasto", texto: gasto.codigoNombre)
                    }
                }
            }
        }

    }

    @ViewBuilder
    private var seccionesAcabar: some View {
        if !enAsesoria.bien {
            Section {
                if acceso != nil, gasto.accion != .yaEsta {
                    Button { enSuWeb = true } label: {
                        Label("Rellenar en la gestoría", systemImage: "square.and.pencil")
                    }
                    .disabled(!gasto.completo)
                } else {
                    Button {
                        haIdoAAsesoria = true
                        abrir(URL(string: "https://example.com")!)
                    } label: {
                        Label("Abrir Gestoría", systemImage: "safari")
                    }
                }
                if gasto.accion != .yaEsta {
                    Button { Task { await comprobar() } } label: {
                        HStack {
                            Label("Comprobar en la gestoría", systemImage: "checkmark.magnifyingglass")
                            if enAsesoria == .mirando { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(trabajando || enAsesoria == .mirando || !gasto.completo)
                }
                if subir.isEmpty, let boton = textoDelBoton {
                    Button { Task { await acabar() } } label: {
                        HStack {
                            Label(boton, systemImage: "checkmark")
                            if trabajando { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(trabajando || enAsesoria == .mirando || !gasto.completo)
                }
            } footer: {
                if gasto.accion == .nuevo, subir.isEmpty {
                    Text("Si en la gestoría está bien, se apunta solo en la app y cuenta en los impuestos de su trimestre.")
                }
            }
        }

        if subir.isEmpty {
            Section {
                Button("Leer otro documento") {
                    aviso = nil
                    repetido = false
                    olvidar()
                    paso = .elegir
                }
            }
        } else if turno + 1 < subir.count, !enAsesoria.bien {
            Button("Saltar este") { turno += 1; Task { await traer() } }
        }
    }

    @ViewBuilder
    private var seccionVista: some View {
        switch enAsesoria {
        case .sinMirar, .mirando:
            EmptyView()
        case .noEsta(let texto):
            Label(texto, systemImage: "clock").font(.subheadline)
        case .distinto(let cosas):
            Section {
                ForEach(cosas, id: \.self) { cosa in
                    Label {
                        Text(cosa)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Diseno.naranja)
                    }
                }
            }
            .font(.subheadline)
        case .bien(let texto):
            Label(texto, systemImage: "checkmark.circle.fill")
                .foregroundStyle(Diseno.verde).font(.subheadline)
        }
    }

    private func olvidar() {
        enAsesoria = .sinMirar
        haIdoAAsesoria = false
    }

    private var textoDelBoton: String? {
        switch gasto.accion {
        case .nuevo: return repetido ? "Apuntarlo de todos modos" : "Apuntar en la app"
        case .mensual, .cuota: return "Ya está en la gestoría"
        case .yaEsta: return nil
        }
    }

    private func mirarClave() async {
        #if MAQUETA
        return
        #else
        do {
            let j = try await API.pedir("api/impuestos/gasto/clave", testigo: sesion.testigo)
            hayClave = j["hay"] as? Bool ?? false
            paso = hayClave ? .elegir : .clave
        } catch {
            aviso = error.localizedDescription
        }
        #endif
    }

    private func traer() async {
        guard subir.indices.contains(turno) else { return }
        paso = .mirando
        aviso = nil
        documento = nil
        casillas = []
        copiadas = []
        olvidar()
        do {
            let j = try await API.pedir("api/impuestos/gasto/para_asesoria?id=\(subir[turno])",
                                        testigo: sesion.testigo)
            let p = j["propuesta"] as? [String: Any] ?? [:]
            gasto = GastoLeido(p)
            casillas = CasillaAsesoria.lista(p["casillas"])
            idGasto = p["gasto"] as? String ?? ""
            if let nombre = p["justificante"] as? String, !nombre.isEmpty {
                let url = try? await API.bajarPDF("api/impuestos/gasto/justificante?nombre=\(nombre)",
                                                  nombre: nombre, testigo: sesion.testigo)
                if let url {
                    documento = try? Data(contentsOf: url)
                    try? FileManager.default.removeItem(at: url)
                }
            }
            paso = .revisar
        } catch {
            aviso = error.localizedDescription
        }
    }

    private func ponerFactura(_ crudo: Data?) async {
        guard let crudo, let datos = Self.preparar(crudo) else {
            aviso = "No se ha podido abrir la foto."
            return
        }
        do {
            try await API.ponerFactura(datos, gasto: idGasto, testigo: sesion.testigo)
            aviso = nil
            documento = datos
            await alGuardar()
        } catch {
            aviso = error.localizedDescription
        }
    }

    private func guardarClave() async {
        trabajando = true
        aviso = nil
        defer { trabajando = false }
        do {
            _ = try await API.pedir("api/impuestos/gasto/clave", metodo: "POST",
                                    cuerpo: ["clave": clave.trimmingCharacters(in: .whitespacesAndNewlines)],
                                    testigo: sesion.testigo)
            clave = ""
            hayClave = true
            paso = .elegir
        } catch {
            aviso = error.localizedDescription
        }
    }

    private func leer(_ traer: @escaping () async throws -> Data?) {
        lectura?.cancel()
        aviso = nil
        repetido = false
        olvidar()
        paso = .leyendo
        lectura = Task {
            do {
                guard let crudo = try await traer(), let listo = Self.preparar(crudo) else {
                    throw API.Fallo.dijo("No se ha podido abrir el documento.")
                }
                documento = listo
                let j = try await API.leerGasto(listo, testigo: sesion.testigo)
                gasto = GastoLeido(j["propuesta"] as? [String: Any] ?? [:])
                paso = .revisar
            } catch is CancellationError {
                
            } catch {
                aviso = error.localizedDescription
                paso = .elegir
            }
        }
    }

    private func comprobar() async {
        guard paso == .revisar, gasto.accion != .yaEsta, gasto.completo, !trabajando,
              enAsesoria != .mirando, !enAsesoria.bien else { return }
        aviso = nil
        enAsesoria = .mirando
        do {
            let j = try await API.pedir("api/impuestos/gasto/comprobar", metodo: "POST",
                                        cuerpo: gasto.cuerpo(repetido: false), testigo: sesion.testigo)
            let mensaje = j["mensaje"] as? String ?? ""
            withAnimation(.smooth(duration: 0.3)) {
                switch j["estado"] as? String {
                case "bien": enAsesoria = .bien(mensaje)
                case "distinto": enAsesoria = .distinto(j["diferencias"] as? [String] ?? [])
                default: enAsesoria = .noEsta(mensaje)
                }
            }
            if enAsesoria.bien { await alGuardar() }
        } catch {
            enAsesoria = .sinMirar
            aviso = error.localizedDescription
        }
    }

    private func acabar() async {
        trabajando = true
        aviso = nil
        defer { trabajando = false }
        do {
            switch gasto.accion {
            case .mensual:
                _ = try await API.pedir("api/impuestos/gasto_subido", metodo: "POST",
                                        cuerpo: ["clave": gasto.clave, "subida": true],
                                        testigo: sesion.testigo)
            case .cuota:
                _ = try await API.pedir("api/impuestos/cuota", metodo: "POST",
                                        cuerpo: ["mes": gasto.mes, "subida": true],
                                        testigo: sesion.testigo)
            case .nuevo:
                _ = try await API.pedir("api/impuestos/gasto/leido", metodo: "POST",
                                        cuerpo: gasto.cuerpo(repetido: repetido),
                                        testigo: sesion.testigo)
            case .yaEsta:
                return
            }
            await alGuardar()
            cerrar()
        } catch {
            aviso = error.localizedDescription
            if aviso?.hasPrefix("Ya está apuntado") == true { repetido = true }
        }
    }

    static func contenido(de url: URL) -> Data? {
        let abierto = url.startAccessingSecurityScopedResource()
        defer { if abierto { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }

    static func preparar(_ datos: Data) -> Data? {
        if datos.starts(with: Data("%PDF-".utf8)) { return datos }
        #if canImport(UIKit)
        guard let imagen = UIImage(data: datos) else { return nil }
        let ancho = imagen.size.width * imagen.scale, alto = imagen.size.height * imagen.scale
        let reduccion = min(1, 2400 / max(ancho, alto, 1))
        let tamano = CGSize(width: ancho * reduccion, height: alto * reduccion)
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        formato.opaque = true
        return UIGraphicsImageRenderer(size: tamano, format: formato)
            .jpegData(withCompressionQuality: 0.85) { _ in
                imagen.draw(in: CGRect(origin: .zero, size: tamano))
            }
        #else
        return datos
        #endif
    }
}

#if MAQUETA
extension HojaDeclararGasto {
    
    static var deMentira: [String: Any] {
        ["accion": "nuevo", "basado_en": "Copistería Ejemplo, 3 de noviembre: factura, IVA 21 %",
         "dudas": ["Trae un IVA del 10 % y las otras veces era del 21 %."],
         "campos": ["proveedor": "Copistería Ejemplo", "nif": "B00000000", "numero": "F-0042",
                    "fecha": "2026-12-12", "documento": "factura", "iva_pct": 10, "total": 55,
                    "codigo": "G22", "codigo_nombre": "Otros servicios exteriores",
                    "concepto": "Carteles"] as [String: Any],
         "casillas": [
            ["nombre": "Proveedor", "texto": "Copistería Ejemplo", "copiar": true],
            ["nombre": "NIF del proveedor", "texto": "B00000000", "copiar": true],
            ["nombre": "Número de factura", "texto": "F-0042", "copiar": true],
            ["nombre": "Fecha de la factura", "texto": "12/12/2026", "copiar": true],
            ["nombre": "Tipo de gasto", "texto": "Elígelo tú", "copiar": false],
            ["nombre": "Concepto", "texto": "Carteles", "copiar": true],
            ["nombre": "Base", "texto": "50,00", "copiar": true],
            ["nombre": "IVA", "texto": "10 %", "copiar": false],
            ["nombre": "Cuota de IVA", "texto": "5,00", "copiar": true],
            ["nombre": "Total", "texto": "55,00", "copiar": true]] as [[String: Any]]]
    }
}
#endif

private struct GastoLeido {
    enum Accion: String {
        case nuevo, mensual, cuota
        case yaEsta = "ya_esta"
    }

    let accion: Accion
    let clave: String
    let mes: String
    let mensaje: String
    let basadoEn: String
    let dudas: [String]
    let codigo: String
    let codigoNombre: String
    let bienDeInversion: Bool
    
    let justificante: String
    var proveedor: String
    var nif: String
    var numero: String
    var concepto: String
    var fecha: Date
    var documento: String
    var iva: Int
    var total: String

    init(_ j: [String: Any]) {
        let c = j["campos"] as? [String: Any] ?? [:]
        func texto(_ d: [String: Any], _ k: String) -> String { d[k] as? String ?? "" }
        accion = Accion(rawValue: texto(j, "accion")) ?? .nuevo
        justificante = texto(j, "justificante")
        clave = texto(j, "clave")
        mes = texto(j, "mes")
        mensaje = texto(j, "mensaje")
        basadoEn = texto(j, "basado_en")
        
        var vistas = Set<String>()
        dudas = (j["dudas"] as? [String] ?? []).filter { vistas.insert($0).inserted }
        codigo = texto(c, "codigo")
        codigoNombre = texto(c, "codigo_nombre")
        bienDeInversion = c["bien_inversion"] as? Bool ?? false
        proveedor = texto(c, "proveedor")
        nif = texto(c, "nif")
        numero = texto(c, "numero")
        concepto = texto(c, "concepto")
        fecha = Self.iso.date(from: texto(c, "fecha")) ?? Date()
        documento = texto(c, "documento") == "factura" ? "factura" : "ticket"
        iva = Int((c["iva_pct"] as? NSNumber)?.doubleValue ?? 0)
        let t = (c["total"] as? NSNumber)?.doubleValue ?? 0
        total = t == 0 ? "" : CuentaIVA.paraPegar(t)
    }

    var importe: Double { CuentaIVA.numero(total) ?? 0 }
    var cuenta: (base: Double, iva: Double, total: Double) {
        CuentaIVA.aplicar(importe, pct: Double(iva), modo: documento == "ticket" ? "sin" : "incluido")
    }
    var completo: Bool {
        importe != 0 && !proveedor.trimmingCharacters(in: .whitespaces).isEmpty
    }
    var tipoDeGasto: String {
        if bienDeInversion { return "Bien de inversión" }
        if !codigoNombre.isEmpty { return codigoNombre }
        return codigo.isEmpty ? "Sin decidir" : codigo
    }
    var fechaParaPegar: String { Self.dia.string(from: fecha) }

    func cuerpo(repetido: Bool) -> [String: any Sendable] {
        ["proveedor": proveedor, "nif": nif, "numero": numero, "concepto": concepto,
         "fecha": Self.iso.string(from: fecha), "documento": documento,
         "iva_pct": documento == "ticket" ? 0 : iva, "total": importe,
         "bien_inversion": bienDeInversion, "repetido": repetido,
         "accion": accion.rawValue, "clave": clave, "mes": mes, "justificante": justificante]
    }

    var paraSuWeb: [String: Any] {
        ["proveedor": proveedor, "nif": nif, "numero": numero, "fecha": Self.iso.string(from: fecha),
         "tipo": codigoNombre, "concepto": concepto, "base": cuenta.base,
         "iva": documento == "ticket" ? 0 : iva, "total": importe]
    }

    private static let iso = formato("yyyy-MM-dd")
    private static let dia = formato("dd/MM/yyyy")
    
    private static func formato(_ patron: String) -> DateFormatter {
        let f = DateFormatter()
        f.dateFormat = patron
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }
}

private struct FilaDato: View {
    let nombre: String
    @Binding var texto: String
    var mayusculas = false
    var importe = false

    var body: some View {
        HStack {
            Text(nombre)
            TextField(importe ? "0,00" : "Falta", text: $texto)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.apoyo)
                .monospacedDigit()
                .keyboardType(importe ? .numbersAndPunctuation : .default)
                .textInputAutocapitalization(mayusculas ? .characters : .sentences)
                .autocorrectionDisabled()
            if importe { Text("€").foregroundStyle(.apoyo) }
            CopiarDato(nombre: nombre, texto: texto)
        }
    }
}

private struct FilaCifra: View {
    let nombre: String
    let valor: Double

    var body: some View {
        HStack {
            Text(nombre)
            Spacer()
            Text(Formato.euros(valor)).monospacedDigit().foregroundStyle(.apoyo)
            CopiarDato(nombre: nombre, texto: CuentaIVA.paraPegar(valor))
        }
    }
}

private struct CopiarDato: View {
    let nombre: String
    let texto: String
    @State private var copiado = false

    var body: some View {
        Button {
            #if canImport(UIKit)
            UIPasteboard.general.string = texto
            #endif
            copiado = true
            Task {
                try? await Task.sleep(for: .seconds(1.8))
                copiado = false
            }
        } label: {
            Image(systemName: copiado ? "checkmark" : "doc.on.doc")
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 32, height: 32)
                .contentShape(.rect.inset(by: -6))      
        }
        .buttonStyle(.borderless)
        .disabled(texto.isEmpty)
        .sensoryFeedback(.success, trigger: copiado) { _, nuevo in nuevo }
        .accessibilityLabel(copiado ? "Copiado" : "Copiar \(nombre)")
    }
}

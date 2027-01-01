import SwiftUI

struct PantallaAjustes: View {
    @Environment(Sesion.self) private var sesion
    @Environment(Navegador.self) private var navegador
    @Environment(\.dismiss) private var cerrar

    @State private var nombre = ""
    @State private var plataformas: [Plataforma] = []
    @State private var catalogo: [DelCatalogo] = []
    @State private var botsBien: Bool?
    @State private var objetivo: Double?
    @State private var cuota: Double?
    @State private var avisosActivos: Int?
    @State private var errores: Int?
    @State private var fallo: String?
    @State private var aviso: (texto: String, bien: Bool)?
    @State private var anadiendo = false
    @State private var trabajando = false
    @State private var busca = ""

    struct Plataforma: Identifiable, Equatable {
        let clave: String
        let nombre: String
        let aMano: Bool
        let sinConexion: Bool
        let ultimoDia: String
        var id: String { clave }
    }

    struct DelCatalogo: Identifiable, Equatable {
        let clave: String
        let nombre: String
        
        let enDinero: Bool
        var id: String { clave }
    }

    var body: some View {
        List {
            if busca.trimmingCharacters(in: .whitespaces).isEmpty { portada } else { resultados }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Ajustes")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $busca, prompt: "Buscar en Ajustes")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .close) { cerrar() }
            }
        }
        .sheet(isPresented: $anadiendo) {
            HojaNuevaPlataforma { nombre, enDinero in await anadir(nombre, enDinero: enDinero) }
                .hojaQueChoca()
        }
        .animation(Diseno.suave, value: plataformas)
        .animation(Diseno.suave, value: aviso?.texto)
        
        .task { await cargar() }
    }

    @ViewBuilder
    private var portada: some View {
        if let aviso { FilaDeBanda(aviso: aviso) }
        Section {
            NavigationLink(value: DestinoAjuste.cuenta) {
                HStack(spacing: Diseno.hueco3) {
                    Avatar(lado: 58)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nombre.isEmpty ? sesion.nombre : nombre).font(.title3.weight(.semibold))
                        Text("Cuenta, seguridad y Face ID")
                            .font(.subheadline).foregroundStyle(.apoyo)
                    }
                }
                .padding(.vertical, 4)
            }
        }

        Section {
            if plataformas.isEmpty { FilaDeEstado(error: fallo) }
            ForEach(plataformas) { p in
                NavigationLink(value: DestinoAjuste.plataforma(p.clave)) {
                    EtiquetaDeAjuste(icono: IndiceDeAjustes.icono(de: p.clave),
                                     color: Diseno.colorDePlataforma(p.clave),
                                     titulo: p.nombre, valor: valor(de: p))
                }
            }
        } header: {
            HStack {
                Text("Plataformas")
                Spacer()
                menuAnadir
            }
        }

        Section("Dinero") {
            fila(.reserva, "drop.fill", .blue, "Reserva",
                 objetivo.map { $0 > 0 ? "\(Formato.euros($0)) al día" : "Sin objetivo" })
            fila(.impuestos, "building.columns.fill", .indigo, "Impuestos",
                 cuota.map { "Cuota de \(Formato.euros($0))" })
        }

        Section {
            fila(.notificaciones, "bell.badge.fill", .red, "Notificaciones",
                 avisosActivos.map { $0 == 0 ? "Apagadas" : $0 == 1 ? "1 activa" : "\($0) activas" })
            fila(.temas, "paintpalette.fill", .cyan, "Temas", Temas.compartido.nombreElegido)
            fila(.claves, "lock.rectangle.stack.fill", .gray, "Contraseñas", nil)
            fila(.registro, "ladybug.fill", .orange, "Logs y errores",
                 errores.map { $0 == 0 ? "Sin errores" : $0 == 1 ? "1 error" : "\($0) errores" })
        } header: {
            Text("La app")
        } footer: {
            Text("Versión \(Self.version)")
                .frame(maxWidth: .infinity)
                .padding(.top, Diseno.hueco2)
        }
    }

    private func fila(_ d: DestinoAjuste, _ icono: String, _ color: Color, _ titulo: String,
                      _ valor: String?) -> some View {
        NavigationLink(value: d) {
            EtiquetaDeAjuste(icono: icono, color: color, titulo: titulo, valor: valor ?? "")
        }
    }

    private func valor(de p: Plataforma) -> String {
        if p.clave == "tienda" {
            return botsBien.map { $0 ? "Bots en marcha" : "Algo parado" } ?? ""
        }
        if p.sinConexion { return "Sin conexión" }
        if p.aMano { return p.ultimoDia.isEmpty ? "Sin apuntar" : "Hasta el \(Fechas.corta(p.ultimoDia))" }
        return "Al día"
    }

    private var menuAnadir: some View {
        Menu("Añadir") {
            ForEach(catalogo) { p in
                Button(p.nombre, systemImage: p.enDinero ? "eurosign.circle" : "circlebadge.2") {
                    Task { await anadir(p.nombre, enDinero: p.enDinero) }
                }
            }
            if !catalogo.isEmpty { Divider() }
            Button("Otra…", systemImage: "square.and.pencil") { anadiendo = true }
        }
        .font(.subheadline)
        .textCase(nil)
        .frame(minHeight: 44)
        .disabled(trabajando)
        .accessibilityLabel("Añadir plataforma")
    }

    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
        as? String ?? "?"

    @ViewBuilder
    private var resultados: some View {
        let hay = IndiceDeAjustes.buscar(busca, en: IndiceDeAjustes.todas(
            plataformas: plataformas.map { ($0.clave, $0.nombre, $0.aMano) }))
        if hay.isEmpty {
            ContentUnavailableView.search(text: busca)
                .listRowBackground(Color.clear)
        }
        ForEach(hay) { e in
            Button { navegador.caminoAjustes = e.camino } label: { FilaDeResultado(entrada: e) }
                .tint(Color.primary)
        }
    }

    private func cargar() async {
        async let perfil = API.pedir("api/perfil", testigo: sesion.testigo)
        async let hucha = API.pedir("api/hucha", testigo: sesion.testigo)
        async let impuestos = API.pedir("api/impuestos", testigo: sesion.testigo)
        async let avisos = API.pedir("api/avisos", testigo: sesion.testigo)
        async let registro = API.pedir("api/registro", testigo: sesion.testigo)
        await cargarPlataformas()
        if let j = try? await perfil { nombre = j["nombre"] as? String ?? "" }
        if let j = try? await hucha { objetivo = (j["objetivo"] as? NSNumber)?.doubleValue ?? 0 }
        if let j = try? await avisos { avisosActivos = Self.activas(j) }
        if let j = try? await registro {
            errores = (j["errores"] as? [Any])?.count ?? 0
            let s = j["servicios"] as? [String: Any] ?? [:]
            botsBien = s["todo_bien"] as? Bool
        }
        if let j = try? await impuestos {
            cuota = ((j["cuota_autonomo"] as? [String: Any])?["euros"] as? NSNumber)?.doubleValue
        }
    }

    static func activas(_ j: [String: Any]) -> Int {
        func si(_ k: String) -> Int { (j[k] as? Bool ?? false) ? 1 : 0 }
        guard j["en_el_iphone"] as? Bool ?? true else { return 0 }
        return ["alistarse_activo", "hucha_activo", "descansar", "pedidos", "semana", "fallos", "codigos"]
            .reduce(0) { $0 + si($1) }
    }

    private func cargarPlataformas() async {
        do {
            let j = try await API.pedir("api/plataformas", testigo: sesion.testigo)
            plataformas = ((j["lista"] as? [[String: Any]]) ?? []).compactMap { p in
                let clave = p["clave"] as? String ?? ""
                
                guard !clave.isEmpty, clave != "todo" else { return nil }
                let e = (p["estado"] as? [String: Any]) ?? [:]
                return Plataforma(clave: clave, nombre: p["nombre"] as? String ?? clave,
                                  aMano: p["a_mano"] as? Bool ?? false,
                                  sinConexion: !(e["error"] as? String ?? "").isEmpty,
                                  ultimoDia: p["ultimo_dia"] as? String ?? "")
            }
            catalogo = ((j["catalogo"] as? [[String: Any]]) ?? []).map {
                DelCatalogo(clave: $0["clave"] as? String ?? "", nombre: $0["nombre"] as? String ?? "",
                            enDinero: $0["en_dinero"] as? Bool ?? false)
            }
            fallo = nil
        } catch {
            if (error as NSError).code == NSURLErrorCancelled || error is CancellationError { return }
            fallo = error.localizedDescription
        }
    }

    private func anadir(_ nombre: String, enDinero: Bool) async {
        bajarTeclado()
        trabajando = true
        defer { trabajando = false }
        do {
            let j = try await API.pedir("api/plataformas", metodo: "POST",
                                        cuerpo: ["accion": "crear", "nombre": nombre, "en_dinero": enDinero],
                                        testigo: sesion.testigo)
            aviso = (j["mensaje"] as? String ?? "", j["ok"] as? Bool ?? false)
            await cargarPlataformas()
        } catch {
            aviso = (error.localizedDescription, false)
        }
    }
}

struct FilaDeResultado: View {
    let entrada: EntradaDeAjustes
    var conSitio = true

    var body: some View {
        HStack(spacing: Diseno.hueco2) {
            FichaIcono(simbolo: entrada.icono, color: entrada.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(entrada.titulo).foregroundStyle(Color.primary)
                if conSitio { Text(entrada.donde).font(.footnote).foregroundStyle(.apoyo) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

struct VistaDeAjuste: View {
    let destino: DestinoAjuste

    var body: some View {
        switch destino {
        case .cuenta: PantallaAjustesCuenta()
        case .informacion: PantallaInformacionPersonal()
        case .seguridad: PantallaSeguridad()
        case .faceID: PantallaFaceID()
        case .plataforma("plataforma1"): PantallaAjustesP1()
        case .plataforma("tienda"): PantallaAjustesTienda()
        case .plataforma(let clave): PantallaAjustesManual(clave: clave)
        case .canal: PantallaCanal()
        case .codigos: PantallaCodigos()
        case .videos: PantallaVideos()
        case .borrarPedidos: PantallaBorrarHistorial()
        case .reserva: PantallaAjustesReserva()
        case .impuestos: PantallaAjustesImpuestos()
        case .contactos: PantallaContactos(alCambiar: {})
        case .notificaciones: PantallaAvisos()
        case .temas: PantallaTemas()
        case .claves: PantallaClaves()
        case .registro: PantallaRegistro()
        }
    }
}

struct HojaDeAjustes: View {
    @Environment(Navegador.self) private var navegador

    var body: some View {
        @Bindable var navegador = navegador
        NavigationStack(path: $navegador.caminoAjustes) {
            PantallaAjustes()

                .navigationDestination(for: DestinoAjuste.self) { VistaDeAjuste(destino: $0) }
        }
    }
}

struct PantallaAjustesCuenta: View {
    @Environment(Sesion.self) private var sesion
    @Environment(Navegador.self) private var navegador

    var body: some View {
        List {
            Section {
                VStack(spacing: 2) {

                    Avatar(lado: 96).padding(Diseno.hueco2)
                    Text(sesion.nombre).font(.title.weight(.bold))
                    if sesion.usuario == "propietario" {
                        Text("Perfil principal").font(.subheadline).foregroundStyle(.apoyo)
                    }
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .accessibilityElement(children: .combine)
            }
            Section {
                NavigationLink(value: DestinoAjuste.informacion) {
                    EtiquetaDeAjuste(icono: "person.fill", color: .blue, titulo: "Información personal",
                                     detalle: "Foto, nombre, teléfono y correo")
                }
                NavigationLink(value: DestinoAjuste.seguridad) {
                    EtiquetaDeAjuste(icono: "key.fill", titulo: "Seguridad",
                                     detalle: "Dispositivos, perfiles y contraseña")
                }
                NavigationLink(value: DestinoAjuste.faceID) {
                    EtiquetaDeAjuste(icono: "faceid", color: .green, titulo: "Face ID y código",
                                     detalle: "Desbloquear la app y autorizar pedidos")
                }
            }

            Section {
                if sesion.usuario == "propietario" {
                    Button("Cerrar sesión", role: .destructive) {

                        navegador.ajustesAbiertos = false
                        sesion.salir()
                    }
                }
            } footer: {
                if sesion.usuario != "propietario" {
                    Text("Solo el perfil principal puede cerrar sesión en este iPhone.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Cuenta")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HojaNuevaPlataforma: View {
    let anadir: (String, Bool) async -> Void
    @Environment(\.dismiss) private var cerrar
    @State private var nombre = ""
    @State private var enDinero = false
    @State private var trabajando = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre", text: $nombre).autocorrectionDisabled()
                    Toggle("Se apunta en euros", isOn: $enDinero)
                } footer: {
                    Text(enDinero ? "Apuntarás los euros de cada día."
                                  : "Apuntarás los tokens de cada día, como en Plataforma 2.")
                }
            }
            .navigationTitle("Añadir plataforma")
            .navigationBarTitleDisplayMode(.inline)
            .salidaDelTeclado()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            trabajando = true
                            await anadir(nombre, enDinero)
                            cerrar()
                        }
                    } label: { MarcaConfirmar(trabajando: trabajando) }
                    .disabled(trabajando || nombre.trimmingCharacters(in: .whitespaces).count < 2)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

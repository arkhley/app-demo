import SwiftUI

struct PantallaBuscar: View {
    @Environment(Sesion.self) private var sesion
    @Environment(Navegador.self) private var navegador
    @Environment(EstadoPanel.self) private var panel

    @State private var busca = ""
    @State private var plataformas: [(clave: String, nombre: String, aMano: Bool)] = []
    @State private var meses: [PantallaHistorial.Mes] = []

    private struct Sitio: Identifiable {
        let titulo: String
        let donde: String
        let icono: String
        let color: Color
        let palabras: String
        let ir: @MainActor () -> Void
        var id: String { donde + titulo }
    }

    private var vacia: Bool { busca.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        List {
            if vacia {
                Section("Dinero") {
                    ForEach(sitios.filter { $0.donde == "Dinero" }) { fila($0, conSitio: false) }
                }
                Section("Ajustes") {
                    ForEach(IndiceDeAjustes.todas(plataformas: plataformas).filter { $0.donde == "Ajustes" }) { ajuste($0, conSitio: false) }
                }
            } else {
                resultados
            }
        }
        
        .tint(Color.primary)
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle("Buscar")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $busca, prompt: "Ajustes, pantallas y meses")
        .toolbar { AvatarEnLaBarra() }
        .task { await cargar() }
    }

    @ViewBuilder
    private var resultados: some View {
        let ajustes = IndiceDeAjustes.buscar(busca, en: IndiceDeAjustes.todas(plataformas: plataformas))
        let pantallas = sitios.filter { casa($0.titulo + " " + $0.donde + " " + $0.palabras) }
        let losMeses = meses.reversed().filter { casa("\($0.nombre) \($0.anio) mes") }.prefix(12)
        if ajustes.isEmpty && pantallas.isEmpty && losMeses.isEmpty {
            ContentUnavailableView.search(text: busca).listRowBackground(Color.clear)
        }
        if !losMeses.isEmpty {
            Section("Meses") {
                ForEach(Array(losMeses)) { m in
                    Button { navegador.abrirDinero(.meses(m.clave)) } label: {
                        filaDe("calendar", .orange, "\(m.titulo) de \(String(m.anio))",
                               "\(Formato.euros(m.euros)) ganados")
                    }
                }
            }
        }
        if !pantallas.isEmpty {
            Section("Pantallas") { ForEach(pantallas) { fila($0) } }
        }
        if !ajustes.isEmpty {
            Section("Ajustes") { ForEach(ajustes) { ajuste($0) } }
        }
    }

    private func casa(_ donde: String) -> Bool {
        let suyas = IndiceDeAjustes.llano(donde).split { !$0.isLetter && !$0.isNumber }
        return IndiceDeAjustes.llano(busca).split(separator: " ")
            .allSatisfy { p in suyas.contains { $0.hasPrefix(p) } }
    }

    private func fila(_ s: Sitio, conSitio: Bool = true) -> some View {
        Button { s.ir() } label: { filaDe(s.icono, s.color, s.titulo, conSitio ? s.donde : "") }
    }

    private func ajuste(_ e: EntradaDeAjustes, conSitio: Bool = true) -> some View {
        Button { navegador.abrirAjustes(en: e.camino) } label: { FilaDeResultado(entrada: e, conSitio: conSitio) }
    }

    private func filaDe(_ icono: String, _ color: Color, _ titulo: String, _ debajo: String) -> some View {
        HStack(spacing: Diseno.hueco2) {
            FichaIcono(simbolo: icono, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(titulo).foregroundStyle(Color.primary)
                if !debajo.isEmpty { Text(debajo).font(.footnote).foregroundStyle(.apoyo).monospacedDigit() }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    private var sitios: [Sitio] {
        func dinero(_ t: String, _ i: String, _ c: Color, _ p: String, _ d: DestinoDinero) -> Sitio {
            .init(titulo: t, donde: "Dinero", icono: i, color: c, palabras: p) { navegador.abrirDinero(d) }
        }
        func pestana(_ t: String, _ i: String, _ c: Color, _ p: String, _ clave: String) -> Sitio {
            .init(titulo: t, donde: "En la barra de abajo", icono: i, color: c, palabras: p) {
                navegador.caminoDinero = []
                navegador.pestana = clave
            }
        }
        func control(_ t: String, _ i: String, _ c: Color, _ p: String) -> Sitio {
            .init(titulo: t, donde: "Centro de control, tirando desde la isla", icono: i, color: c, palabras: p) {
                panel.abierto = true
            }
        }
        return [
            dinero("Meses", "calendar", .orange, "historial ganado cobrado banco transferencias certificado records", .meses("")),
            dinero("Reserva", "drop.fill", .blue, "hucha apartar objetivo ahorro calendario", .reserva),
            dinero("Impuestos", "building.columns.fill", .indigo, "asesoria gastos ingresos 130 303 iva factura declarar trimestre", .impuestos),
            dinero("Gastos fijos", "creditcard.fill", .purple, "cuotas pagos mensuales", .gastosFijos),
            dinero("Monedero", "arrow.left.arrow.right", .mint, "movimientos extracto captura", .monedero),
            pestana("Inicio", "chart.bar.fill", .blue, "ganado hoy", "inicio"),
            pestana("Agenda", "checklist", .orange, "tareas recordatorios pendiente", "agenda"),
            pestana("Sala", "video.fill", .red, "directo propinas gente chat seguidores minutos", "sala"),
            pestana("Próximo cobro", "eurosign.circle.fill", .green, "dinero cobros llega", "cobros"),
            control("Avisar en directo", "dot.radiowaves.left.and.right", .red, "canal emitir"),
            control("Ocultar cifras", "eye.slash.fill", .gray, "tapar esconder"),
            control("Tokens y euros", "arrow.left.arrow.right", .green, "calcular convertir"),
            control("Adelanto", "bolt.fill", .indigo, "calcular cobrar antes"),
            control("Enlaces", "link", .blue, "compartir sala bot"),
        ]
    }

    private func cargar() async {
        async let p = API.pedir("api/plataformas", testigo: sesion.testigo)
        async let h = API.pedir("api/historial/todo?todos=1", testigo: sesion.testigo)
        if let j = try? await p {
            plataformas = ((j["lista"] as? [[String: Any]]) ?? []).compactMap {
                guard let c = $0["clave"] as? String, c != "todo" else { return nil }
                return (c, $0["nombre"] as? String ?? c, $0["a_mano"] as? Bool ?? false)
            }
        }
        if let j = try? await h { meses = PantallaHistorial.leerMeses(j["meses"]).reversed() }
    }
}

import SwiftUI

struct PantallaAjustesManual: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    let clave: String

    @State private var borrable = false
    @State private var quitando = false

    @State private var nombre = ""
    @State private var campos: [String: String] = [:]
    @State private var histTokens = ""
    @State private var histEuros = ""
    @State private var histDesde = ""
    @State private var histHoras = ""
    @State private var guardando = false
    @State private var aviso: (texto: String, bien: Bool)?
    @State private var avisoHistorico: (texto: String, bien: Bool)?
    @State private var estado: Carga<Bool> = .cargando
    
    @State private var editando = false
    
    @State private var enDinero = false
    
    @State private var camposOriginales: [String: String] = [:]
    @State private var origHist = ("", "", "", "")
    @State private var origCiclo = "quincena"
    @State private var origMinimo = ""
    @State private var origInmediato = false
    @State private var ciclo = "quincena"
    @State private var metodo = "monedero"
    @State private var metodos: [MetodoPago] = []
    @State private var cambioMercado: Double = 0

    struct MetodoPago: Identifiable, Equatable {
        let clave: String
        let nombre: String
        let enVivo: Bool
        var id: String { clave }
    }
    @State private var minimoCobro = ""
    @State private var inmediato = false

    private let orden: [(leer: String, guardar: String)] = [
        ("usd_por_token", "por_token"), ("eur_por_usd", "cambio"),
        ("comision_plataforma", "comision_plataforma"), ("comision_monedero", "comision_monedero"),
    ]

    private var quienTransfiere: String {
        switch metodo {
        case "sepa":    return "la transferencia"
        case "tarjeta": return "la tarjeta"
        default:        return "Monedero"
        }
    }

    private var cambioEnVivo: Bool {
        metodos.first(where: { $0.clave == metodo })?.enVivo ?? false
    }

    var body: some View {
        List {
            switch estado {
            case .cargando: FilaDeEstado(error: nil)
            case .error(let qué): FilaDeEstado(error: qué)
            default:
                if let aviso { FilaDeBanda(aviso: aviso) }

                Section {

                    Toggle("Se apunta en euros", isOn: Binding(
                        get: { enDinero },
                        set: { nuevo in
                            enDinero = nuevo
                            Task { await guardarUnidad(nuevo) }
                        }))
                    if !enDinero { dato("Dólares por token", "usd_por_token", "$") }
                } header: {
                    Text("Cómo se apunta")
                } footer: {
                    if enDinero {
                        Text("Lo que apuntes cada día son euros, sin comisión de transferencia.")
                    }
                }

                if !enDinero {
                    comoTePagan
                    CuandoTePagan(ciclo: $ciclo, minimo: $minimoCobro, editando: editando)
                }

                Section {

                    if !enDinero {
                        ImportarPlataforma1(clave: clave) { await cargar() }
                            .padding(.vertical, 6)
                        FilaDeCampo(titulo: "Tokens", valor: $histTokens, editando: editando)
                    }
                    FilaDeCampo(titulo: "Euros", valor: $histEuros, unidad: "€",
                                vacio: editando ? "si los sabes" : "Sin poner", editando: editando)
                    FilaDeFecha(titulo: "Desde", iso: $histDesde, editando: editando)
                    
                    if !enDinero {
                        FilaDeCampo(titulo: "Horas emitidas", valor: $histHoras, editando: editando)
                    }
                    if let avisoHistorico, !avisoHistorico.bien { Banda(avisoHistorico) }
                } header: {
                    Text("Datos de antes")
                } footer: {
                    
                    Text("Solo suma en el periodo «Todo».")
                }

                if borrable {
                    Section {
                        Button("Quitar la plataforma", role: .destructive) { quitando = true }
                            .disabled(guardando)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listaConTema()
        .navigationTitle(nombre)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                
                BotonEditar(editando: $editando, hayCambios: hayCambios,
                            trabajando: guardando) { pulsarBoton() }
            }
        }
        .salidaDelTeclado()
        .animation(Diseno.suave, value: aviso?.texto)
        .animation(Diseno.suave, value: avisoHistorico?.texto)
        .confirmationDialog("¿Quitar \(nombre)?", isPresented: $quitando, titleVisibility: .visible) {
            Button("Quitar con todo lo apuntado", role: .destructive) { Task { await quitar() } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se van sus días, sus ajustes y su histórico. No se puede deshacer.")
        }
        .task { await cargar() }
    }

    private var comoTePagan: some View {
        Section {
            if !metodos.isEmpty {
                Picker("Método", selection: Binding(
                    get: { metodo },
                    set: { nuevo in
                        metodo = nuevo
                        Task { await guardarMetodo(nuevo) }
                    })) {
                    
                    ForEach(metodos) { m in
                        Text(m.nombre.replacingOccurrences(of: "Transferencia ", with: "")
                            .replacingOccurrences(of: " bancaria", with: "")).tag(m.clave)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!editando)
            }

            if !cambioEnVivo { dato("Euros por dólar", "eur_por_usd", "") }
            dato("Comisión de \(nombre)", "comision_plataforma", "$")
            dato("Comisión de \(quienTransfiere)", "comision_monedero", "$")
        } header: {
            Text("Cómo te pagan")
        } footer: {
            if cambioEnVivo {
                Text(cambioMercado > 0
                     ? "Hoy, 1 $ = \(Formato.ajuste(cambioMercado)) €. Se actualiza solo."
                     : "Todavía no se ha podido consultar el cambio de hoy; se usa el último que hubiera.")
            }
        }
    }

    private func dato(_ titulo: String, _ clave: String, _ unidad: String) -> some View {
        FilaDeCampo(titulo: titulo,
                    valor: Binding(get: { campos[clave] ?? "" }, set: { campos[clave] = $0 }),
                    unidad: unidad, editando: editando)
    }

    private func quitar() async {
        guardando = true
        defer { guardando = false }
        do {
            let j = try await API.pedir("api/plataformas", metodo: "POST",
                                        cuerpo: ["accion": "borrar", "clave": clave], testigo: sesion.testigo)
            if j["ok"] as? Bool ?? false { cerrar() } else { aviso = (j["mensaje"] as? String ?? "", false) }
        } catch {
            aviso = (error.localizedDescription, false)
        }
    }

    private func guardarMetodo(_ nuevo: String) async {
        do {
            let j = try await API.pedir("api/metodo-pago/\(clave)", metodo: "POST",
                                        cuerpo: ["metodo": nuevo], testigo: sesion.testigo)
            aviso = (j["mensaje"] as? String ?? "Guardado.", j["ok"] as? Bool ?? false)
            await cargar()
        } catch {
            aviso = (error.localizedDescription, false)
        }
    }

    private func cargar() async {
        do {
            let j = try await API.pedir("api/manual/\(clave)", testigo: sesion.testigo)
            nombre = j["nombre"] as? String ?? clave.capitalized
            enDinero = j["en_dinero"] as? Bool ?? false
            let c = (j["config"] as? [String: Any]) ?? [:]
            ciclo = c["ciclo"] as? String ?? "quincena"
            metodo = c["metodo_pago"] as? String ?? "monedero"
            metodos = ((j["metodos_pago"] as? [[String: Any]]) ?? []).map {
                MetodoPago(clave: $0["clave"] as? String ?? "",
                           nombre: $0["nombre"] as? String ?? "",
                           enVivo: $0["cambio_en_vivo"] as? Bool ?? false)
            }
            cambioMercado = j["cambio_mercado"] as? Double ?? 0
            minimoCobro = Formato.ajuste(c["minimo_cobro"])
            inmediato = c["cobro_inmediato"] as? Bool ?? false
            for ajuste in orden {
                campos[ajuste.leer] = Formato.ajuste(c[ajuste.leer])
            }

            camposOriginales = campos
            origCiclo = ciclo; origMinimo = minimoCobro; origInmediato = inmediato
            leerHistorico(j["historico"] as? [String: Any])
            estado = .listo(true)
            if let l = try? await API.pedir("api/plataformas", testigo: sesion.testigo) {
                borrable = ((l["lista"] as? [[String: Any]]) ?? [])
                    .first { $0["clave"] as? String == clave }?["borrable"] as? Bool ?? false
            }
        } catch {
            estado.fallar(error)
        }
    }

    private func leerHistorico(_ h: [String: Any]?) {
        guard let h else { return }
        let tk = h["tokens"] as? Int ?? 0
        histTokens = tk > 0 ? String(tk) : ""
        histDesde = h["desde"] as? String ?? ""
        let e = h["euros"] as? Double ?? 0
        histEuros = e > 0 ? String(e) : ""
        let ho = h["horas"] as? Double ?? 0
        histHoras = ho > 0 ? String(ho) : ""
        origHist = (histTokens, histEuros, histDesde, histHoras)
    }

    private var hayCambios: Bool {
        campos != camposOriginales
            || histTokens != origHist.0 || histEuros != origHist.1
            || histDesde != origHist.2 || histHoras != origHist.3
            || ciclo != origCiclo || minimoCobro != origMinimo || inmediato != origInmediato
    }

    private func pulsarBoton() {
        if !editando {
            editando = true
            return
        }
        if hayCambios {
            Task { await guardarTodo() }
        } else {
            editando = false        
        }
    }

    private func guardarUnidad(_ dinero: Bool) async {
        do {
            let j = try await API.pedir("api/plataformas", metodo: "POST",
                                        cuerpo: ["accion": "en_dinero", "clave": clave,
                                                 "en_dinero": dinero],
                                        testigo: sesion.testigo)
            aviso = (j["mensaje"] as? String ?? "Guardado.", j["ok"] as? Bool ?? true)
            await cargar()
        } catch {
            aviso = (error.localizedDescription, false)
            enDinero = !dinero      
        }
    }

    private func guardarTodo() async {
        await guardarAjustes()
        await guardarHistorico()

        if (aviso?.bien ?? true) && (avisoHistorico?.bien ?? true) {
            editando = false
        }
    }

    private func guardarAjustes() async {
        bajarTeclado()
        guardando = true
        aviso = nil
        do {
            var cuerpo: [String: any Sendable] = ["ciclo": ciclo,
                                                  "minimo": minimoCobro,
                                                  "inmediato": inmediato]
            for ajuste in orden {
                cuerpo[ajuste.guardar] = campos[ajuste.leer] ?? ""
            }
            let j = try await API.pedir("api/manual/\(clave)/ajustes", metodo: "POST",
                                        cuerpo: cuerpo, testigo: sesion.testigo)
            let ok = j["ok"] as? Bool ?? false
            aviso = (j["mensaje"] as? String ?? "Guardado.", ok)

            if ok { await cargar() }
        } catch {
            aviso = (error.localizedDescription, false)
        }
        guardando = false
    }

    private func guardarHistorico() async {
        bajarTeclado()
        guardando = true
        avisoHistorico = nil
        do {
            let j = try await API.pedir("api/historico/\(clave)", metodo: "POST",
                                        cuerpo: ["tokens": histTokens, "euros": histEuros,
                                                 "desde": histDesde, "horas": histHoras],
                                        testigo: sesion.testigo)
            let ok = j["ok"] as? Bool ?? false
            avisoHistorico = (j["mensaje"] as? String ?? "Guardado.", ok)

            if ok { await cargar() }
        } catch {
            avisoHistorico = (error.localizedDescription, false)
        }
        guardando = false
    }
}
